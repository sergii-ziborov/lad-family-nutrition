import XCTest
@testable import Lad

final class LabelMixesTests: XCTestCase {

    // MARK: - Section 9.2 Deterministic Arithmetic Fixture
    private func makeFixtureCatalog() -> (powder: LabelProduct, milk: LabelProduct, map: [String: LabelProduct]) {
        let powder = LabelProduct(
            id: "test.f1.vanilla.v1",
            packID: LabelProductCatalog.herbalifePackID,
            brand: "Herbalife",
            line: "Formula 1",
            packageTitle: "Formula 1 Vanilla Fixture",
            flavorTitle: .uniform("Vanilla"),
            marketCode: "GB",
            sku: "9901",
            labelRevision: "fixture-1",
            role: "powder",
            nutritionBasis: .asSold,
            basisQuantity: 100,
            basisUnit: "г",
            kcalPerBasis: 400,
            nutrientsPerBasis: [
                "protein": LabelNutrientRecord(amount: 35, unit: "г"),
                "fat": LabelNutrientRecord(amount: 9, unit: "г"),
                "carbohydrate": LabelNutrientRecord(amount: 36, unit: "г"),
                "fiber": LabelNutrientRecord(amount: 15, unit: "г"),
                "calcium": LabelNutrientRecord(amount: 400, unit: "мг")
            ],
            packageQuantity: 550,
            packageUnit: "г",
            servingQuantity: 26,
            servingUnit: "г",
            allergens: ["Соя"],
            allergenStatus: .declared,
            source: LabelProductSource(publisher: "Fixture", url: nil, checkedDate: "2026-12-17")
        )
        let milk = LabelProduct(
            id: "test.milk.semi.v1",
            packID: LabelProductCatalog.referenceLiquidsPackID,
            brand: "Reference",
            line: "Milk 1.5%",
            packageTitle: "Semi-skimmed Milk 1.5%",
            flavorTitle: .uniform("Молоко 1,5%"),
            marketCode: "GLOBAL",
            labelRevision: "fixture-1",
            role: "liquid",
            nutritionBasis: .asSold,
            basisQuantity: 100,
            basisUnit: "мл",
            kcalPerBasis: 50,
            nutrientsPerBasis: [
                "protein": LabelNutrientRecord(amount: 3.52, unit: "г"),
                "fat": LabelNutrientRecord(amount: 1.5, unit: "г"),
                "carbohydrate": LabelNutrientRecord(amount: 4.8, unit: "г"),
                "fiber": LabelNutrientRecord(amount: 0, unit: "г"),
                "calcium": LabelNutrientRecord(amount: 120, unit: "мг"),
                "vitamin_c": LabelNutrientRecord(amount: 1.0, unit: "мг")
            ],
            packageQuantity: 1000,
            packageUnit: "мл",
            servingQuantity: 250,
            servingUnit: "мл",
            allergens: ["Молоко"],
            allergenStatus: .declared,
            category: "Молочные продукты",
            source: LabelProductSource(publisher: "Fixture", url: nil, checkedDate: "2026-12-17")
        )
        return (powder, milk, [powder.id: powder, milk.id: milk])
    }

    private func makeFixtureShake(powder: LabelProduct, milk: LabelProduct, id: String = "personal-dish-fixture-shake") -> PersonalDish {
        PersonalDish(
            id: id,
            kitchenID: PersonalCookbook.ungroupedID,
            name: "My Morning Shake",
            minutes: 3,
            servings: 1,
            mealKinds: [0],
            ingredients: [
                Ingredient(name: powder.packageTitle, amount: 26, unit: "г", category: powder.category,
                           productRef: powder.id, productRevision: powder.labelRevision),
                Ingredient(name: milk.packageTitle, amount: 250, unit: "мл", category: milk.category,
                           productRef: milk.id, productRevision: milk.labelRevision)
            ],
            steps: ["Blend powder and milk."],
            fixedPortion: true,
            manualOnly: true,
            imageName: "Shake-banana-milk",
            templateID: "f1-milk",
            packID: LabelProductCatalog.herbalifePackID
        )
    }

