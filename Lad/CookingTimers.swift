import SwiftUI
import UserNotifications
import AudioToolbox

/// Kitchen timers started from the minutes written in a cooking step.
/// A timer keeps its end time, so it survives leaving the step, closing the
/// cooking screen or the app; a local notification rings when the app is not
/// in front, and the app itself rings and buzzes when it is.
@MainActor final class CookingTimers: ObservableObject {
    static let shared = CookingTimers()

    struct Item: Identifiable, Codable, Equatable {
        let id: String
        let recipeID: String
        let step: Int
        let title: String
        let seconds: Int
        var endsAt: Date
    }

    @Published private(set) var items: [Item] = []
    @Published private(set) var finished: Set<String> = []
    private var ticker: Timer?
    private let storageKey = "lad.cookingTimers"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([Item].self, from: data) {
            // Timers that ended long ago are no longer news.
            items = saved.filter { $0.endsAt > Date.now.addingTimeInterval(-15 * 60) }
            finished = Set(items.filter { $0.endsAt <= .now }.map(\.id))
        }
        updateTicker()
    }

    func item(_ id: String) -> Item? { items.first { $0.id == id } }

    func remaining(_ item: Item, now: Date = .now) -> Int { max(0, Int(item.endsAt.timeIntervalSince(now).rounded(.up))) }

    func start(id: String, recipeID: String, step: Int, title: String, seconds: Int) {
        stop(id)
        let item = Item(id: id, recipeID: recipeID, step: step, title: title, seconds: seconds,
                        endsAt: Date.now.addingTimeInterval(TimeInterval(seconds)))
        items.append(item)
        save(); updateTicker()
        Task { await notify(item) }
    }

    func addMinute(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].endsAt = max(items[index].endsAt, .now).addingTimeInterval(60)
        finished.remove(id)
        save(); updateTicker()
        let item = items[index]
        Task { await notify(item) }
    }

    func stop(_ id: String) {
        items.removeAll { $0.id == id }
        finished.remove(id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID(id)])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationID(id)])
        save(); updateTicker()
    }

    private static func notificationID(_ id: String) -> String { "lad.timer." + id }

    private func notify(_ item: Item) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        let content = UNMutableNotificationContent()
        content.title = L10n.text("Таймер готовки")
        content.body = L10n.format("Время вышло: %@", item.title)
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let interval = max(1, item.endsAt.timeIntervalSinceNow)
        try? await center.add(UNNotificationRequest(identifier: Self.notificationID(item.id), content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)))
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: storageKey)
    }

    private func updateTicker() {
        let waiting = items.contains { !finished.contains($0.id) }
        if waiting, ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                Task { @MainActor in CookingTimers.shared.tick() }
            }
        } else if !waiting {
            ticker?.invalidate(); ticker = nil
        }
    }

    private func tick() {
        let now = Date.now
        var rang = false
        for item in items where item.endsAt <= now && !finished.contains(item.id) {
            finished.insert(item.id); rang = true
        }
        if rang {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            AudioServicesPlayAlertSound(1005)
        }
        updateTicker()
    }
}

extension StepAction.Duration {
    /// The timer takes the shorter end of «5–6 мин»: it rings when it is time to
    /// check, and the step's «пока …» says what to look for.
    var timerSeconds: Int? {
        let first = value.split(whereSeparator: { "–-—".contains($0) }).first.map(String.init) ?? value
        guard let number = Double(first.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              number > 0 else { return nil }
        let unitSeconds: Double = unit == .seconds ? 1 : unit == .minutes ? 60 : 3600
        let seconds = Int((number * unitSeconds).rounded())
        return (5...12 * 3600).contains(seconds) ? seconds : nil
    }
}

enum TimerText {
    static func clock(_ seconds: Int) -> String {
        let hours = seconds / 3600, minutes = seconds / 60 % 60, rest = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }

    /// A short name for the notification and the timer bar: the start of the action.
    static func title(_ text: String) -> String {
        let words = text.split(separator: " ")
        return words.count > 6 ? words.prefix(6).joined(separator: " ") + "…" : text
    }
}

/// The time chip of a step that is also a timer: tap to start, it counts down
/// in place with a ring, and turns terracotta and rings when the time is up.
struct StepTimerChip: View {
    @ObservedObject private var timers = CookingTimers.shared
    let id: String
    let recipeID: String
    let step: Int
    let title: String
    let duration: StepAction.Duration
    let seconds: Int
    let compact: Bool

