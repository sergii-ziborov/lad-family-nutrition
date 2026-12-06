import SwiftUI
import XCTest
@testable import Lad

final class PersonalCookbookTests: XCTestCase {
    @MainActor
    func testOwnCuisineFeedsMenuAndPurchasesAndSurvivesWeekRollover() throws {
        let store = LadStore()
        var person = FamilyMember(id: "adult", name: "Test", goal: "", portion: 1, allergies: [])
        person.automaticPortions = false
        store.state = .initial(members: [person])
        store.deselectAllCourses()
        store.refreshClock(store.state.startDate)
        let kitchen = PersonalKitchen(name: "Weeknight meals")
        let dish = PersonalDish(kitchenID: kitchen.id, name: "My own dish", minutes: 30, servings: 2,
                                ingredients: [PersonalDish.ingredient(named: "Carrot", amount: 240, unit: "г")],
                                steps: ["Cut the carrots", "Boil until soft"])
        XCTAssertTrue(store.savePersonalKitchen(kitchen))
        XCTAssertTrue(store.savePersonalDish(dish))
        XCTAssertEqual(store.personalCookbook.courses.first?.recipeIDs, [dish.id])
        XCTAssertTrue(store.selectedCourses.isEmpty)
        store.toggleCourse(kitchen.id)
        let recipe = try XCTUnwrap(store.visibleRecipes.first { $0.id == dish.id })
        XCTAssertEqual(recipe.ingredients.first?.name, "Морковь")
        XCTAssertEqual(recipe.baseServings, 2)
        XCTAssertNil(store.assign(recipe, to: store.slot(0, 0)))
        XCTAssertTrue(store.chooserRecipes(for: store.slot(0, 0)).contains { $0.id == dish.id })
        let shopping = store.shoppingPlanRequirements.shoppingNeeds(for: [store.slot(0, 0).id])
        XCTAssertEqual(shopping.first { $0.name == recipe.ingredients.first?.name }?.missing, 120)
        XCTAssertNil(store.cloudSnapshot().state.personalCookbook)

        let encoded = try JSONEncoder().encode(store.state)
        let restored = try JSONDecoder().decode(DemoState.self, from: encoded)
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 7, to: store.state.startDate))
        let nextWeek = DemoState.nextWeek(after: restored, now: tomorrow)
        XCTAssertEqual(nextWeek.personalCookbook?.visibleDishes, [dish])
        XCTAssertTrue(nextWeek.activeCourseIDs?.contains(kitchen.id) == true)
    }

    @MainActor
    func testArchiveRemovesFutureShoppingWithoutErasingFoodHistory() throws {
        let store = LadStore()
        let person = FamilyMember(id: "adult", name: "Test", goal: "", portion: 1, allergies: [])
        store.state = .initial(members: [person])
        store.state.activeCourseIDs = []
        store.refreshClock(store.state.startDate)
        let dish = PersonalDish(name: "Carrots", ingredients: [
            Ingredient(name: "Морковь", amount: 200, unit: "г", category: "Овощи")
        ], steps: ["Cook"])
        XCTAssertTrue(store.savePersonalDish(dish))
        store.toggleCourse(dish.kitchenID)
        let recipe = try XCTUnwrap(store.recipesByID[dish.id])
        XCTAssertNil(store.assign(recipe, to: store.slot(0, 0)))
        XCTAssertNil(store.assign(recipe, to: store.slot(0, 1)))
        store.toggleEaten(store.slot(0, 0))
        XCTAssertTrue(store.archivePersonalDish(dish.id))
        XCTAssertTrue(store.slot(0, 1).recipeID == Recipe.unplanned.id)
        XCTAssertFalse(store.visibleRecipes.contains { $0.id == dish.id })
        XCTAssertEqual(store.diary.first?.foods.first?.displayTitle, dish.name)
        XCTAssertEqual(store.recipe(store.slot(0, 0)).id, dish.id)
    }

    @MainActor
    func testAppLockRequiresAuthenticationForChangesAndAfterBackgrounding() async throws {
        let suite = "lad-access-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var verify = false
        let lock = AppAccessLock(defaults: defaults, verifyIdentity: { _, _ in verify })
        XCTAssertFalse(lock.coversContent(phase: .inactive))
        await lock.setEnabled(true)
        XCTAssertFalse(lock.isEnabled)
        verify = true
        await lock.setEnabled(true)
        XCTAssertTrue(lock.isEnabled)
        XCTAssertFalse(lock.coversContent(phase: .active))
        XCTAssertTrue(lock.coversContent(phase: .inactive))
        lock.enteredBackground()
        XCTAssertTrue(lock.isLocked)
        verify = false
        await lock.unlock()
        XCTAssertTrue(lock.isLocked)
        await lock.setEnabled(false)
        XCTAssertTrue(lock.isEnabled)
        verify = true
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)

        let enabled = AppAccessLock(defaults: defaults)
        XCTAssertTrue(enabled.isLocked)
        XCTAssertTrue(enabled.coversContent(phase: .active))
        XCTAssertTrue(enabled.coversContent(phase: .inactive))
        enabled.enteredBackground()
        XCTAssertTrue(enabled.isLocked)
        XCTAssertNotNil(Bundle.main.infoDictionary?["NSFaceIDUsageDescription"])
    }
}
