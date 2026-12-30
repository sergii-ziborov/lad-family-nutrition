import XCTest
@testable import Lad

@MainActor
final class FestiveTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func testSeasonRunsFromMidDecemberToMidJanuary() {
        for (day, expected) in [(date(2026, 12, 14), false), (date(2026, 12, 15), true), (date(2026, 12, 31), true),
                                (date(2027, 1, 14), true), (date(2027, 1, 15), false), (date(2027, 7, 1), false)] {
            XCTAssertEqual(FestiveSeason.isOn(FestiveSeason.automatic, date: day, timeZone: utc), expected, "\(day)")
        }
        XCTAssertTrue(FestiveSeason.isOn("on", date: date(2027, 7, 1), timeZone: utc))
        XCTAssertFalse(FestiveSeason.isOn("off", date: date(2026, 12, 31), timeZone: utc))
    }

    func testCountdownEndsWithTheYear() {
        XCTAssertEqual(FestiveSeason.daysLeft(date(2026, 12, 30), timeZone: utc), 2)
        XCTAssertEqual(FestiveSeason.daysLeft(date(2026, 12, 31), timeZone: utc), 1)
        XCTAssertNil(FestiveSeason.daysLeft(date(2027, 1, 1), timeZone: utc))
    }

    func testEveryTableDishIsBundledAndReadyForThePlan() throws {
        let store = LadStore()
        for id in FestiveSeason.table.flatMap(\.recipeIDs) {
            let dish = try XCTUnwrap(store.recipesByID[id], id)
            XCTAssertTrue(dish.isPlanEligible, id)
        }
    }

    /// A fresh week with the bundled menu, seen in the morning of its first day.
    private func makeStore() -> LadStore {
        let store = LadStore()
        store.state = .initial()
        store.refreshClock(Calendar.current.date(byAdding: .hour, value: 7, to: store.state.startDate)!)
        return store
    }

    func testTableGoesIntoOneMealAndCanBeUndone() throws {
        let store = makeStore()
        XCTAssertTrue(store.hasSelectedCourses)
        let slot = try XCTUnwrap(store.defaultHolidayTableSlot ?? store.holidayTableSlots.first)
        let before = store.state.slots
        // A lunch dish, a dinner dish and a dessert: the festive table ignores lunch and dinner tags.
        let ids = ["photo3_olivier_yogurt", "photo5_orange_cinnamon_duck", "photo5_baked_apple_mandarin_yogurt"]
        let preview = store.makeHolidayTablePreview(recipeIDs: ids, slot: slot)
        XCTAssertEqual(preview.changes.count, 1)
        store.applyReplan(preview)
        let updated = try XCTUnwrap(store.state.slots.first { $0.id == slot.id })
        XCTAssertEqual(updated.recipeID, "photo5_orange_cinnamon_duck")
        XCTAssertEqual(Set(updated.extraRecipeIDs ?? []), ["photo3_olivier_yogurt", "photo5_baked_apple_mandarin_yogurt"])
        XCTAssertEqual(store.state.slots.filter { $0.id != slot.id }.map(\.recipeID), before.filter { $0.id != slot.id }.map(\.recipeID))
        store.undoReplan()
        XCTAssertEqual(store.state.slots.first { $0.id == slot.id }?.recipeID, slot.recipeID)
        XCTAssertEqual(store.state.slots.first { $0.id == slot.id }?.extraRecipeIDs ?? [], slot.extraRecipeIDs ?? [])
    }

    func testTableRefusesADishAgainstAnAllergy() throws {
        let store = makeStore()
        let slot = try XCTUnwrap(store.defaultHolidayTableSlot ?? store.holidayTableSlots.first)
        let person = try XCTUnwrap(slot.memberIDs.first)
        let index = try XCTUnwrap(store.state.members.firstIndex { $0.id == person })
        XCTAssertFalse(store.makeHolidayTablePreview(recipeIDs: ["photo2_boiled_shrimp"], slot: slot).changes.isEmpty)
        store.state.members[index].allergies = ["Ракообразные"]
        XCTAssertTrue(store.makeHolidayTablePreview(recipeIDs: ["photo2_boiled_shrimp"], slot: slot).changes.isEmpty)
    }
}
