import LocalAuthentication
import SwiftUI

@MainActor
final class AppAccessLock: ObservableObject {
    static let preferenceKey = "lad.appAccessLock"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published private(set) var isAuthenticating = false
    @Published private(set) var errorMessage: String?
    private let defaults: UserDefaults
    private let verifyIdentity: (LAContext, String) async throws -> Bool
    private var authenticationSession = UUID()
    private var context: LAContext?

    init(defaults: UserDefaults = .standard, verifyIdentity: ((LAContext, String) async throws -> Bool)? = nil) {
        self.defaults = defaults
        self.verifyIdentity = verifyIdentity ?? Self.verifyWithSystem
        let enabled = defaults.bool(forKey: Self.preferenceKey)
        isEnabled = enabled
        isLocked = enabled
    }

    func coversContent(phase: ScenePhase) -> Bool {
        isEnabled && (isLocked || phase != .active)
    }

    func enteredBackground() {
        authenticationSession = UUID()
        context?.invalidate()
        context = nil
        isAuthenticating = false
        if isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isEnabled, isLocked, await authenticate() else { return }
        isLocked = false
    }

    func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled, await authenticate() else { return }
        defaults.set(enabled, forKey: Self.preferenceKey)
        isEnabled = enabled
        isLocked = false
    }

    private func authenticate() async -> Bool {
        guard !isAuthenticating else { return false }
        errorMessage = nil
        let context = LAContext()
        context.touchIDAuthenticationAllowableReuseDuration = 0
        let session = UUID()
        authenticationSession = session
        self.context = context
        isAuthenticating = true
        defer {
            if authenticationSession == session {
                self.context = nil
                isAuthenticating = false
            }
        }
        do {
            let verified = try await verifyIdentity(context, L10n.text("Подтвердите доступ к Ladlekin."))
            return verified && authenticationSession == session
        } catch {
            guard authenticationSession == session else { return false }
            switch (error as? LAError)?.code {
            case .userCancel, .systemCancel, .appCancel:
                break
            case .passcodeNotSet:
                errorMessage = L10n.text("Для замка настройте код-пароль iPhone.")
            default:
                errorMessage = L10n.text("Не удалось подтвердить доступ. Попробуйте ещё раз.")
            }
            return false
        }
    }

    private static func verifyWithSystem(_ context: LAContext, reason: String) async throws -> Bool {
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? LAError(.passcodeNotSet) as NSError
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }
}

struct AppLockedView: View {
    @EnvironmentObject private var lock: AppAccessLock
    let isActive: Bool

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.title).foregroundStyle(Palette.sage)
                .accessibilityHidden(true)
            Text("Ladlekin закрыт")
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
            if isActive {
                Text("Используйте Face ID, Touch ID или код-пароль iPhone.")
                    .foregroundStyle(Palette.muted)
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("Открыть Ladlekin", systemImage: "lock.open")
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(lock.isAuthenticating)
                if let error = lock.errorMessage { Text(error).font(.footnote).foregroundStyle(Palette.terracotta) }
            }
        }
        .padding(26)
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.canvas.ignoresSafeArea())
    }
}
