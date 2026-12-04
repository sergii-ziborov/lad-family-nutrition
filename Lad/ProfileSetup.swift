import SwiftUI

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

extension LadStore {
    @discardableResult func completeProfileSetup(name: String, age: Int?, height: Double?, weight: Double?,
                                                   existingID: String? = nil) -> Bool {
        guard state.requiresProfileSetup, !protectedStateReadFailed else { return false }
        var next = state
        let member: FamilyMember
        if let existingID {
            guard let existing = next.members.first(where: { $0.id == existingID }) else { return false }
            member = existing
        } else {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...80).contains(trimmed.count), age.map({ (0...120).contains($0) }) ?? true,
                  height.map({ (50...250).contains($0) }) ?? true,
                  weight.map(BodyMetric.weight.range.contains) ?? true else { return false }
            member = FamilyMember(id: UUID().uuidString, name: trimmed, goal: "Без цели по весу", portion: 1, allergies: [],
                                  ageYears: age, heightCm: height, weightKg: weight)
            next.addProfile(member)
        }
        next.selectedMemberID = member.id
        next.phoneProfiles = PhoneProfiles(ownerID: member.id)
        state = next
        return true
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
    @State private var name = ""
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var selectedProfile: String?
    @State private var showImport = false
    @State private var setupFailed = false
    let openInvitation: (URL) -> Void

    private var nameIsValid: Bool { (1...80).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count) }
    private var issue: String? {
        if !age.trimmingCharacters(in: .whitespaces).isEmpty && Int(age.trimmingCharacters(in: .whitespaces)).map({ (0...120).contains($0) }) != true {
            return L10n.text("Проверьте возраст: от 0 до 120 полных лет.")
        }
        if !height.trimmingCharacters(in: .whitespaces).isEmpty && number(height, in: 50...250) == nil {
            return L10n.text("Проверьте рост: от 50 до 250 см.")
        }
        if !weight.trimmingCharacters(in: .whitespaces).isEmpty && number(weight, in: BodyMetric.weight.range) == nil {
            return L10n.text("Проверьте вес: от 10 до 500 кг.")
        }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "fork.knife.circle.fill").font(.system(size: 43)).foregroundStyle(Palette.paleSage)
                    Text("Ladlekin").font(.system(.headline, design: .serif)).foregroundStyle(Palette.paleSage)
                    Text("Ваш личный дневник").font(.system(.largeTitle, design: .serif, weight: .semibold))
                    Text("Создайте свой профиль, чтобы записывать питание и следить за замерами.")
                        .font(.subheadline).foregroundStyle(Palette.paleSage)
                }.padding(22).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.ink.gradient, in: RoundedRectangle(cornerRadius: 26))

                if !store.state.members.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Кто пользуется этим iPhone?").font(.system(.title2, design: .serif, weight: .semibold))
                        ForEach(store.state.members) { member in
                            Button { selectedProfile = selectedProfile == member.id ? nil : member.id } label: {
                                HStack(spacing: 10) {
                                    Text(member.initials).font(.system(.headline, design: .serif))
                                        .frame(width: 36, height: 36).background(Palette.paleSage, in: Circle()).accessibilityHidden(true)
                                    Text(member.name).font(.headline)
                                    Spacer()
                                    Image(systemName: selectedProfile == member.id ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(Palette.sage)
                                }.padding(10).background(.white, in: RoundedRectangle(cornerRadius: 15))
                            }.buttonStyle(.plain).accessibilityAddTraits(selectedProfile == member.id ? .isSelected : [])
                        }
                    }
                }
                if selectedProfile == nil {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Ваш профиль").font(.system(.title2, design: .serif, weight: .semibold))
                        VStack(spacing: 0) {
                            TextField(L10n.text("Имя или псевдоним"), text: $name)
                                .textContentType(.givenName).textInputAutocapitalization(.words).padding(14)
                            Divider().padding(.leading, 14)
                            optionalField("Возраст, полных лет", value: $age, keyboard: .numberPad)
                            Divider().padding(.leading, 14)
                            optionalField("Рост, см", value: $height, keyboard: .decimalPad)
                            Divider().padding(.leading, 14)
                            optionalField("Вес, кг", value: $weight, keyboard: .decimalPad)
                        }.background(.white, in: RoundedRectangle(cornerRadius: 19))
                        Text("Возраст, рост и вес можно добавить позже. Они помогают рассчитывать порции.")
                            .font(.caption).foregroundStyle(Palette.muted)
                        if let issue { Text(issue).font(.caption).foregroundStyle(Palette.terracotta) }
                    }
                }
                Button(action: finish) {
                    Label("Открыть мой дневник", systemImage: "arrow.right").font(.headline)
                        .frame(maxWidth: .infinity).padding(15).foregroundStyle(.white)
                        .background(Palette.sage, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain).disabled(!canContinue).opacity(canContinue ? 1 : 0.5)
                Button { showImport = true } label: { Label("Открыть приглашение", systemImage: "envelope.open") }
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                if let warning = store.storageWarning { Text(warning).font(.caption).foregroundStyle(Palette.terracotta) }
            }.foregroundStyle(Palette.ink).padding(21).frame(maxWidth: 510).frame(maxWidth: .infinity)
        }.background(Palette.canvas.ignoresSafeArea()).scrollDismissesKeyboard(.interactively)
            .fileImporter(isPresented: $showImport, allowedContentTypes: [FamilyPhoneInvite.fileType]) { result in
                if case .success(let url) = result { openInvitation(url) }
            }
            .alert("Не удалось сохранить профиль", isPresented: $setupFailed) { Button("Готово", role: .cancel) {} }
    }

    private var canContinue: Bool {
        !store.protectedStateReadFailed && (selectedProfile != nil || (nameIsValid && issue == nil))
    }

    private func optionalField(_ title: String, value: Binding<String>, keyboard: UIKeyboardType) -> some View {
        HStack {
            Text(L10n.text(title)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 10)
            TextField(L10n.text("Не указано"), text: value).keyboardType(keyboard)
                .multilineTextAlignment(.trailing).frame(width: 110).accessibilityLabel(L10n.text(title))
        }.padding(14)
    }

    private func number(_ text: String, in range: ClosedRange<Double>) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              range.contains(value) else { return nil }
        return value
    }

    private func finish() {
        setupFailed = !store.completeProfileSetup(name: name, age: Int(age.trimmingCharacters(in: .whitespaces)),
                                                  height: number(height, in: 50...250), weight: number(weight, in: BodyMetric.weight.range),
                                                  existingID: selectedProfile)
    }
}