    // MARK: - Bundled Label Catalog Validation (IL + GB + US + Reference Liquids)
    func testBundledLabelProductsCatalogIntegrity() throws {
        let products = LabelProductCatalog.bundled
        XCTAssertEqual(products.count, 22, "15 Herbalife SKUs (IL/GB/US) + 7 reference liquids")
        XCTAssertTrue(products.allSatisfy(\.isValid))
        let byID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })

        // Verify IL vs GB differences (real official labels!)
        let ilBanana = try XCTUnwrap(byID["herbalife.f1.banana-cream.il.v1"])
        let gbBanana = try XCTUnwrap(byID["herbalife.f1.banana-cream.gb.v1"])
        XCTAssertEqual(ilBanana.kcalPerBasis, 361)
        XCTAssertEqual(gbBanana.kcalPerBasis, 398)
        XCTAssertNotEqual(ilBanana.productKey, gbBanana.productKey)

        // IL Smooth Chocolate declares gluten; GB Smooth Chocolate is gluten-free
        let ilChoc = try XCTUnwrap(byID["herbalife.f1.smooth-chocolate.il.v1"])
        let gbChoc = try XCTUnwrap(byID["herbalife.f1.smooth-chocolate.gb.v1"])
        XCTAssertTrue(ilChoc.allergens.contains("Злаки с глютеном"))
        XCTAssertFalse(gbChoc.allergens.contains("Злаки с глютеном"))

        // Every UK Formula 1 label prints soy and gluten-free oat fibre in bold as allergens.
        let ukFormula1 = products.filter { $0.marketCode == "GB" && $0.line == "Formula 1" }
        XCTAssertEqual(Set(ukFormula1.compactMap(\.sku)), ["4462", "4463", "4465", "4466", "4467", "4468", "4470", "4471"])
        for product in ukFormula1 {
            XCTAssertEqual(product.allergens, ["Соя", "Овёс"], product.id)
            XCTAssertEqual(product.kcalPerBasis, 398, product.id)
            XCTAssertTrue(product.source.link?.absoluteString.contains("pl-\(product.sku ?? "?")-gb.pdf") == true, product.id)
        }

        // US Formula 1 & PDM exact dry basis servings & zero vs nil fiber
        let usVanilla = try XCTUnwrap(byID["herbalife.f1.french-vanilla.us.v1"])
        let usChoc = try XCTUnwrap(byID["herbalife.f1.dutch-chocolate.us.v1"])
        let usPDM = try XCTUnwrap(byID["herbalife.pdm.vanilla.us.v1"])
        XCTAssertEqual(usVanilla.basisQuantity, 25)
        XCTAssertEqual(usChoc.basisQuantity, 26)
        XCTAssertEqual(usPDM.basisQuantity, 28)
        XCTAssertEqual(usPDM.nutrientsPerBasis["fiber"]?.amount, 0)
        XCTAssertNil(usPDM.nutrientsPerBasis["choline"], "Missing micronutrient must stay nil, not 0")

        // IL PDM misses Vit A/K/Iron/Potassium -> nil
        let ilPDM = try XCTUnwrap(byID["herbalife.pdm.vanilla.il.v1"])
        XCTAssertNil(ilPDM.nutrientsPerBasis["vitamin_a"])
        XCTAssertNil(ilPDM.nutrientsPerBasis["iron"])
        XCTAssertTrue(ilPDM.allergens.contains("Молоко"))
        XCTAssertTrue(ilPDM.allergens.contains("Соя"))
    }

    // MARK: - Ready combinations, weekly breakfasts and serving price
    func testShakeIdeasResolveInEveryMarket() throws {
        let products = LabelProductCatalog.index()
        XCTAssertEqual(Set(ShakeIdea.all.map(\.id)).count, ShakeIdea.all.count)
        for market in LabelProduct.supportedMarkets {
            let powders = products.values.filter { $0.marketCode == market && $0.role == "powder" && $0.line == "Formula 1" }.sorted { $0.id < $1.id }
            for idea in ShakeIdea.all {
                let powder = try XCTUnwrap(idea.powder(from: powders), "\(market) \(idea.id)")
                let liquidID = idea.liquidID ?? ShakeTemplate.defaultLiquidID(for: idea.template, marketCode: market)
                let liquid = try XCTUnwrap(products[liquidID], "\(market) \(idea.id)")
                let ingredients = [
                    Ingredient(name: powder.packageTitle, amount: powder.servingQuantity, unit: "г", category: powder.category, productRef: powder.id),
                    Ingredient(name: liquid.packageTitle, amount: 250, unit: "мл", category: liquid.category, productRef: liquid.id)
                ] + idea.addIns.map { PersonalDish.ingredient(named: $0.name, amount: $0.grams, unit: "г") }
                let result = LabelCompositionResolver.evaluate(ingredients: ingredients, baseServings: 1, products: products)
                XCTAssertNotNil(result.exactKcalPerServing, "\(market) \(idea.id): \(result.unresolvedIngredientNames)")
            }
        }
        XCTAssertTrue(ShakeIdea.ordered(newYearFirst: true).prefix(2).allSatisfy(\.isNewYear))
        XCTAssertEqual(ShakeIdea.ordered(newYearFirst: false), ShakeIdea.all)
    }

    func testBreakfastRotationAlternatesShakes() {
        XCTAssertEqual(BreakfastRotation.fill(openDays: [4, 1, 2], recipeIDs: ["a", "b"]), [1: "a", 2: "b", 4: "a"])
        XCTAssertTrue(BreakfastRotation.fill(openDays: [1], recipeIDs: []).isEmpty)
    }

    @MainActor
    func testBreakfastWeekGivesOnePersonDifferentShakesPerDay() throws {
        let store = LadStore()
        var state = DemoState.initial()
        let anna = FamilyMember(id: "anna", name: "Анна", goal: "Баланс", portion: 1, allergies: [], ageYears: 34)
        let igor = FamilyMember(id: "igor", name: "Игорь", goal: "Баланс", portion: 1, allergies: [], ageYears: 38)
        state.members = [anna, igor]
        state.selectedMemberID = anna.id
        for index in state.slots.indices { state.slots[index].memberIDs = [anna.id, igor.id] }
        let (powder, milk, _) = makeFixtureCatalog()
        state.labelProducts = [powder, milk]
        let first = makeFixtureShake(powder: powder, milk: milk, id: "personal-dish-one")
        let second = makeFixtureShake(powder: powder, milk: milk, id: "personal-dish-two")
        state.personalCookbook = PersonalCookbook(kitchens: [], dishes: [first, second])
        store.state = state
        store.refreshClock(Calendar.current.date(byAdding: .hour, value: 7, to: store.state.startDate)!)
        let dinners = store.state.slots.filter { $0.kind != 0 }.map(\.allRecipeIDs)
        let choices = BreakfastRotation.fill(openDays: [1, 2, 3], recipeIDs: [first.id, second.id]).compactMapValues { store.recipesByID[$0] }

        let preview = store.makeBreakfastWeekPreview(recipesByDay: choices, memberID: anna.id)
        XCTAssertEqual(preview.changes.count, 3)
        store.applyReplan(preview)
        for (day, id) in [(1, first.id), (2, second.id), (3, first.id)] {
            XCTAssertEqual(store.recipes(store.slot(day, 0), for: anna.id).map(\.id), [id], "day \(day)")
            XCTAssertFalse(store.recipes(store.slot(day, 0), for: igor.id).contains { $0.id == id }, "day \(day)")
        }
        XCTAssertEqual(store.state.slots.filter { $0.kind != 0 }.map(\.allRecipeIDs), dinners)
        XCTAssertTrue(store.makeBreakfastWeekPreview(recipesByDay: choices, memberID: anna.id).changes.isEmpty, "Applying twice changes nothing")
    }

    func testServingPriceUsesFamilyMilkAndIgnoresTapWater() throws {
        let products = LabelProductCatalog.index()
        let powder = try XCTUnwrap(products["herbalife.f1.vanilla-cream.gb.v1"])
        let canister = IngredientPrice(productName: "F1", packagePrice: 55, packageQuantity: 550, packageUnit: "г", currency: "GBP", productRef: powder.id)
        let milk = IngredientPrice(productName: "Молоко", packagePrice: 2, packageQuantity: 1000, packageUnit: "мл", currency: "GBP")
        XCTAssertEqual(try XCTUnwrap(powder.pricePerServing(canister)), 2.6, accuracy: 0.0001)
        func cost(_ liquid: String) -> RecipeCost {
            let dish = PersonalDish(name: "Shake", servings: 1, ingredients: [
                Ingredient(name: "F1", amount: 26, unit: "г", category: "", productRef: powder.id),
                Ingredient(name: "Liquid", amount: 250, unit: "мл", category: "", productRef: liquid)
            ], steps: ["Shake."], fixedPortion: true)
            return FoodCost.recipe(dish.resolvedRecipe(products: products), prices: [canister, milk])
        }
        let withMilk = cost("ref.milk.semi-skimmed-1-5.v1")
        XCTAssertEqual(try XCTUnwrap(withMilk.totals["GBP"]), 3.1, accuracy: 0.0001)
        XCTAssertTrue(withMilk.missingNames.isEmpty)
        XCTAssertEqual(try XCTUnwrap(cost(LabelProductCatalog.drinkingWaterID).totals["GBP"]), 2.6, accuracy: 0.0001)
        XCTAssertTrue(cost(LabelProductCatalog.drinkingWaterID).missingNames.isEmpty)
        XCTAssertEqual(cost("ref.plant.soy-fortified.v1").missingNames.count, 1, "A plant drink never borrows the price of milk")
    }

    // MARK: - Section 9.2 Exact Arithmetic Fixture & Invariants 1, 2, 3, 5, 6, 7, 23, 24, 29
    func testSection92ExactArithmeticAndShoppingFixture() throws {
        let (powder, milk, map) = makeFixtureCatalog()
        let dish = makeFixtureShake(powder: powder, milk: milk)
        let recipe = dish.resolvedRecipe(products: map)

        // 1. Dry + liquid single count: 26g * 400/100 = 104 kcal + 250ml * 50/100 = 125 kcal => 229 kcal
        XCTAssertEqual(try XCTUnwrap(recipe.exactKcal), 229.0, accuracy: 0.0001)
        XCTAssertEqual(recipe.kcal, 229)
        // Protein: 26 * 35/100 = 9.1 + 250 * 3.52/100 = 8.8 => 17.9 g
        XCTAssertEqual(try XCTUnwrap(recipe.nutrients["protein"]).amount, 17.9, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(recipe.nutrients["protein"]).coverage, 1.0, accuracy: 0.0001)

        // 5. Partial micronutrient: vitamin_c is in milk (2.5 mg) but nil in powder -> coverage strictly < 0.75
        let vitC = try XCTUnwrap(recipe.nutrients["vitamin_c"])
        XCTAssertEqual(vitC.amount, 2.5, accuracy: 0.0001)
        XCTAssertLessThan(vitC.coverage, 0.75)
        XCTAssertEqual(recipe.nutrientCompleteness["vitamin_c"], false)

        // 6. Confirmed zero vs nil: fiber is 0 in milk and 15 in powder -> complete (coverage 1.0);
        // vitamin_k is absent in both -> nil (not 0!)
        XCTAssertEqual(try XCTUnwrap(recipe.nutrients["fiber"]).amount, 3.9, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(recipe.nutrients["fiber"]).coverage, 1.0, accuracy: 0.0001)
        XCTAssertNil(recipe.nutrients["vitamin_k"])

        // 7. Strict g/ml separation & never inferring 26g + 250ml = 276ml
        XCTAssertEqual(recipe.liquidMillilitresPerServing, 250.0)
        XCTAssertNil(powder.quantityInBasisUnit(amount: 26, unit: "мл"))
        XCTAssertEqual(powder.quantityInBasisUnit(amount: 1, unit: "мерка"), 26.0)
        let eval = LabelCompositionResolver.evaluate(ingredients: dish.ingredients, baseServings: 1, products: map)
        XCTAssertNil(eval.kcalPer100MlPrepared(outputVolumeMl: nil))
        XCTAssertEqual(try XCTUnwrap(eval.kcalPer100MlPrepared(outputVolumeMl: 310)), 229.0 * 100 / 310.0, accuracy: 0.0001)

        // 2. asPrepared rejected as editable dry ingredient
        var preparedCard = powder
        preparedCard.id = "test.f1.prepared.v1"
        preparedCard.nutritionBasis = .asPrepared
        XCTAssertFalse(preparedCard.isUsableAsEditableIngredient)
        let doubleCountAttempt = LabelCompositionResolver.evaluate(
            ingredients: [
                Ingredient(name: preparedCard.packageTitle, amount: 26, unit: "г", category: "Коктейли и смеси", productRef: preparedCard.id),
                Ingredient(name: milk.packageTitle, amount: 250, unit: "мл", category: "Молочные продукты", productRef: milk.id)
            ],
            baseServings: 1,
            products: [preparedCard.id: preparedCard, milk.id: milk]
        )
        XCTAssertEqual(doubleCountAttempt.rejectedPreparedProductIDs, [preparedCard.id])
        XCTAssertNil(doubleCountAttempt.exactKcalPerServing)

        // 3. Changing milk from 250 ml to 300 ml changes only milk contribution (+25 kcal -> 254 kcal)
        var moreMilkDish = dish
        moreMilkDish.ingredients[1].amount = 300
        let moreMilkRecipe = moreMilkDish.resolvedRecipe(products: map)
        XCTAssertEqual(try XCTUnwrap(moreMilkRecipe.exactKcal), 254.0, accuracy: 0.0001)

        // Drank 0.75 serving -> 171.75 kcal and 13.425 g protein (exact fractional math through diary, report, CSV!)
        let food75 = DiaryFood(recipe: recipe, servings: 0.75)
        XCTAssertEqual(try XCTUnwrap(food75.kcal), 171.75, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(food75.nutrients["protein"]).amount, 13.425, accuracy: 0.0001)
        XCTAssertEqual(food75.liquidMillilitresPerServing, 250.0)
        let entry75 = DiaryEntry(memberID: "anna", memberName: "Анна", eatenAt: .now, mealKind: 0, foods: [food75])
        let detailedVitC = DiaryCore.detailedTotal([entry75], key: "vitamin_c")
        XCTAssertEqual(detailedVitC.partial, 1)
        let csv = DiaryCore.csv([entry75])
        XCTAssertTrue(csv.contains("171.75"))
        XCTAssertTrue(csv.contains("187.5")) // liquid_ml = 250 * 0.75
        XCTAssertTrue(csv.contains("\"partial\""))

        // Water balance counts liquid ONCE after fact confirmation (187.5 ml -> 188 ml)
        let waterFromDrinks = WaterBalance.fromDrinks([entry75], on: entry75.eatenAt, memberID: "anna")
        XCTAssertEqual(waterFromDrinks, 188)

        // Shopping & Cost fixture (5 planned servings; pantry 100g powder & 500ml milk)
        // Required: 130g powder, 1250ml milk -> Deficit: 30g powder, 750ml milk
        let pantry = [
            PantryItem(name: powder.packageTitle, quantity: 100, unit: "г", category: powder.category, productRef: powder.id),
            PantryItem(name: milk.packageTitle, quantity: 500, unit: "мл", category: milk.category, productRef: milk.id)
        ]
        let needs = PlanningCore.shoppingNeeds(recipe: recipe, servings: 5, pantry: pantry, now: .now)
        let powderNeed = try XCTUnwrap(needs.first { $0.productRef == powder.id })
        let milkNeed = try XCTUnwrap(needs.first { $0.productRef == milk.id })
        XCTAssertEqual(powderNeed.missing, 30, accuracy: 0.001)
        XCTAssertEqual(milkNeed.missing, 750, accuracy: 0.001)

        // Prices: 550g powder = 55 EUR (0.10/g -> 30g = 3.0 EUR, 1 pack = 55 EUR);
        // 1000ml milk = 10 EUR (750ml = 7.5 EUR, 1 pack = 10 EUR) => Proportional = 10.5 EUR, Whole-pack = 65 EUR!
        let prices = [
            IngredientPrice(productName: powder.packageTitle, packagePrice: 55, packageQuantity: 550, packageUnit: "г", currency: "EUR", productRef: powder.id),
            IngredientPrice(productName: milk.packageTitle, packagePrice: 10, packageQuantity: 1000, packageUnit: "мл", currency: "EUR", productRef: milk.id)
        ]
        let estimate = ShoppingEstimate(needs: needs, prices: prices)
        XCTAssertEqual(try XCTUnwrap(estimate.totals["EUR"]), 10.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(estimate.wholePackTotals["EUR"]), 65.0, accuracy: 0.001)
        XCTAssertEqual(estimate.itemCosts[powderNeed.id]?.wholePacksNeeded, 1)
        XCTAssertEqual(try XCTUnwrap(estimate.itemCosts[powderNeed.id]?.wholePacksCost), 55.0, accuracy: 0.001)
    }

    // MARK: - Invariants 4, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 26, 27, 28
    @MainActor
    func testMixedBreakfastIsolationRepeatPantryAndLifecycleInvariants() throws {
        let store = LadStore()
        var state = DemoState.initial()
        let anna = FamilyMember(id: "anna", name: "Анна", goal: "Снижение", portion: 1.0, allergies: [], ageYears: 34, heightCm: 166, weightKg: 64, automaticPortions: true, energySex: .female, energyActivity: .lowActive)
        let igor = FamilyMember(id: "igor", name: "Игорь", goal: "Поддержание", portion: 1.25, allergies: ["Соя"], ageYears: 38)
        let mila = FamilyMember(id: "mila", name: "Мила", goal: "Без цели по весу", portion: 0.65, allergies: [], ageYears: 6)
        state.members = [anna, igor, mila]
        state.selectedMemberID = anna.id
        for idx in state.slots.indices { state.slots[idx].memberIDs = [anna.id, igor.id, mila.id] }

        let (powder, milk, _) = makeFixtureCatalog()
        state.labelProducts = [powder, milk]
        let shakeDish = makeFixtureShake(powder: powder, milk: milk)
        state.personalCookbook = PersonalCookbook(kitchens: [], dishes: [shakeDish])
        state.pantryItems = [
            PantryItem(name: powder.packageTitle, quantity: 550, unit: "г", category: powder.category, productRef: powder.id),
            PantryItem(name: milk.packageTitle, quantity: 1000, unit: "мл", category: milk.category, productRef: milk.id)
        ]
        store.state = state

        let shakeRecipe = try XCTUnwrap(store.recipesByID[shakeDish.id])
        XCTAssertTrue(shakeRecipe.isFixedPortion)
        XCTAssertTrue(shakeRecipe.isManualOnly)

        // Invariant 10: Fixed portion ignores profile weight, goal, automaticPortions
        let day0Breakfast = store.slot(0, 0)
        XCTAssertEqual(store.portion(for: anna, recipe: shakeRecipe, slot: day0Breakfast), 1.0, accuracy: 0.0001)
        var heavierAnna = anna
        heavierAnna.weightKg = 92
        heavierAnna.goal = "Набор"
        XCTAssertEqual(store.portion(for: heavierAnna, recipe: shakeRecipe, slot: day0Breakfast), 1.0, accuracy: 0.0001)

        // Invariant 26: Manual-only shake is excluded from personal cookbook auto courses & automatic proposals
        XCTAssertTrue(store.personalCookbook.courses.isEmpty)
        store.proposeNotToday(store.slot(0, 2))
        XCTAssertFalse(store.replanPreview?.changes.contains(where: { $0.nextID == shakeRecipe.id }) ?? false)
        store.replanPreview = nil

        // Invariant 12 & 13: Repeat creates plan only (zero diary, zero pantry change) and is idempotent
        let originalDay0Main = store.slot(0, 0).recipeID
        let originalDay0Dinner = store.slot(0, 2)
        let preview = store.makeRepeatBreakfastPreview(recipe: shakeRecipe, memberID: anna.id, days: [0, 1, 2], servings: 1.0, replaceMemberExisting: true)
        XCTAssertEqual(preview.changes.count, 3)
        store.applyReplan(preview)

        // Diary and pantry untouched after repeat!
        XCTAssertTrue(store.diary.isEmpty)
        XCTAssertEqual(store.pantry.first { $0.productRef == powder.id }?.quantity, 550)

        // Idempotent second repeat -> 0 changes
        let secondPreview = store.makeRepeatBreakfastPreview(recipe: shakeRecipe, memberID: anna.id, days: [0, 1, 2], servings: 1.0, replaceMemberExisting: true)
        XCTAssertTrue(secondPreview.changes.isEmpty)

        // Invariant 8 & 9: Mixed breakfast isolation!
        // Anna gets ONLY the shake; Igor & Mila still get the family breakfast; dinner untouched!
        let mixedSlot = store.slot(0, 0)
        XCTAssertEqual(mixedSlot.recipeID, originalDay0Main)
        XCTAssertEqual(store.recipes(mixedSlot, for: anna.id).map(\.id), [shakeRecipe.id])
        XCTAssertEqual(store.recipes(mixedSlot, for: igor.id).map(\.id), [originalDay0Main])
        XCTAssertEqual(store.recipes(mixedSlot, for: mila.id).map(\.id), [originalDay0Main])
        XCTAssertEqual(store.slot(0, 2).recipeID, originalDay0Dinner.recipeID)
        XCTAssertEqual(store.slot(0, 2).memberIDs, originalDay0Dinner.memberIDs)
        XCTAssertEqual(store.slot(0, 2).extraRecipeIDs, originalDay0Dinner.extraRecipeIDs)
        XCTAssertEqual(store.slot(0, 2).dishAssignments, originalDay0Dinner.dishAssignments)

        // Igor is allergic to Soy (in Anna's shake), yet slot incompatibility must be NIL because Igor does NOT eat the shake!
        XCTAssertNil(store.incompatibility(mixedSlot), "Igor's soy allergy must NOT flag Anna's personal shake")

        // Diary draft for Anna contains ONLY her shake; diary draft for Igor contains ONLY the family dish!
        let annaDraft = store.diaryDraft(for: mixedSlot, member: anna)
        let igorDraft = store.diaryDraft(for: mixedSlot, member: igor)
        XCTAssertEqual(annaDraft.foods.map(\.recipeID), [shakeRecipe.id])
        XCTAssertEqual(igorDraft.foods.map(\.recipeID), [originalDay0Main])

        // Invariant 15: Eaten slot is protected from subsequent repeat changes
        XCTAssertTrue(store.saveDiaryEntry(annaDraft))
        XCTAssertTrue(store.hasEaten(mixedSlot, member: anna))
        let previewAfterEaten = store.makeRepeatBreakfastPreview(recipe: shakeRecipe, memberID: anna.id, days: [0], servings: 2.0, replaceMemberExisting: true)
        XCTAssertTrue(previewAfterEaten.changes.isEmpty)

        // Invariant 16, 17, 18, 19: Cook 1 serving (deducts 26g powder & 250ml milk ONCE -> 524g & 750ml), drink 0.75 -> 0.25 leftover
        let batch = PreparedDish(food: DiaryFood(recipe: shakeRecipe, servings: 1), totalServings: 1.0,
                                 preparedAt: store.now, useBy: store.now.addingTimeInterval(86400))
        let report = store.savePreparedDishWithReport(batch, cookedRecipe: shakeRecipe, consumePantry: true)
        XCTAssertTrue(report.consumed)
        XCTAssertTrue(report.shortIngredients.isEmpty)
        XCTAssertEqual(store.pantry.first { $0.productRef == powder.id }?.quantity, 524)
        XCTAssertEqual(store.pantry.first { $0.productRef == milk.id }?.quantity, 750)

        var drunk75 = batch.food
        drunk75.id = UUID().uuidString
        drunk75.servings = 0.75
        drunk75.preparedDishID = batch.id
        XCTAssertTrue(store.saveDiaryEntry(DiaryEntry(memberID: anna.id, memberName: anna.name, eatenAt: store.now, mealKind: 3, foods: [drunk75])))
        XCTAssertEqual(batch.remaining(in: store.diary), 0.25, accuracy: 0.0001)
        // Re-saving same batch does NOT deduct pantry a second time
        let secondReport = store.savePreparedDishWithReport(batch, cookedRecipe: shakeRecipe, consumePantry: true)
        XCTAssertFalse(secondReport.consumed)
        XCTAssertEqual(store.pantry.first { $0.productRef == powder.id }?.quantity, 524)

        // Invariant 19: Insufficient stock never goes negative & reports shortage
        var tinyPantryState = store.state
        if let idx = tinyPantryState.pantryItems?.firstIndex(where: { $0.productRef == powder.id }) {
            tinyPantryState.pantryItems?[idx].quantity = 10
        }
        store.state = tinyPantryState
        let batchShort = PreparedDish(food: DiaryFood(recipe: shakeRecipe, servings: 1), totalServings: 1.0,
                                      preparedAt: store.now, useBy: store.now.addingTimeInterval(86400))
        let shortReport = store.savePreparedDishWithReport(batchShort, cookedRecipe: shakeRecipe, consumePantry: true)
        XCTAssertEqual(store.pantry.first { $0.productRef == powder.id }?.quantity, 0)
        XCTAssertFalse(shortReport.shortIngredients.isEmpty)

        // Invariant 28: Manual shake survives deselecting all ordinary courses!
        store.deselectAllCourses()
        XCTAssertFalse(store.hasSelectedCourses)
        XCTAssertTrue(store.hasVisibleMenu)
        XCTAssertEqual(store.recipes(store.slot(1, 0), for: anna.id).map(\.id), [shakeRecipe.id])
        // Undoing replan works cleanly when applied
        let undoPreview = store.makeRepeatBreakfastPreview(recipe: shakeRecipe, memberID: anna.id, days: [3], servings: 1.0, replaceMemberExisting: true)
        store.applyReplan(undoPreview)
        XCTAssertEqual(store.recipes(store.slot(3, 0), for: anna.id).map(\.id), [shakeRecipe.id])
        XCTAssertTrue(store.canUndoReplan)
        store.undoReplan()
        XCTAssertTrue(store.recipes(store.slot(3, 0), for: anna.id).isEmpty)
    }

    // MARK: - Invariants 4, 20, 21, 22, 25: F1+PDM+Water, Cross-Market Isolation, Language Switching, Overrides, Pack Validation
    func testCrossMarketIsolationLanguageSwitchAndAtomicPackValidation() throws {
        let products = LabelProductCatalog.index()
        let ilF1 = try XCTUnwrap(products["herbalife.f1.banana-cream.il.v1"])
        let gbF1 = try XCTUnwrap(products["herbalife.f1.banana-cream.gb.v1"])
        let ilPDM = try XCTUnwrap(products["herbalife.pdm.vanilla.il.v1"])
        let water = try XCTUnwrap(products["ref.water.drinking.v1"])

        // Invariant 4: F1 + PDM + water keeps missing micronutrients incomplete (never turns missing into 0)
        let f1PdmWater = LabelCompositionResolver.evaluate(
            ingredients: [
                Ingredient(name: ilF1.packageTitle, amount: 26, unit: "г", category: ilF1.category, productRef: ilF1.id),
                Ingredient(name: ilPDM.packageTitle, amount: 28, unit: "г", category: ilPDM.category, productRef: ilPDM.id),
                Ingredient(name: water.packageTitle, amount: 300, unit: "мл", category: water.category, productRef: water.id)
            ],
            baseServings: 1,
            products: products
        )
        let expectedKcal = 26 * 361.0 / 100.0 + 28 * 387.0 / 100.0
        XCTAssertEqual(try XCTUnwrap(f1PdmWater.exactKcalPerServing), expectedKcal, accuracy: 0.01)
        XCTAssertEqual(f1PdmWater.liquidMillilitresPerServing, 300)
        // Iron is in IL F1 but absent in IL PDM -> partial coverage < 0.75!
        XCTAssertLessThan(try XCTUnwrap(f1PdmWater.nutrientsPerServing["iron"]).coverage, 0.75)

        // Invariant 20: Different markets stay strictly separate in shopping & price matching
        let ingIL = Ingredient(name: ilF1.packageTitle, amount: 26, unit: "г", category: ilF1.category, productRef: ilF1.id)
        let ingGB = Ingredient(name: gbF1.packageTitle, amount: 26, unit: "г", category: gbF1.category, productRef: gbF1.id)
        XCTAssertNotEqual(PlanningCore.key(for: ingIL), PlanningCore.key(for: ingGB))
        let ilPrice = IngredientPrice(productName: ilF1.packageTitle, packagePrice: 215, packageQuantity: 550, packageUnit: "г", currency: "ILS", productRef: ilF1.id)
        XCTAssertNotNil(FoodCost.ingredient(ingIL, prices: [ilPrice]))
        XCTAssertNil(FoodCost.ingredient(ingGB, prices: [ilPrice]), "IL canister price must NEVER match GB canister")

        // Invariant 25: Mixed currencies never sum into one number
        let gbPrice = IngredientPrice(productName: gbF1.packageTitle, packagePrice: 45, packageQuantity: 550, packageUnit: "г", currency: "GBP", productRef: gbF1.id)
        let mixedNeeds = [
            ShoppingNeed(id: PlanningCore.key(for: ingIL), name: ingIL.name, unit: "г", category: ingIL.category, required: 26, available: 0, amountUnknown: false, aiEstimated: false, sourceSlots: ["0-0"], productRef: ilF1.id),
            ShoppingNeed(id: PlanningCore.key(for: ingGB), name: ingGB.name, unit: "г", category: gbF1.category, required: 26, available: 0, amountUnknown: false, aiEstimated: false, sourceSlots: ["0-0"], productRef: gbF1.id)
        ]
        let mixedEst = ShoppingEstimate(needs: mixedNeeds, prices: [ilPrice, gbPrice])
        XCTAssertEqual(mixedEst.totals.keys.sorted(), ["GBP", "ILS"])
        XCTAssertEqual(mixedEst.wholePackTotals["ILS"], 215)
        XCTAssertEqual(mixedEst.wholePackTotals["GBP"], 45)

        // Invariant 21: LocalizedText supports RU/EN/UK/HE without changing stable IDs
        XCTAssertEqual(ilF1.flavorTitle.localized(in: "en"), "Banana Cream")
        XCTAssertEqual(ilF1.flavorTitle.localized(in: "ru"), "Крем-банан")
        XCTAssertEqual(ilF1.flavorTitle.localized(in: "uk"), "Крем-банан")
        XCTAssertEqual(ilF1.flavorTitle.localized(in: "he"), "קרם בננה")

        // Invariant 22: Local override does not mutate bundled card & survives in index
        let revised = ilF1.makeLocalRevision(kcal: 370, nutrients: ilF1.nutrientsPerBasis, packageQuantity: 550, servingQuantity: 26, allergens: ilF1.allergens, allergenStatus: .declared)
        XCTAssertNotEqual(revised.id, ilF1.id)
        XCTAssertEqual(revised.parentProductID, ilF1.id)
        let merged = LabelProductCatalog.index(localProducts: [revised])
        XCTAssertEqual(merged[ilF1.id]?.kcalPerBasis, 361)
        XCTAssertEqual(merged[revised.id]?.kcalPerBasis, 370)

        // Atomic pack validation rejects higher schemaVersion or invalid product
        let badSchema = LabelProductPackPayload(schemaVersion: 99, minAppVersion: "1.0.7", packID: "bad", packVersion: 1, checkedDate: "2026-12-17", products: [ilF1])
        XCTAssertNil(badSchema.validated(appVersion: "1.0.7"))
        let futureApp = LabelProductPackPayload(schemaVersion: 1, minAppVersion: "9.9.9", packID: "future", packVersion: 1, checkedDate: "2026-12-17", products: [ilF1])
        XCTAssertNil(futureApp.validated(appVersion: "1.0.7"))
    }
}

