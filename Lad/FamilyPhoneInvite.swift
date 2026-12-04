import SwiftUI
import UniformTypeIdentifiers

struct PhoneProfiles: Codable, Equatable {
    var ownerID: String
    var sentInvites: [String: UUID] = [:]
    var receivedInvite: UUID? = nil
}

struct FamilyPhoneInvite: Codable, Identifiable, Equatable {
    static let fileType = UTType(exportedAs: "app.lad.family.profile-invitation")
    static let fileExtension = "ladinvite"
    var version = 1
    let id: UUID
    let memberName: String

    var isValid: Bool {
        version == 1 && !memberName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && memberName.count <= 80
    }

    static func open(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: 4097), data.count <= 4096 else { throw CocoaError(.fileReadCorruptFile) }
        let invite = try JSONDecoder().decode(Self.self, from: data)
        guard invite.isValid else { throw CocoaError(.fileReadCorruptFile) }
        return invite
    }

    func makeExport() throws -> DiaryExport {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lad-invite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        let url = folder.appendingPathComponent("Ladlekin.\(Self.fileExtension)")
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtection])
        return DiaryExport(url: url)
    }
}

extension DemoState {
    var phoneOwner: FamilyMember? {
        if let id = phoneProfiles?.ownerID { return members.first { $0.id == id } }
        return members.count == 1 ? members.first : nil
    }
}

extension LadStore {
    func identifyPhoneOwner(_ memberID: String) -> Bool {
        guard !protectedStateReadFailed, state.phoneOwner == nil,
              state.members.contains(where: { $0.id == memberID }) else { return false }
        state.phoneProfiles = PhoneProfiles(ownerID: memberID)
        return true
    }

    func phoneInvitation(for memberID: String) -> FamilyPhoneInvite? {
        guard !protectedStateReadFailed, let owner = state.phoneOwner, owner.id != memberID,
              let member = state.members.first(where: { $0.id == memberID }) else { return nil }
        let name = String(member.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        var profiles = state.phoneProfiles ?? PhoneProfiles(ownerID: owner.id)
        let id = profiles.sentInvites[memberID] ?? UUID()
        let invite = FamilyPhoneInvite(id: id, memberName: name)
        guard invite.isValid else { return nil }
        if profiles.sentInvites[memberID] == nil {
            profiles.sentInvites[memberID] = id
            state.phoneProfiles = profiles
        }
        return invite
    }

    func existingProfile(for invite: FamilyPhoneInvite) -> FamilyMember? {
        if let owner = state.phoneOwner { return owner }
        let matches = state.members.filter { $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(invite.memberName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }
        return matches.count == 1 ? matches.first : nil
    }

    func acceptPhoneInvitation(_ invite: FamilyPhoneInvite) -> Bool {
        guard !protectedStateReadFailed, invite.isValid,
              !((state.phoneProfiles?.sentInvites.values.contains(invite.id)) ?? false) else { return false }
        var next = state
        let member: FamilyMember
        if let existing = existingProfile(for: invite) {
            member = existing
        } else {
            member = FamilyMember(id: UUID().uuidString,
                                  name: invite.memberName.trimmingCharacters(in: .whitespacesAndNewlines),
                                  goal: "Без цели по весу", portion: 1, allergies: [])
            next.addProfile(member)
        }
        var profiles = next.phoneProfiles ?? PhoneProfiles(ownerID: member.id)
        profiles.ownerID = member.id
        profiles.receivedInvite = invite.id
        next.phoneProfiles = profiles
        next.selectedMemberID = member.id
        state = next
        return true
    }
}

struct PhoneInvitationSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let invite: FamilyPhoneInvite
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 15) {
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 28, weight: .medium)).foregroundStyle(Palette.sage)
                    .frame(width: 60, height: 60).background(Palette.paleSage, in: Circle())
                Text("Приглашение")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                Text(invite.memberName).font(.title3.weight(.semibold)).foregroundStyle(Palette.sage)
                if let member = store.existingProfile(for: invite) {
                    Text(L10n.format("На этом iPhone приглашение будет связано с профилем «%@».", member.name))
                } else {
                    Text("На этом iPhone появится ваш личный профиль для замеров.")
                }
                Text("Замеры, меню и дневник ведутся отдельно на каждом iPhone.")
                    .font(.subheadline).foregroundStyle(Palette.muted)
                Button {
                    if store.acceptPhoneInvitation(invite) { dismiss() }
                    else { failed = true }
                } label: {
                    Text("Подключить этот iPhone").frame(maxWidth: .infinity).padding(6).foregroundStyle(.white)
                }.buttonStyle(.borderedProminent)
                Spacer(minLength: 0)
            }.padding(24).foregroundStyle(Palette.ink).frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.canvas.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
                .alert("Не удалось открыть приглашение", isPresented: $failed) { Button("Готово", role: .cancel) {} }
        }
    }
}
