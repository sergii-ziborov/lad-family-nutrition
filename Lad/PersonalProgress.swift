import Foundation
import Combine

enum ProgressCalendar {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: L10n.languageCode)
        calendar.timeZone = .current
        return calendar
    }

    static func key(_ date: Date, calendar: Calendar = calendar) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar = calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func hasStreak(_ length: Int, days: [String: Int], calendar: Calendar = calendar) -> Bool {
        let active = Set(days.filter { $0.value > 0 }.keys)
        return active.contains { key in
            guard let start = date(key, calendar: calendar) else { return false }
            return (1..<length).allSatisfy { offset in
                calendar.date(byAdding: .day, value: offset, to: start)
                    .map { active.contains(self.key($0, calendar: calendar)) } == true
            }
        }
    }
}

enum CheckInRating: Int, Codable, CaseIterable, Identifiable {
    case veryLow = 1, low, fair, good, great

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .veryLow: "Очень плохо"
        case .low: "Плохо"
        case .fair: "Нормально"
        case .good: "Хорошо"
        case .great: "Отлично"
        }
    }

    var symbol: String {
        switch self {
        case .veryLow: "cloud.bolt.rain.fill"
        case .low: "cloud.rain.fill"
        case .fair: "cloud.fill"
        case .good: "cloud.sun.fill"
        case .great: "sun.max.fill"
        }
    }
}

enum DayOutcome: String, Codable, CaseIterable, Identifiable {
    case successful, mixed, difficult

    var id: String { rawValue }
    var title: String {
        switch self {
        case .successful: "Удалось"
        case .mixed: "Частично"
        case .difficult: "Сложный день"
        }
    }

    var symbol: String {
        switch self {
        case .successful: "checkmark"
        case .mixed: "circle.lefthalf.filled"
        case .difficult: "minus"
        }
    }
}

struct DayCheckIn: Equatable, Codable {
    var mood: CheckInRating?
    var wellbeing: CheckInRating?
    var outcome: DayOutcome?
    var note = ""

    var isEmpty: Bool { mood == nil && wellbeing == nil && outcome == nil && note.isEmpty }
}

enum ProgressGoalKind: String, Codable, CaseIterable, Identifiable {
    case checkIns, foodDiary, successfulDays, appDays, custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .checkIns: "Отмечать самочувствие"
        case .foodDiary: "Вести дневник питания"
        case .successfulDays: "Отмечать удачные дни"
        case .appDays: "Заходить в приложение"
        case .custom: "Своя цель"
        }
    }

    var symbol: String {
        switch self {
        case .checkIns: "heart.text.clipboard"
        case .foodDiary: "book.closed"
        case .successfulDays: "sun.max"
        case .appDays: "calendar.badge.checkmark"
        case .custom: "flag"
        }
    }
}

struct ProgressGoal: Equatable, Codable, Identifiable {
    var id = UUID()
    var kind: ProgressGoalKind = .checkIns
    var title = ""
    var target = 7
    var manualSteps = 0
    var startedOn: String
    var completedOn: String?

    var label: String { title.isEmpty ? L10n.text(kind.title) : title }
}

enum ProgressAward: String, Codable, CaseIterable, Identifiable {
    case firstCheckIn, sevenCheckIns, visitStreak, firstGoal

    var id: String { rawValue }
    var title: String {
        switch self {
        case .firstCheckIn: "Первый шаг"
        case .sevenCheckIns: "Внимание к себе"
        case .visitStreak: "В своём ритме"
        case .firstGoal: "У цели"
        }
    }

    var requirement: String {
        switch self {
        case .firstCheckIn: "Сохраните первую отметку дня."
        case .sevenCheckIns: "Сделайте отметки в семь разных дней."
        case .visitStreak: "Откройте приложение три дня подряд."
        case .firstGoal: "Достигните своей первой цели."
        }
    }

    var symbol: String {
        switch self {
        case .firstCheckIn: "leaf.fill"
        case .sevenCheckIns: "heart.fill"
        case .visitStreak: "flame.fill"
        case .firstGoal: "flag.fill"
        }
    }
}

struct PersonalProgress: Equatable, Codable {
    var checkIns: [String: DayCheckIn] = [:]
    var visits: [String: Int] = [:]
    var goals: [ProgressGoal] = []
    var awards: [ProgressAward: String] = [:]

    func count(for goal: ProgressGoal, foodDays: Set<String>, today: String) -> Int {
        let days: [String]
        switch goal.kind {
        case .checkIns: days = checkIns.compactMap { $0.value.wellbeing != nil ? $0.key : nil }
        case .foodDiary: days = Array(foodDays)
        case .successfulDays: days = checkIns.compactMap { $0.value.outcome == .successful ? $0.key : nil }
        case .appDays: days = visits.compactMap { $0.value > 0 ? $0.key : nil }
        case .custom: return goal.manualSteps
        }
        return days.filter { $0 >= goal.startedOn && $0 <= today }.count
    }

