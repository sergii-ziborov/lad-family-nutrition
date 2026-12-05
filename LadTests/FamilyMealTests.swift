import XCTest
@testable import Lad

final class FamilyMealTests: XCTestCase {
    @MainActor func testEachPersonIsTickedOffSeparatelyAndCanBeAddedToTheTable() throws {
        let store = LadStore()
        store.state = .initial()
        store.state.slots[store.state.slots.firstIndex { $0.id == "0-0" }!].recipeID = "pancakes"
        store.refreshClock(Calendar.current.date(byAdding: .hour, value: 12, to: store.state.startDate)!)
        let breakfast = store.slot(0, 0)
        let anna = try XCTUnwrap(store.state.members.first { $0.id == "anna" })
        let igor = try XCTUnwrap(store.state.members.first { $0.id == "igor" })

        store.toggleEaten(breakfast, member: igor)
        XCTAssertTrue(store.hasEaten(store.slot(0, 0), member: igor))
        XCTAssertFalse(store.hasEaten(store.slot(0, 0), member: anna))
        XCTAssertEqual(store.diaryEntry(for: breakfast, memberID: igor.id)?.memberName, igor.name)

        store.toggleEaten(store.slot(0, 0), member: igor)
        XCTAssertFalse(store.hasEaten(store.slot(0, 0), member: igor))

        store.state.slots[store.state.slots.firstIndex { $0.id == "0-0" }!].memberIDs = ["anna"]
        store.toggleEaten(store.slot(0, 0), member: igor)
        XCTAssertTrue(store.slot(0, 0).memberIDs.contains("igor"), "someone who ate joins the table")
        XCTAssertTrue(store.hasEaten(store.slot(0, 0), member: igor))
    }

    @MainActor func testWaterIsLoggedPerPersonAndDayAndKeptOverTheWeekRollover() throws {
        let store = LadStore()
        store.state = .initial()
        store.refreshClock(store.state.startDate)
        let anna = try XCTUnwrap(store.state.members.first)
        store.addWater(250, day: 0, memberID: anna.id)
        store.addWater(250, day: 0, memberID: anna.id)
        store.addWater(-750, day: 0, memberID: anna.id)
        XCTAssertEqual(store.water(day: 0, memberID: anna.id), 0, "never below zero")
        store.addWater(500, day: 0, memberID: anna.id)
        store.addWater(250, day: 3, memberID: anna.id)
        XCTAssertEqual(store.water(day: 0, memberID: anna.id), 500)
        XCTAssertEqual(store.water(day: 3, memberID: anna.id), 0, "future days cannot be filled in")
        let next = DemoState.nextWeek(after: store.state, now: Calendar.current.date(byAdding: .day, value: 7, to: store.state.startDate)!)
        XCTAssertEqual(next.waterLog?[WaterBalance.key(store.state.startDate, memberID: anna.id)], 500)
    }

    @MainActor func testDrinksTickedWithAMealCountAsWater() throws {
        let store = LadStore()
        store.state = .initial()
        store.refreshClock(store.state.startDate.addingTimeInterval(20 * 3600))
        let anna = try XCTUnwrap(store.state.members.first)
        let drinks = CourseBeverages.all
        let water = try XCTUnwrap(drinks.first { $0.id == CourseBeverages.waterID })
        let tea = try XCTUnwrap(drinks.first { $0.id == "course-drink-tea" })
        let wine = try XCTUnwrap(drinks.first { $0.id == "course-drink-red-wine" })
        let entry = DiaryEntry(memberID: anna.id, memberName: anna.name,
                               eatenAt: store.state.startDate.addingTimeInterval(19 * 3600), mealKind: 2,
                               foods: [DiaryFood(recipe: water, servings: 1), DiaryFood(recipe: tea, servings: 1.5),
                                       DiaryFood(recipe: wine, servings: 1)])
        XCTAssertTrue(store.saveDiaryEntry(entry))
        XCTAssertEqual(store.drinksWater(day: 0, memberID: anna.id), 500, "200 ml water + 1.5 × 200 ml tea; wine does not count")
        store.addWater(250, day: 0, memberID: anna.id)
        XCTAssertEqual(store.water(day: 0, memberID: anna.id), 750)
        XCTAssertEqual(store.water(day: 0, memberID: "mila"), 0, "only the person who drank")
    }

    @MainActor
    func testFamilyProfilesAreNotLimitedByTheOldInAppPurchase() {
        let store = LadStore()
        store.state = .initial()
        let original = store.state.members
        for name in ["Morgan", "Sam", "Casey", "Alex"] { store.addMember(name) }
        XCTAssertEqual(store.state.members.count, original.count + 4)
        XCTAssertEqual(Array(store.state.members.prefix(original.count)), original)
        XCTAssertEqual(Set(store.state.members.map(\.id)).count, store.state.members.count)
    }

    func testWaterGoalFollowsAgeAndSex() {
        var child = FamilyMember(id: "c", name: "C", goal: "", portion: 0.6, allergies: [])
        child.ageYears = 6
        XCTAssertEqual(WaterBalance.goal(for: child), 1_300)
        var woman = FamilyMember(id: "w", name: "W", goal: "", portion: 1, allergies: [])
        woman.ageYears = 35
        woman.energySex = .female
        XCTAssertEqual(WaterBalance.goal(for: woman), 1_600)
        woman.dietConditions = [.pregnancy]
        XCTAssertEqual(WaterBalance.goal(for: woman), 1_850)
        var man = FamilyMember(id: "m", name: "M", goal: "", portion: 1, allergies: [])
        man.ageYears = 39
        man.energySex = .male
        XCTAssertEqual(WaterBalance.goal(for: man), 2_000)
    }
}
