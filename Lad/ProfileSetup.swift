import SwiftUI
import UIKit

struct ProfileSetupDraft: Codable, Equatable, Identifiable {
    enum Section: String, Codable, Hashable {
        case details, measurements, allergens, health, portions, calculation, goal, vitamins, finish
    }

    var member: FamilyMember
    let invitation: FamilyPhoneInvite?
    var age: String
    var height: String
    var weight: String
    var energy: String
    var allergenQuery = ""
    var excludedIngredientsText: String? = nil
    var measurements: [BodyMetric: String] = [:]
    var expanded: Set<Section> = []
    var section: Section?
    var scrollOffset = 0

    var id: String { member.id }

    init(member: FamilyMember, invitation: FamilyPhoneInvite? = nil) {
        self.member = member
        self.invitation = invitation
        age = member.ageYears.map(String.init) ?? ""
        height = member.heightCm.map { String($0) } ?? ""
        weight = member.weightKg.map { String($0) } ?? ""
        energy = member.dailyEnergyTarget.map(String.init) ?? ""
    }
}

struct ProfileSetupDraftFile {
    var url: () throws -> URL = { try LocalPersonalFile.directory().appendingPathComponent("profile-setup.json") }

    func read() throws -> ProfileSetupDraft? {
        do { return try JSONDecoder().decode(ProfileSetupDraft.self, from: Data(contentsOf: url())) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func write(_ draft: ProfileSetupDraft) throws {
        try JSONEncoder().encode(draft).write(to: url(), options: [.atomic, .completeFileProtection])
    }

    func remove() throws {
        do { try FileManager.default.removeItem(at: url()) }
        catch CocoaError.fileNoSuchFile { }
    }
}

@MainActor final class ProfileSetupSession: ObservableObject {
    @Published private(set) var draft: ProfileSetupDraft?
    @Published private(set) var warning: String?
    @Published private(set) var cannotRead = false
    private let file: ProfileSetupDraftFile
    private var written: ProfileSetupDraft?
    private var scrollWrite: Task<Void, Never>?

    init(file: ProfileSetupDraftFile = .init()) {
        self.file = file
        read()
    }

    func retryRead() {
        if cannotRead { read() }
    }

    private func read() {
        do {
            let stored = try file.read()
            written = stored
            draft = stored
            warning = nil
            cannotRead = false
        } catch {
            cannotRead = true
            warning = L10n.text("Не удалось открыть черновик профиля.")
        }
    }

    func begin(_ member: FamilyMember, invitation: FamilyPhoneInvite? = nil) {
        guard !cannotRead else { return }
        if let draft, (draft.id == member.id && draft.invitation?.id == invitation?.id)
            || (invitation != nil && draft.invitation?.id == invitation?.id) { return }
        scrollWrite?.cancel()
        update(ProfileSetupDraft(member: member, invitation: invitation))
    }

    func save(_ progress: ProfileSetupDraft, scrolling: Bool = false) {
        guard !cannotRead else { return }
        if let draft, draft.id != progress.id || draft.invitation?.id != progress.invitation?.id { return }
        scrollWrite?.cancel()
        if scrolling {
            scrollWrite = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { self?.save(progress) }
            }
            return
        }
        update(progress)
    }

    private func update(_ progress: ProfileSetupDraft) {
        if draft != progress { draft = progress }
        guard written != progress else { return }
        do {
            try file.write(progress)
            written = progress
            warning = nil
        } catch { warning = L10n.text("Не удалось сохранить черновик на этом iPhone.") }
    }

    func clear() {
        scrollWrite?.cancel()
        do {
            try file.remove()
            draft = nil
            written = nil
            cannotRead = false
            warning = nil
        } catch { warning = L10n.text("Не удалось удалить сохранённый черновик.") }
    }
}

// A SwiftUI Form uses a UIKit list. Restore its actual scroll offset after
// the rows have been laid out, including any sections open in the draft.
struct ProfileSetupScroll: UIViewRepresentable {
    let savedOffset: Int
    let onRestore: () -> Void
    let onScroll: (Int) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        let coordinator = context.coordinator
        coordinator.onRestore = onRestore
        coordinator.onScroll = onScroll
        view.onLayout = { [weak view, weak coordinator] in
            guard let view else { return }
            coordinator?.connect(from: view)
        }
        view.setNeedsLayout()
    }

    func makeCoordinator() -> Coordinator { Coordinator(savedOffset: savedOffset) }

    final class Probe: UIView {
        var onLayout: (() -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            DispatchQueue.main.async { [weak self] in self?.onLayout?() }
        }
    }

    @MainActor final class Coordinator {
        private let savedOffset: Int
        private weak var scrollView: UIScrollView?
        private var offsetObservation: NSKeyValueObservation?
        private var sizeObservation: NSKeyValueObservation?
        private var hasRestored = false
        private var reportedOffset: Int?
        var onRestore: (() -> Void)?
        var onScroll: ((Int) -> Void)?

        init(savedOffset: Int) { self.savedOffset = savedOffset }