extension LabelMixesTests {
    private func shakeRecipe() -> Recipe {
        let (powder, milk, products) = makeFixtureCatalog()
        return makeFixtureShake(powder: powder, milk: milk).resolvedRecipe(products: products)
    }

    func testReferenceLiquidsUseUSDAWeightPerCupAndTheRightMilk() throws {
        let catalog = LabelProductCatalog.index()
        for (id, fdc, kcal, grams) in [
            ("ref.milk.lowfat-1.v1", "170872", 42.0, 244.0),
            ("ref.milk.nonfat-0-1.v1", "171269", 34.0, 245.0),
            ("ref.milk.whole-3-25.v1", "171265", 61.0, 244.0),
            ("ref.plant.soy-fortified.v1", "175215", 33.0, 243.0)
        ] {
            let product = try XCTUnwrap(catalog[id])
            XCTAssertEqual(product.basisUnit, "мл")
            XCTAssertEqual(product.basisQuantity, 100)
            XCTAssertTrue(product.source.url?.contains(fdc) == true)
            XCTAssertEqual(try XCTUnwrap(product.kcalPerBasis), kcal * grams / 236.5882365, accuracy: 0.0001)
        }
    }

    func testPersonalBreakfastStaysSeparateWhenTheLastSharedDinerLeaves() {
        let shake = shakeRecipe()
        var slot = MealSlot(id: "breakfast", day: 0, kind: 0, recipeID: "oats", memberIDs: ["anna", "igor"])
        slot = MealSlotResolver.assignPersonalDish(shake, to: "anna", in: slot, replaceMemberExisting: true)
        slot.memberIDs.removeAll { $0 == "igor" }
        MealSlotResolver.removeMember("igor", from: &slot)
        XCTAssertEqual(slot.recipeID, Recipe.unplanned.id)
        XCTAssertEqual(MealSlotResolver.recipeIDs(for: "anna", in: slot), [shake.id])
        XCTAssertTrue(slot.sharedMealMemberIDs.isEmpty)
        let requirements = PlanRequirements(slots: [:], shoppingNeeds: [], inventoryEmpty: true, freePantry: [])
        XCTAssertEqual(MonthlyShoppingPlan(slots: [slot], requirements: requirements, forecastStart: nil).unplannedMealCount, 0)
        slot.memberIDs.append("igor")
        XCTAssertEqual(MonthlyShoppingPlan(slots: [slot], requirements: requirements, forecastStart: nil).unplannedMealCount, 1)
        slot.replaceSharedMeal(with: "eggs")
        XCTAssertEqual(MealSlotResolver.recipeIDs(for: "anna", in: slot), [shake.id])
        XCTAssertEqual(MealSlotResolver.recipeIDs(for: "igor", in: slot), ["eggs"])
    }

