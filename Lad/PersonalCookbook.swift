import Foundation

struct PersonalKitchen: Codable, Equatable, Identifiable {
    var id = "personal-kitchen-" + UUID().uuidString
    var name = ""
}

struct PersonalDish: Codable, Equatable, Identifiable {
    var id = "personal-dish-" + UUID().uuidString
    var kitchenID = PersonalCookbook.ungroupedID
    var name = ""
    var minutes = 20
    var servings = 2
    var mealKinds = [0, 1, 2]
    var ingredients: [Ingredient] = []
    var steps: [String] = []
    var archived = false
    /// Fixed-portion dish (e.g. a saved shake): chosen grams/ml stay fixed
    /// regardless of weight, goal, `automaticPortions`, or family plate scaling.
    var fixedPortion: Bool? = nil
    /// Excluded from automatic menu generation, budget replanning, vitamin
    /// suggestions, and monthly auto-projection; only appears where explicitly chosen.
    var manualOnly: Bool? = nil
    var imageName: String? = nil
    var templateID: String? = nil
    var packID: String? = nil
    /// Explicit measured final output volume/mass (optional, never inferred as g + ml).
    var outputVolumeMl: Double? = nil
    var outputWeightGrams: Double? = nil
    /// Where the dish came from when it was saved from a connected recipe feed.
    var source: RecipeSource? = nil

    var isFixedPortion: Bool { fixedPortion == true }
    var isManualOnly: Bool { manualOnly == true }
    var usesLabelProducts: Bool { ingredients.contains { $0.productRef != nil } }

    var recipe: Recipe {
        resolvedRecipe(products: LabelProductCatalog.index())
    }

    func resolvedRecipe(products: [String: LabelProduct]) -> Recipe {
        if usesLabelProducts || isFixedPortion {
            let resolved = LabelCompositionResolver.evaluate(ingredients: ingredients,
                                                             baseServings: Double(servings),
                                                             products: products)
            let proteinInt = resolved.nutrientsPerServing["protein"].map { Int($0.amount.rounded()) }
            let cuisineLabel = packID == LabelProductCatalog.herbalifePackID ? "Готовые смеси и коктейли" : "Своё блюдо"
            var result = Recipe(id: id, title: name, caption: "", image: imageName ?? "", cuisine: cuisineLabel,
                                minutes: minutes, kcal: resolved.roundedKcalPerServing, protein: proteinInt,
                                allergens: resolved.allergens, ingredients: ingredients, steps: steps,
                                allergensVerified: resolved.allergensVerified, mealKinds: mealKinds)
            result.baseServings = Double(servings)
            result.exactKcal = resolved.exactKcalPerServing
            result.energyIncomplete = resolved.energyIncomplete
            result.kcalEstimated = resolved.usesApproximateReference
            result.nutrients = resolved.nutrientsPerServing
            result.nutrientCompleteness = Dictionary(uniqueKeysWithValues: NutrientEstimator.calculationOrder.map {
                ($0, !resolved.incompleteNutrientKeys.contains($0))
            })
            result.isFixedPortion = isFixedPortion
            result.isManualOnly = isManualOnly
            result.liquidMillilitresPerServing = resolved.liquidMillilitresPerServing
            result.liquidIncomplete = resolved.liquidIncomplete
            result.componentSnapshots = resolved.componentSnapshots
            result.provenanceLabel = resolved.provenanceSummary
            result.outputVolumeMl = outputVolumeMl
            result.outputWeightGrams = outputWeightGrams
            result.source = source
            result.energyEstimate = EnergyEstimate(knownBatchKcal: Int((resolved.knownKcalPerServing * Double(servings)).rounded()),
                                                   unresolvedNames: resolved.unresolvedIngredientNames,
                                                   usesEstimatedMeasures: resolved.usesApproximateReference,
                                                   aiEstimatedNames: [])
            return result
        }
        let energy = EnergyEstimator.evaluate(ingredients.map(IngredientMeasures.normalized))
        let perServing = energy.unresolvedNames.isEmpty && !ingredients.isEmpty
            ? Int((Double(energy.knownBatchKcal) / Double(servings)).rounded()) : nil
        var result = Recipe(id: id, title: name, caption: "", image: imageName ?? "", cuisine: "Своё блюдо",
                            minutes: minutes, kcal: perServing, protein: nil, allergens: [],
                            ingredients: ingredients, steps: steps, mealKinds: mealKinds)
        result.baseServings = Double(servings)
        result.energyEstimate = energy
        result.kcalEstimated = perServing != nil
        result.nutrients = NutrientEstimator.estimate(result)
        result.isFixedPortion = isFixedPortion
        result.isManualOnly = isManualOnly
        result.source = source
        return result
    }

    var isValid: Bool {
        !name.isEmpty && (1...120).contains(name.count) && (1...100).contains(servings) &&
            (0...1_440).contains(minutes) && !mealKinds.isEmpty &&
            mealKinds.allSatisfy { (0...2).contains($0) } && !ingredients.isEmpty &&
            ingredients.allSatisfy {
                !$0.name.isEmpty && !$0.unit.isEmpty &&
                    ($0.amount.map { $0.isFinite && $0 > 0 && $0 <= 1_000_000 } ?? true)
            } && !steps.isEmpty && steps.allSatisfy { !$0.isEmpty }
    }

    static func ingredient(named typedName: String, amount: Double?, unit: String) -> Ingredient {
        let name = typedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = ProductNames.normalized(name)
        let matches = IngredientCatalog.all.filter { profile in
            L10n.supportedLanguages.contains { language in
                ProductNames.normalized(L10n.translated(profile.name, in: language)) == key
            }
        }
        let profile = matches.count == 1 ? matches.first : nil
        return Ingredient(name: profile?.name ?? name, amount: amount, unit: unit, category: profile?.category ?? "Другое")
    }
}

struct PersonalCookbook: Codable, Equatable {
    static let ungroupedID = "personal-kitchen-ungrouped"
    var kitchens: [PersonalKitchen] = []
    var dishes: [PersonalDish] = []

    var visibleDishes: [PersonalDish] { dishes.filter { !$0.archived } }
    var groups: [PersonalKitchen] {
        [PersonalKitchen(id: Self.ungroupedID, name: L10n.text("Мои блюда"))] + kitchens
    }

    var courses: [LadCourse] {
        groups.compactMap { kitchen in
            // Manual-only personal dishes (e.g. saved shakes) are never pushed
            // into automatic course selection pools.
            let ids = visibleDishes.filter { $0.kitchenID == kitchen.id && !$0.isManualOnly }.map(\.id)
            guard !ids.isEmpty else { return nil }
            return LadCourse(id: kitchen.id, titleRu: kitchen.name, titleEn: kitchen.name, summaryRu: "", summaryEn: "",
                             category: "personal", access: "free", status: "published", recipeIDs: ids,
                             days: nil, suggestedPairs: nil)
        }
    }
}