        func connect(from probe: UIView) {
            guard probe.window != nil, scrollView == nil else { return }
            var ancestor: UIView? = probe.superview
            var list: UIScrollView?
            while let container = ancestor, list == nil {
                list = findList(in: container)
                ancestor = container.superview
            }
            guard let list else { return }
            scrollView = list
            offsetObservation = list.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.reportOffset() }
            }
            sizeObservation = list.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.restoreOffset() }
            }
            restoreOffset()
        }

        private func findList(in view: UIView) -> UIScrollView? {
            if let list = view as? UICollectionView { return list }
            if let list = view as? UITableView { return list }
            for child in view.subviews {
                if let list = findList(in: child) { return list }
            }
            return nil
        }

        private func restoreOffset() {
            guard !hasRestored, let scrollView, !scrollView.bounds.isEmpty, scrollView.contentSize.height > 0 else { return }
            let insets = scrollView.adjustedContentInset
            let top = -insets.top
            let bottom = max(top, scrollView.contentSize.height - scrollView.bounds.height + insets.bottom)
            let position = min(bottom, top + CGFloat(max(0, savedOffset)))
            if savedOffset > 0 {
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: position), animated: false)
            }
            hasRestored = true
            sizeObservation?.invalidate()
            sizeObservation = nil
            onRestore?()
            reportOffset()
        }

        private func reportOffset() {
            guard hasRestored, let scrollView else { return }
            let distance = max(0, scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
            let offset = Int((distance / 8).rounded()) * 8
            guard offset != reportedOffset else { return }
            reportedOffset = offset
            onScroll?(offset)
        }
    }
}

extension DemoState {
    var requiresProfileSetup: Bool {
        guard let owner = phoneProfiles?.ownerID else { return true }
        return !members.contains { $0.id == owner }
    }

    mutating func removeUnusedExampleProfiles(archives: [DemoState] = []) {
        guard phoneProfiles == nil else { return }
        let examples = members.filter { candidate in
            guard Self.legacyExampleMembers.contains(candidate) else { return false }
            return !hasProfileActivity(candidate.id) && !archives.contains { archive in
                archive.hasProfileActivity(candidate.id) || archive.members.contains { $0.id == candidate.id && $0 != candidate }
            }
        }
        let removed = Set(examples.map(\.id))
        guard !removed.isEmpty else { return }
        members.removeAll { removed.contains($0.id) }
        for index in slots.indices { slots[index].memberIDs.removeAll { removed.contains($0) } }
        favorites = favorites.filter { key in !removed.contains { key.hasPrefix("\($0)|") } }
        if removed.contains(selectedMemberID) { selectedMemberID = members.first?.id ?? "" }
        autoDayMenuStamp = nil
    }

    private func hasProfileActivity(_ id: String) -> Bool {
        if (diaryEntries ?? []).contains(where: { $0.memberID == id }) || (weightEntries ?? []).contains(where: { $0.memberID == id }) { return true }
        if eatenIDs.contains(where: { $0.hasSuffix("-\(id)") }) || !(supplementsByMember[id] ?? []).isEmpty { return true }
        if takenSupplements.contains(where: { $0.hasPrefix("\(id)-") }) || (waterLog ?? [:]).keys.contains(where: { $0.hasSuffix("|\(id)") }) { return true }
        if favorites.contains(where: { $0.hasPrefix("\(id)|") && $0 != "anna|salmon" }) { return true }
        if selectedMemberID == id && favorites.contains(where: { !$0.contains("|") }) { return true }
        if (dislikes ?? []).contains(where: { $0.hasPrefix("\(id)|") }) || (avoidedRecipesBySlot ?? [:]).keys.contains(where: { $0.hasSuffix("|\(id)") }) { return true }
        return slots.contains { $0.memberIDs.contains(id) && ($0.recipeChosenManually == true || $0.hasManualBeverages) }
    }
}

extension FamilyMember {
    static func profileDraft(name: String = "") -> Self {
        Self(id: UUID().uuidString, name: name, goal: "Без цели по весу", portion: 1, allergies: [])
    }

    static func validProfileName(_ input: String) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...80).contains(name.count) ? name : nil
    }

    var normalizedProfile: Self {
        var profile = self
        if ageYears.map({ $0 < 18 }) == true || hidesEnergyNumbers {
            profile.goal = "Без цели по весу"
        }
        if (ageYears ?? 0) < 18 || hidesEnergyNumbers { profile.dailyEnergyTarget = nil }
        if (ageYears ?? 0) < 18 { profile.preferredVitaminKeys = nil }
        if ((ageYears ?? 0) < 19 || hidesEnergyNumbers), automaticPortions == true { profile.automaticPortions = nil }
        if dietConditions?.isEmpty == true { profile.dietConditions = nil }
        return profile
    }
}

