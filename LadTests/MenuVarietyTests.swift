import XCTest
@testable import Lad

final class MenuVarietyTests: XCTestCase {
    /// The week planner used to pick the same 18 dishes every week: a per-product
    /// shortage penalty crowned the dishes with the fewest ingredients, and nothing
    /// remembered last week. Four weeks must now reach a good part of the course.
    @MainActor func testWeeklyMenusMoveThroughTheCourse() {
        let store = LadStore()
        store.state = .initial()
        var counts: [String: Int] = [:]
        for week in 0..<4 {
            if week > 0 {
                store.state = DemoState.nextWeek(after: store.state,
                                                 now: Calendar.current.date(byAdding: .day, value: 7, to: store.state.startDate)!)
            }
            store.refreshClock(store.state.startDate)
            store.proposeWeekMenu()
            if let preview = store.replanPreview { store.applyReplan(preview) }
            for slot in store.state.slots where slot.recipeID != Recipe.unplanned.id {
                counts[slot.recipeID, default: 0] += 1
            }
        }
        XCTAssertGreaterThanOrEqual(counts.count, 60, "distinct dishes in four weeks")
        XCTAssertLessThanOrEqual(counts.values.max() ?? 0, 2, "no dish more than twice in four weeks")
        XCTAssertLessThanOrEqual(store.state.recentWeeks?.count ?? 0, 3)
    }

    func testWeekShuffleIsStableAndBounded() {
        let first = MenuVariety.weekShuffle(recipeID: "pancakes", kind: 0, week: 47)
        XCTAssertEqual(first, MenuVariety.weekShuffle(recipeID: "pancakes", kind: 0, week: 47))
        XCTAssertTrue((0...30).contains(first))
        XCTAssertEqual(MenuVariety.recentWeeksPenalty(recipeID: "a", weeks: [["a"], ["b"], ["a"]]), 115)
    }
}