    mutating func recognize(on today: String, foodDays: Set<String>) {
        for index in goals.indices where goals[index].completedOn == nil {
            if count(for: goals[index], foodDays: foodDays, today: today) >= goals[index].target {
                goals[index].completedOn = today
            }
        }
        let milestones: [(ProgressAward, Bool)] = [
            (.firstCheckIn, !checkIns.isEmpty),
            (.sevenCheckIns, checkIns.count >= 7),
            (.visitStreak, awards[.visitStreak] == nil && ProgressCalendar.hasStreak(3, days: visits)),
            (.firstGoal, goals.contains { $0.completedOn != nil })
        ]
        for (award, earned) in milestones where earned && awards[award] == nil { awards[award] = today }
    }
}

@MainActor final class PersonalProgressStore: ObservableObject {
    @Published private var journals: [String: PersonalProgress] = [:]
    @Published private(set) var storageFailed = false
    private let directory: () throws -> URL

    init(directory: @escaping () throws -> URL = { try LocalPersonalFile.directory() }) {
        self.directory = directory
        read()
    }

    private func file() throws -> URL { try directory().appendingPathComponent("personal-progress.json") }

    private func read() {
        do {
            journals = try JSONDecoder().decode([String: PersonalProgress].self, from: Data(contentsOf: file()))
            storageFailed = false
        } catch CocoaError.fileReadNoSuchFile {
            storageFailed = false
        } catch {
            storageFailed = true
        }
    }

    func journal(for ownerID: String) -> PersonalProgress { journals[ownerID] ?? PersonalProgress() }

    @discardableResult
    func recordVisit(for ownerID: String, now: Date, foodDays: Set<String>) -> Bool {
        if storageFailed { read() }
        let today = ProgressCalendar.key(now)
        return update(ownerID, today: today, foodDays: foodDays) { journal in
            journal.visits[today, default: 0] += 1
        }
    }

    @discardableResult
    func saveCheckIn(_ draft: DayCheckIn, day: String, ownerID: String, today: String, foodDays: Set<String>) -> Bool {
        guard day <= today, ProgressCalendar.date(day) != nil else { return false }
        var entry = draft
        entry.note = String(entry.note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
        return update(ownerID, today: today, foodDays: foodDays) { journal in
            journal.checkIns[day] = entry.isEmpty ? nil : entry
        }
    }

    @discardableResult
    func saveGoal(_ draft: ProgressGoal, ownerID: String, today: String, foodDays: Set<String>) -> Bool {
        guard (1...365).contains(draft.target), draft.startedOn <= today else { return false }
        var goal = draft
        goal.title = String(goal.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard goal.kind != .custom || !goal.title.isEmpty else { return false }
        return update(ownerID, today: today, foodDays: foodDays) { journal in
            if let index = journal.goals.firstIndex(where: { $0.id == goal.id }) {
                let saved = journal.goals[index]
                goal.kind = saved.kind
                goal.startedOn = saved.startedOn
                goal.completedOn = saved.target == goal.target ? saved.completedOn : nil
                goal.manualSteps = saved.manualSteps
                journal.goals[index] = goal
            } else {
                goal.startedOn = today
                goal.completedOn = nil
                goal.manualSteps = 0
                journal.goals.insert(goal, at: 0)
            }
        }
    }

    func stepGoal(_ id: UUID, by change: Int, ownerID: String, today: String, foodDays: Set<String>) {
        update(ownerID, today: today, foodDays: foodDays) { journal in
            guard let index = journal.goals.firstIndex(where: { $0.id == id && $0.kind == .custom && $0.completedOn == nil }) else { return }
            journal.goals[index].manualSteps = min(journal.goals[index].target, max(0, journal.goals[index].manualSteps + change))
        }
    }

    @discardableResult
    func removeGoal(_ id: UUID, ownerID: String, today: String, foodDays: Set<String>) -> Bool {
        update(ownerID, today: today, foodDays: foodDays) { $0.goals.removeAll { $0.id == id } }
    }

    func recognize(ownerID: String, today: String, foodDays: Set<String>) {
        update(ownerID, today: today, foodDays: foodDays) { _ in }
    }

    @discardableResult
    private func update(_ ownerID: String, today: String, foodDays: Set<String>,
                        change: (inout PersonalProgress) -> Void) -> Bool {
        guard !storageFailed, !ownerID.isEmpty else { return false }
        let previous = journal(for: ownerID)
        var journal = previous
        change(&journal)
        journal.recognize(on: today, foodDays: foodDays)
        guard journal != previous else { return true }
        var next = journals
        next[ownerID] = journal
        do {
            try JSONEncoder().encode(next).write(to: file(), options: [.atomic, .completeFileProtection])
            journals = next
            return true
        } catch {
            storageFailed = true
            return false
        }
    }
}

extension LadStore {
    func progressFoodDays(for ownerID: String) -> Set<String> {
        Set(diary.lazy.filter { $0.memberID == ownerID && !$0.foods.isEmpty }.map { ProgressCalendar.key($0.eatenAt) })
    }
}
