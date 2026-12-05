import XCTest
@testable import Lad

final class PersonalProgressTests: XCTestCase {
    @MainActor
    func testScoresAndAwardsStayOnTheDeviceAndSeparateByOwner() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PersonalProgressStore { folder }
        let day = "2026-12-05"
        let first = DayCheckIn(mood: .low, wellbeing: .good, outcome: .mixed, note: "  Walk  ")
        XCTAssertTrue(store.saveCheckIn(first, day: day, ownerID: "owner", today: day, foodDays: []))
        XCTAssertFalse(store.saveCheckIn(first, day: "2026-12-06", ownerID: "owner", today: day, foodDays: []))
        XCTAssertTrue(store.journal(for: "relative").checkIns.isEmpty)

        let reopened = PersonalProgressStore { folder }
        XCTAssertEqual(reopened.journal(for: "owner").checkIns[day]?.note, "Walk")
        XCTAssertEqual(reopened.journal(for: "owner").awards[.firstCheckIn], day)
        XCTAssertTrue(reopened.saveCheckIn(DayCheckIn(), day: day, ownerID: "owner", today: day, foodDays: []))
        XCTAssertTrue(reopened.journal(for: "owner").checkIns.isEmpty)
        XCTAssertEqual(reopened.journal(for: "owner").awards[.firstCheckIn], day)
    }

    @MainActor
    func testCustomAndAutomaticGoalsRecognizeRealProgressOnce() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PersonalProgressStore { folder }
        let start = "2026-12-05"
        let next = "2026-12-06"
        let owner = "owner"
        let goal = ProgressGoal(kind: .checkIns, target: 2, startedOn: start)
        XCTAssertTrue(store.saveGoal(goal, ownerID: owner, today: start, foodDays: []))
        XCTAssertTrue(store.saveCheckIn(DayCheckIn(wellbeing: .good), day: "2026-12-04", ownerID: owner, today: start, foodDays: []))
        XCTAssertTrue(store.saveCheckIn(DayCheckIn(mood: .good), day: start, ownerID: owner, today: start, foodDays: []))
        XCTAssertEqual(store.journal(for: owner).count(for: goal, foodDays: [], today: start), 0)

        XCTAssertTrue(store.saveCheckIn(DayCheckIn(wellbeing: .fair), day: start, ownerID: owner, today: start, foodDays: []))
        XCTAssertTrue(store.saveCheckIn(DayCheckIn(wellbeing: .good), day: next, ownerID: owner, today: next, foodDays: []))
        XCTAssertEqual(store.journal(for: owner).goals.first?.completedOn, next)
        XCTAssertEqual(store.journal(for: owner).awards[.firstGoal], next)

        let custom = ProgressGoal(kind: .custom, title: "Walk", target: 1, startedOn: next)
        XCTAssertTrue(store.saveGoal(custom, ownerID: owner, today: next, foodDays: []))
        store.stepGoal(custom.id, by: 1, ownerID: owner, today: next, foodDays: [])
        store.stepGoal(custom.id, by: 1, ownerID: owner, today: "2026-12-07", foodDays: [])
        let saved = try XCTUnwrap(store.journal(for: owner).goals.first { $0.id == custom.id })
        XCTAssertEqual(saved.manualSteps, 1)
        XCTAssertEqual(saved.completedOn, next)
    }

    @MainActor
    func testConsecutiveVisitsAcrossMonthUseDaysAndPreserveCounts() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PersonalProgressStore { folder }
        for day in ["2026-11-29", "2026-11-29", "2026-11-30", "2026-12-01"] {
            XCTAssertTrue(store.recordVisit(for: "owner", now: try XCTUnwrap(ProgressCalendar.date(day)), foodDays: []))
        }
        XCTAssertEqual(store.journal(for: "owner").visits["2026-11-29"], 2)
        XCTAssertEqual(store.journal(for: "owner").awards[.visitStreak], "2026-12-01")
    }

    @MainActor
    func testUnreadableLocalJournalIsNeverReplaced() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("personal-progress.json")
        let contents = Data("unreadable".utf8)
        try contents.write(to: file)
        let store = PersonalProgressStore { folder }
        XCTAssertTrue(store.storageFailed)
        XCTAssertFalse(store.recordVisit(for: "owner", now: .now, foodDays: []))
        XCTAssertEqual(try Data(contentsOf: file), contents)
    }

    func testShoppingMonthEndsBeforeTheFirstDayOfNextMonth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Jerusalem"))
        let now = try XCTUnwrap(ProgressCalendar.date("2026-12-05", calendar: calendar))
        let lastMonth = try XCTUnwrap(ProgressCalendar.date("2026-11-30", calendar: calendar))
        let nextMonth = try XCTUnwrap(ProgressCalendar.date("2027-01-01", calendar: calendar))
        let month = try XCTUnwrap(ShoppingMonth(containing: now, calendar: calendar))
        XCTAssertTrue(month.contains(now))
        XCTAssertFalse(month.contains(lastMonth))
        XCTAssertFalse(month.contains(nextMonth))
        XCTAssertTrue(month.includesPendingItem(due: lastMonth))
        XCTAssertTrue(month.includesPendingItem(due: nil))
        XCTAssertFalse(month.includesPendingItem(due: nextMonth))
    }

    private func scratchFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }
}