    var body: some View {
        if let item = timers.item(id) {
            if timers.finished.contains(id) { finishedChip(item) } else { runningChip(item) }
        } else {
            Button {
                timers.start(id: id, recipeID: recipeID, step: step, title: title, seconds: seconds)
            } label: {
                Label(duration.label, systemImage: "play.fill")
                    .font(.system(size: compact ? 11 : 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 4 : 7)
                    .background(Palette.sage, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.format("Запустить таймер: %@", duration.label))
            #if DEBUG
            .onAppear {
                if ProcessInfo.processInfo.arguments.contains("--screenshot-timer") {
                    timers.start(id: id, recipeID: recipeID, step: step, title: title, seconds: seconds)
                }
            }
            #endif
        }
    }

    private func runningChip(_ item: CookingTimers.Item) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = timers.remaining(item, now: context.date)
            HStack(spacing: compact ? 5 : 8) {
                ZStack {
                    Circle().stroke(Palette.sage.opacity(0.2), lineWidth: compact ? 2.5 : 3)
                    Circle().trim(from: 0, to: CGFloat(left) / CGFloat(max(1, item.seconds)))
                        .stroke(Palette.sage, style: StrokeStyle(lineWidth: compact ? 2.5 : 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: left)
                }
                .frame(width: compact ? 13 : 18, height: compact ? 13 : 18)
                Text(TimerText.clock(left)).monospacedDigit()
                    .font(.system(size: compact ? 12 : 15, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText(countsDown: true))
                Button { timers.addMinute(id) } label: {
                    Text(L10n.text("+1 мин")).font(.system(size: compact ? 10 : 12, weight: .bold))
                        .foregroundStyle(Palette.sage)
                        .padding(.horizontal, compact ? 5 : 7).padding(.vertical, compact ? 2 : 3)
                        .background(.white, in: Capsule())
                }.buttonStyle(.plain)
                Button { timers.stop(id) } label: {
                    Image(systemName: "xmark").font(.system(size: compact ? 9 : 11, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: compact ? 16 : 22, height: compact ? 16 : 22)
                }.buttonStyle(.plain)
                .accessibilityLabel(L10n.text("Остановить таймер"))
            }
            .padding(.leading, compact ? 7 : 10).padding(.trailing, compact ? 3 : 5).padding(.vertical, compact ? 3 : 5)
            .background(Palette.paleSage, in: Capsule())
            .overlay(Capsule().stroke(Palette.sage.opacity(0.5), lineWidth: 1))
        }
    }

    private func finishedChip(_ item: CookingTimers.Item) -> some View {
        FinishedTimerLabel(compact: compact) { timers.stop(id) } more: { timers.addMinute(id) }
    }
}

private struct FinishedTimerLabel: View {
    let compact: Bool
    let done: () -> Void
    let more: () -> Void
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: compact ? 5 : 8) {
            Button(action: done) {
                Label(L10n.text("Время! Проверьте"), systemImage: "bell.fill")
                    .font(.system(size: compact ? 11 : 14, weight: .bold))
                    .foregroundStyle(.white)
            }.buttonStyle(.plain)
            Button(action: more) {
                Text(L10n.text("+1 мин")).font(.system(size: compact ? 10 : 12, weight: .bold))
                    .foregroundStyle(Palette.terracotta)
                    .padding(.horizontal, compact ? 5 : 7).padding(.vertical, compact ? 2 : 3)
                    .background(.white, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 4 : 7)
        .background(Palette.terracotta, in: Capsule())
        .scaleEffect(pulse ? 1.06 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Timers of this recipe that belong to other steps, so a stew left to simmer
/// on step 2 stays in sight while you work on step 4.
struct CookingTimersBar: View {
    @ObservedObject private var timers = CookingTimers.shared
    let recipeID: String
    let currentStep: Int

    var body: some View {
        let others = timers.items.filter { $0.recipeID == recipeID && $0.step != currentStep }
        if !others.isEmpty {
            VStack(spacing: 6) {
                ForEach(others) { item in
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let done = timers.finished.contains(item.id)
                        HStack(spacing: 10) {
                            Image(systemName: done ? "bell.fill" : "timer")
                                .foregroundStyle(done ? .white : Palette.sage)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L10n.format("Шаг %d", item.step + 1)).font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(done ? .white.opacity(0.85) : Palette.terracotta)
                                Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                    .foregroundStyle(done ? .white : Palette.ink)
                            }
                            Spacer(minLength: 6)
                            Text(done ? L10n.text("Время!") : TimerText.clock(timers.remaining(item, now: context.date)))
                                .monospacedDigit().font(.system(size: 16, weight: .bold))
                                .foregroundStyle(done ? .white : Palette.ink)
                            Button { timers.stop(item.id) } label: {
                                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(done ? .white : Palette.muted).frame(width: 26, height: 26)
                            }.buttonStyle(.plain).accessibilityLabel(L10n.text("Остановить таймер"))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(done ? Palette.terracotta : .white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line, lineWidth: done ? 0 : 1))
                    }
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