extension LadStore {
    @discardableResult func completeProfileSetup(_ draft: FamilyMember, circumferences: [BodyMetric: Double] = [:],
                                                   invitation: FamilyPhoneInvite? = nil) -> Bool {
        guard state.requiresProfileSetup, !protectedStateReadFailed,
              let name = FamilyMember.validProfileName(draft.name),
              draft.ageYears.map({ (0...120).contains($0) }) ?? true,
              draft.heightCm.map({ (50...250).contains($0) }) ?? true,
              draft.weightKg.map(BodyMetric.weight.range.contains) ?? true,
              draft.dailyEnergyTarget.map({ (1000...5000).contains($0) }) ?? true,
              draft.portion.isFinite, draft.portion > 0,
              circumferences.allSatisfy({ $0.key != .weight && $0.key.range.contains($0.value) }),
              invitation.map(canAcceptPhoneInvitation) ?? true else { return false }
        var person = draft.normalizedProfile
        person.name = name
        var next = state
        let previousWeight = next.members.first { $0.id == person.id }?.weightKg
        if let index = next.members.firstIndex(where: { $0.id == person.id }) {
            next.members[index] = person
        } else {
            guard UUID(uuidString: person.id) != nil else { return false }
            next.addProfile(person)
        }
        next.selectedMemberID = person.id
        var phone = next.phoneProfiles ?? PhoneProfiles(ownerID: person.id)
        phone.ownerID = person.id
        if let invitation { phone.receivedInvite = invitation.id }
        next.phoneProfiles = phone

        let newWeight = previousWeight == person.weightKg ? nil : person.weightKg
        if newWeight != nil || !circumferences.isEmpty {
            var entry = BodyMeasurement(memberID: person.id, measuredAt: .now, kilograms: newWeight)
            for (metric, value) in circumferences { entry[metric] = value }
            next.weightEntries = (next.weightEntries ?? []) + [entry]
        }
        return commitProfileSetup(next)
    }
}

extension DemoState {
    mutating func addProfile(_ member: FamilyMember) {
        if members.isEmpty {
            for index in slots.indices where slots[index].kind < 3 { slots[index].memberIDs = [member.id] }
        }
        members.append(member)
    }
}

struct ProfileSetupView: View {
    @EnvironmentObject private var store: LadStore
    @EnvironmentObject private var session: ProfileSetupSession
    @State private var newProfile = ProfileSetupDraft(member: .profileDraft())
    @State private var choosingProfile = false
    @State private var showImport = false
    let openInvitation: (URL) -> Void

    var body: some View {
        if !choosingProfile, let draft = session.draft ?? (store.state.members.isEmpty ? newProfile : nil) {
            MemberEditor(member: draft.member, setup: .init(
                draft: draft, openInvitation: openInvitation,
                goBack: store.state.members.isEmpty && draft.invitation == nil ? nil : { choosingProfile = true }
            )).id(draft.id)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    ProfileSetupHeader()
                    Text("Кто пользуется этим iPhone?").font(.system(.title2, design: .serif, weight: .semibold))
                    ForEach(store.state.members) { person in
                        Button { session.begin(person); choosingProfile = false } label: {
                            HStack(spacing: 10) {
                                Text(person.initials).font(.system(.headline, design: .serif))
                                    .frame(width: 36, height: 36).background(Palette.paleSage, in: Circle()).accessibilityHidden(true)
                                Text(person.name).font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Palette.sage)
                            }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 15))
                        }.buttonStyle(.plain)
                    }
                    if session.draft != nil {
                        Button { choosingProfile = false } label: { Label("Продолжить заполнение", systemImage: "arrow.right") }
                    }
                    Button { session.begin(.profileDraft()); choosingProfile = false } label: {
                        Label("Создать свой профиль", systemImage: "person.crop.circle.badge.plus")
                    }
                    Button { showImport = true } label: { Label("Открыть приглашение", systemImage: "envelope.open") }
                    if let warning = store.storageWarning { Text(warning).font(.caption).foregroundStyle(Palette.terracotta) }
                    if let warning = session.warning { Text(warning).font(.caption).foregroundStyle(Palette.terracotta) }
                }.foregroundStyle(Palette.ink).padding(21).frame(maxWidth: 510).frame(maxWidth: .infinity)
            }.background(Palette.canvas.ignoresSafeArea())
                .onChange(of: session.draft?.invitation?.id) { _, inviteID in
                    if inviteID != nil { choosingProfile = false }
                }
                .fileImporter(isPresented: $showImport, allowedContentTypes: [FamilyPhoneInvite.fileType]) { result in
                    if case .success(let url) = result { openInvitation(url) }
                }
        }
    }
}

struct ProfileSetupHeader: View {
    var invitedName: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: invitedName == nil ? "fork.knife.circle.fill" : "iphone.gen3")
                .font(.system(size: 36)).foregroundStyle(Palette.paleSage).accessibilityHidden(true)
            Text(invitedName.map { L10n.format("Приглашение для профиля «%@»", $0) } ?? "Ladlekin")
                .font(.system(.headline, design: .serif)).foregroundStyle(Palette.paleSage)
            Text("Ваш личный дневник").font(.system(.largeTitle, design: .serif, weight: .semibold))
            Text("Заполните свой профиль. Позже его можно изменить в разделе «Семья».")
                .font(.subheadline).foregroundStyle(Palette.paleSage)
        }.padding(20).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.ink.gradient, in: RoundedRectangle(cornerRadius: 23))
    }
}