    func testBudgetProposalUsesSameParticipantsAsAppliedMeal() {
        let shake = shakeRecipe()
        let breakfast = MealSlot(id: "breakfast", day: 0, kind: 0, recipeID: "oats", memberIDs: ["anna", "igor"])
        let slot = MealSlotResolver.assignPersonalDish(shake, to: "anna", servings: 0.75, in: breakfast, replaceMemberExisting: true)
        let cheaper = ShoppingBudgetPlanner.cheaperSlots([slot], options: [slot.id: ["eggs"]], target: 0) { slots in
            let current = slots[0]
            XCTAssertEqual(MealSlotResolver.recipeIDs(for: "anna", in: current), [shake.id])
            XCTAssertEqual(MealSlotResolver.participantIDs(for: current.recipeID, in: current), ["igor"])
            let need = ShoppingNeed(id: "milk", name: "Milk", unit: "мл", category: "Dairy",
                                    required: current.recipeID == "oats" ? 500 : 200, available: 0,
                                    amountUnknown: false, aiEstimated: false, sourceSlots: [current.id])
            let price = IngredientPrice(productName: "Milk", packagePrice: 5, packageQuantity: 1000,
                                        packageUnit: "мл", currency: "EUR")
            return ShoppingBudgetProjection(budget: ShoppingBudget(currency: "EUR"), expenses: [],
                                            unpaidReceipts: 0, needs: [need], prices: [price], manualCount: 0)
        }
        XCTAssertEqual(cheaper.first?.recipeID, "eggs")
        XCTAssertNil(cheaper.first?.dishAssignments?["oats"])
        XCTAssertEqual(cheaper.first?.dishAssignments?[shake.id]?.fixedServingsByMember?["anna"], 0.75)
    }
}
