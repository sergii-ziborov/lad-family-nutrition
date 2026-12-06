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

    var recipe: Recipe {
        let energy = EnergyEstimator.evaluate(ingredients.map(IngredientMeasures.normalized))
        let perServing = energy.unresolvedNames.isEmpty && !ingredients.isEmpty
            ? Int((Double(energy.knownBatchKcal) / Double(servings)).rounded()) : nil
        var result = Recipe(id: id, title: name, caption: "", image: "", cuisine: "Своё блюдо",
                            minutes: minutes, kcal: perServing, protein: nil, allergens: [],
                            ingredients: ingredients, steps: steps, mealKinds: mealKinds)
        result.baseServings = Double(servings)
        result.energyEstimate = energy
        result.kcalEstimated = perServing != nil
        result.nutrients = NutrientEstimator.estimate(result)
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
            let ids = visibleDishes.filter { $0.kitchenID == kitchen.id }.map(\.id)
            guard !ids.isEmpty else { return nil }
            return LadCourse(id: kitchen.id, titleRu: kitchen.name, titleEn: kitchen.name, summaryRu: "", summaryEn: "",
                             category: "personal", access: "free", status: "published", recipeIDs: ids,
                             days: nil, suggestedPairs: nil)
        }
    }
}
