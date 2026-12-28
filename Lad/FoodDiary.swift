import Foundation

enum FoodPreparation: String, Codable, CaseIterable {
    case fresh, readyCold, microwave, stove, oven
    var reheated: Bool { ![.fresh, .readyCold].contains(self) }
    var label: String {
        switch self {
        case .fresh: return "Свежеприготовленное"
        case .readyCold: return "Готовое, без разогрева"
        case .microwave: return "Разогрел в микроволновке"
        case .stove: return "Разогрел на плите"
        case .oven: return "Разогрел в духовке"
        }
    }
}

struct DiaryFood: Identifiable, Codable {
    var id: String = UUID().uuidString
    var recipeID: String?
    var title: String
    var servings: Double
    var referenceWeightGrams: Double? = nil
    var actualWeightGrams: Double? = nil
    var kcalPerServing: Double?
    // Raw title remains stable; catalogue translations are captured at logging
    // time so a later catalogue update cannot rewrite a historical meal.
    var localizedTitles: [String: String]? = nil
    var nutrientsPerServing: [String: NutrientValue]
    var reheatedNutrientsPerServing: [String: NutrientValue]? = nil
    var preparation: FoodPreparation = .fresh
    var preparedDishID: String? = nil
    var isBeverage: Bool = false
    /// Snapshot of exact component amounts and label revisions at logging time.
    var components: [DiaryFoodComponent]? = nil
    /// Nutrient keys whose total in this food came from partial component coverage.
    var incompleteNutrientKeys: Set<String>? = nil
    /// Known liquid component volume (ml) per 1 base serving (separate from final yield).
    var liquidMillilitresPerServing: Double? = nil
    var liquidIncomplete: Bool? = nil
    var isFixedPortion: Bool? = nil

    init(recipe: Recipe, servings: Double) {
        recipeID = recipe.id
        title = recipe.title
        self.servings = servings
        kcalPerServing = recipe.effectiveKcal
        nutrientsPerServing = recipe.nutrients
        if !recipe.isPersonal {
            localizedTitles = Dictionary(uniqueKeysWithValues: L10n.supportedLanguages.map {
                ($0, L10n.translated(recipe.title, in: $0))
            })
        }
        if nutrientsPerServing["protein"] == nil, let protein = recipe.protein {
            nutrientsPerServing["protein"] = NutrientValue(amount: Double(protein), unit: "г", source: "", coverage: 1)
        }
        reheatedNutrientsPerServing = (recipe.isBeverage || recipe.isFixedPortion) ? nil : nutrientsPerServing.merging(NutrientEstimator.reheated(recipe), uniquingKeysWith: { _, reheated in reheated })
        isBeverage = recipe.isBeverage
        components = recipe.componentSnapshots
        let incomplete = Set(recipe.nutrientCompleteness.filter { !$0.value }.keys)
        incompleteNutrientKeys = incomplete.isEmpty ? nil : incomplete
        liquidMillilitresPerServing = recipe.liquidMillilitresPerServing
        liquidIncomplete = recipe.liquidIncomplete ? true : nil
        isFixedPortion = recipe.isFixedPortion ? true : nil
    }

    init(title: String, servings: Double = 1, kcal: Double? = nil, nutrients: [String: NutrientValue] = [:]) {
        self.title = title
        self.servings = servings
        kcalPerServing = kcal
        nutrientsPerServing = nutrients
    }

    mutating func setPackageWeight(_ weight: Double) {
        guard let referenceWeightGrams, referenceWeightGrams > 0, weight.isFinite, weight > 0 else { return }
        actualWeightGrams = weight
        servings = weight / referenceWeightGrams
    }

    var kcal: Double? { kcalPerServing.map { $0 * servings } }
    var displayTitle: String { localizedTitles?[L10n.languageCode] ?? title }
    var nutrients: [String: NutrientValue] {
        let values = preparation.reheated ? (reheatedNutrientsPerServing ?? nutrientsPerServing) : nutrientsPerServing
        return values.mapValues { NutrientValue(amount: $0.amount * servings, unit: $0.unit, source: $0.source, coverage: $0.coverage) }
    }
    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 300 &&
        servings.isFinite && servings > 0 && servings <= 20 &&
        (referenceWeightGrams.map { $0.isFinite && $0 > 0 && $0 <= 10000 } ?? true) &&
        (actualWeightGrams.map { $0.isFinite && $0 > 0 && $0 <= 10000 } ?? true) &&
        (kcalPerServing.map { $0.isFinite && $0 >= 0 && $0 <= 20000 } ?? true) &&
        nutrientsPerServing.values.allSatisfy { $0.amount.isFinite && $0.amount >= 0 }
    }
}

struct DiaryEntry: Identifiable, Codable {
    var id: String = UUID().uuidString
    var memberID: String
    var memberName: String
    var eatenAt: Date
    var mealKind: Int
    // Week + slot identity: 0-0 must not accidentally match next week's 0-0.
    var planKey: String? = nil
    var foods: [DiaryFood]
    var note: String = ""
    var timeEstimated: Bool = false
    var updatedAt: Date = .now
    var kcal: Double? {
        let values = foods.compactMap(\.kcal)
        return values.count == foods.count && !values.isEmpty ? values.reduce(0, +) : nil
    }
    var isValid: Bool { (0...3).contains(mealKind) && !foods.isEmpty && foods.count <= 30 &&
        foods.allSatisfy(\.isValid) && note.count <= 2000 && !memberID.isEmpty }
}

struct PreparedDish: Identifiable, Codable {
    var id: String = UUID().uuidString
    var food: DiaryFood
    var totalServings: Double
    var preparedAt: Date
    var useBy: Date
    var updatedAt: Date = .now
    var discardedAt: Date? = nil
    // A physical batch, not an endlessly reusable "ready" flag.
    func remaining(in entries: [DiaryEntry]) -> Double {
        guard discardedAt == nil else { return 0 }
        let used = entries.flatMap(\.foods).filter { $0.preparedDishID == id }.reduce(0) { $0 + $1.servings }
        return max(0, totalServings - used)
    }
}

enum DiaryCore {
    static func planKey(startDate: Date, slotID: String, memberID: String) -> String {
        "\(Int(startDate.timeIntervalSince1970))|\(slotID)|\(memberID)"
    }
    static func visible(_ state: DemoState) -> [DiaryEntry] {
        (state.diaryEntries ?? []).filter { entry in
            (state.diaryDeletedAt?[entry.id]).map { $0 < entry.updatedAt } ?? true
        }.sorted { ($0.eatenAt, $0.id) < ($1.eatenAt, $1.id) }
    }
    static func total(_ entries: [DiaryEntry], key: String) -> (amount: Double, unit: String, unknown: Int) {
        let detailed = detailedTotal(entries, key: key)
        return (detailed.amount, detailed.unit, detailed.missing + detailed.partial)
    }
    static func detailedTotal(_ entries: [DiaryEntry], key: String) -> (amount: Double, unit: String, missing: Int, partial: Int) {
        let foods = entries.flatMap(\.foods)
        var amount = 0.0
        var unit = "г"
        var missing = 0
        var partial = 0
        for food in foods {
            if let value = food.nutrients[key] {
                amount += value.amount
                unit = value.unit
                if value.coverage < 0.999 || food.incompleteNutrientKeys?.contains(key) == true {
                    partial += 1
                }
            } else {
                missing += 1
            }
        }
        return (amount, unit, missing, partial)
    }
    static func preparationLabel(_ kind: Int) -> String {
        L10n.text(["Завтрак", "Обед", "Ужин", "Перекус"][min(3, max(0, kind))])
    }
    static func csv(_ entries: [DiaryEntry]) -> String {
        // Stable machine-readable column names; an empty cell means unknown,
        // not zero. RFC 4180 quoting and spreadsheet formula-injection defense.
        let keys = NutrientGuide.displayOrder
        let columns = ["entry_id", "person", "eaten_at", "meal", "food", "base_servings", "actual_weight_g",
                       "preparation", "kcal", "time_estimated", "prepared_batch_id", "note", "liquid_ml"] +
            keys.flatMap { [$0, $0 + "_unit", $0 + "_status"] }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        iso.timeZone = .current
        func number(_ value: Double?) -> String { value.map { String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "" }
        func cell(_ value: String) -> String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let safe = ["=", "+", "-", "@"].contains(where: { trimmed.hasPrefix($0) }) ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = [columns.map(cell).joined(separator: ",")]
        for entry in entries.sorted(by: { $0.eatenAt < $1.eatenAt }) {
            for food in entry.foods {
                let liquid = food.liquidMillilitresPerServing.map { $0 * food.servings }
                var values = [entry.id, entry.memberName, iso.string(from: entry.eatenAt), preparationLabel(entry.mealKind),
                              food.displayTitle, number(food.servings), number(food.actualWeightGrams),
                              L10n.text(food.preparation.label), number(food.kcal), entry.timeEstimated ? "true" : "false",
                              food.preparedDishID ?? "", entry.note, number(liquid)]
                for key in keys {
                    let nutrient = food.nutrients[key]
                    let unit = nutrient?.unit ?? ""
                    let status: String
                    if let nutrient {
                        let isPartial = nutrient.coverage < 0.999 || food.incompleteNutrientKeys?.contains(key) == true
                        status = isPartial ? "partial" : "complete"
                    } else {
                        status = "unknown"
                    }
                    values += [number(nutrient?.amount), ["г": "g", "мг": "mg", "мкг": "mcg", "мл": "ml"][unit] ?? unit, status]
                }
                rows.append(values.map(cell).joined(separator: ","))
            }
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }
}

struct PersonalCloudSnapshot: Codable {
    var schemaVersion: Int = 1
    var state: DemoState
    var modifiedAt: Date
    var deviceID: String
    var language: String?

    static func merge(_ local: Self, _ remote: Self) -> Self {
        let remoteWins = (remote.modifiedAt, remote.deviceID) > (local.modifiedAt, local.deviceID)
        var result = remoteWins ? remote : local
        var deleted = local.state.diaryDeletedAt ?? [:]
        for (id, date) in remote.state.diaryDeletedAt ?? [:] { deleted[id] = max(deleted[id] ?? .distantPast, date) }
        var entries: [String: DiaryEntry] = [:]
        for entry in (local.state.diaryEntries ?? []) + (remote.state.diaryEntries ?? []) {
            if entries[entry.id].map({ $0.updatedAt <= entry.updatedAt }) ?? true { entries[entry.id] = entry }
        }
        result.state.diaryEntries = entries.values.sorted { $0.id < $1.id }
        result.state.diaryDeletedAt = deleted
        var batches: [String: PreparedDish] = [:]
        for batch in (local.state.preparedDishes ?? []) + (remote.state.preparedDishes ?? []) {
            if batches[batch.id].map({ $0.updatedAt <= batch.updatedAt }) ?? true { batches[batch.id] = batch }
        }
        result.state.preparedDishes = batches.values.sorted { $0.id < $1.id }
        result.state.ingredientPrices = FoodCost.merge(local.state.ingredientPrices ?? [], remote.state.ingredientPrices ?? [])
        // Measurements and profile ownership stay on this device, including when an older pilot
        // cloud snapshot is applied. It is never part of a CloudKit upload.
        result.state.weightEntries = local.state.weightEntries
        result.state.phoneProfiles = local.state.phoneProfiles
        result.state.shoppingBudget = local.state.shoppingBudget
        result.state.groceryExpenses = local.state.groceryExpenses
        result.state.personalCookbook = local.state.personalCookbook
        result.state.labelProducts = local.state.labelProducts
        result.state.labelProductSnapshots = local.state.labelProductSnapshots
        result.state.preferredMixMarket = local.state.preferredMixMarket
        result.state.activeCourseIDs = CourseAliases.canonical(result.state.activeCourseIDs ?? [CourseAliases.mediterranean])
        // Reconcile meal marks against merged facts, including removed facts.
        for slot in result.state.slots {
            for member in result.state.members {
                let key = DiaryCore.planKey(startDate: result.state.startDate, slotID: slot.id, memberID: member.id)
                let hasHistory = entries.values.contains { $0.planKey == key }
                if hasHistory {
                    let mark = "\(slot.id)-\(member.id)"
                    if DiaryCore.visible(result.state).contains(where: { $0.planKey == key }) { result.state.eatenIDs.insert(mark) }
                    else { result.state.eatenIDs.remove(mark) }
                }
            }
        }
        return result
    }
}

extension LadStore {
    var diary: [DiaryEntry] { DiaryCore.visible(state) }
    func diaryEntry(for slot: MealSlot, memberID: String? = nil) -> DiaryEntry? {
        let key = DiaryCore.planKey(startDate: state.startDate, slotID: slot.id, memberID: memberID ?? currentMember.id)
        return diary.last { $0.planKey == key }
    }
    func diaryDraft(for slot: MealSlot, member: FamilyMember? = nil) -> DiaryEntry {
        let currentMember = member ?? self.currentMember
        if let entry = diaryEntry(for: slot, memberID: currentMember.id) { return entry }
        let day = Calendar.current.date(byAdding: .day, value: slot.day, to: state.startDate) ?? now
        let time = Calendar.current.isDate(day, inSameDayAs: now) ? now :
            Calendar.current.date(bySettingHour: mealSchedule.endMinute(for: slot.kind) / 60,
                                  minute: mealSchedule.endMinute(for: slot.kind) % 60, second: 0, of: day) ?? day
        let memberRecipes = recipes(slot, for: currentMember.id)
        let foods = memberRecipes.filter { !$0.isUnavailable }.map { recipe -> DiaryFood in
            let portions = portion(for: currentMember, recipe: recipe, slot: slot)
            var food = DiaryFood(recipe: recipe, servings: portions)
            if let batchID = slot.preparedDishIDs?[recipe.id],
               let batch = state.preparedDishes?.first(where: { $0.id == batchID && $0.discardedAt == nil }) {
                food = batch.food
                food.id = UUID().uuidString
                food.servings = portions
                food.preparedDishID = batchID
                food.preparation = .readyCold
            }
            return food
        }
        let planKey = DiaryCore.planKey(startDate: state.startDate, slotID: slot.id, memberID: currentMember.id)
        return DiaryEntry(id: "meal|" + planKey, memberID: currentMember.id, memberName: currentMember.name, eatenAt: min(time, now),
                          mealKind: slot.kind, planKey: DiaryCore.planKey(startDate: state.startDate, slotID: slot.id,
                                                                       memberID: currentMember.id), foods: foods)
    }
    /// Who ate this meal, ticked straight from the meal card: a tap records the
    /// planned dishes for that person, a second tap removes their record. Someone
    /// who was not at the table is added to it first.
    func toggleEaten(_ slot: MealSlot, member: FamilyMember) {
        guard slot.day <= currentDay, slot.hasAnyPlannedDish else { return }
        if let entry = diaryEntry(for: slot, memberID: member.id) {
            removeDiaryEntry(entry)
            return
        }
        if !slot.memberIDs.contains(member.id) {
            var next = state
            guard let index = next.slots.firstIndex(where: { $0.id == slot.id }) else { return }
            next.slots[index].memberIDs.append(member.id)
            state = next
        }
        let current = state.slots.first { $0.id == slot.id } ?? slot
        saveDiaryEntry(diaryDraft(for: current, member: member))
    }
    func hasEaten(_ slot: MealSlot, member: FamilyMember) -> Bool {
        diaryEntry(for: slot, memberID: member.id) != nil
    }
    func plannedSlot(for entry: DiaryEntry) -> MealSlot? {
        guard let planKey = entry.planKey else { return nil }
        return state.slots.first { planKey == DiaryCore.planKey(startDate: state.startDate, slotID: $0.id, memberID: entry.memberID) }
    }

    func saveMealDiary(_ entries: [DiaryEntry], in slot: MealSlot) -> Bool {
        guard let index = state.slots.firstIndex(where: { $0.id == slot.id }),
              slot.day <= currentDay,
              Set(entries.map(\.memberID)).count == entries.count,
              Set(entries.map(\.id)).count == entries.count,
              Set(entries.map(\.memberID)).isSubset(of: Set(state.members.map(\.id))) else { return false }
        let originals = diary
        var next = state
        let selected = Set(entries.map(\.memberID))
        for member in state.members where !selected.contains(member.id) {
            if let old = diaryEntry(for: slot, memberID: member.id) { deleteDiaryEntry(old, from: &next) }
        }
        var saved: [DiaryEntry] = []
        for original in entries {
            let key = DiaryCore.planKey(startDate: state.startDate, slotID: slot.id, memberID: original.memberID)
            guard original.planKey == key else { return false }
            var entry = original
            if entry.mealKind == slot.kind && Calendar.current.isDate(entry.eatenAt, inSameDayAs: date(ofDay: slot.day)) {
                if !next.slots[index].memberIDs.contains(entry.memberID) { next.slots[index].memberIDs.append(entry.memberID) }
            } else {
                if let previous = diaryEntry(for: slot, memberID: entry.memberID) { deleteDiaryEntry(previous, from: &next) }
                entry.id = UUID().uuidString
                entry.planKey = nil
            }
            writeDiaryEntry(entry, into: &next)
            saved.append(entry)
        }
        guard diaryEditsAreValid(saved, in: next, previously: originals) else { return false }
        state = next
        return true
    }

    @discardableResult func saveDiaryEntry(_ entry: DiaryEntry) -> Bool {
        var next = state
        writeDiaryEntry(entry, into: &next)
        guard diaryEditsAreValid([entry], in: next, previously: diary) else { return false }
        state = next
        return true
    }

    private func diaryEditsAreValid(_ entries: [DiaryEntry], in next: DemoState, previously originals: [DiaryEntry]) -> Bool {
        guard entries.allSatisfy({ $0.isValid && $0.eatenAt <= now.addingTimeInterval(60) }) else { return false }
        let updated = DiaryCore.visible(next)
        for entry in entries {
            for batchID in Set(entry.foods.compactMap(\.preparedDishID)) {
                let foods = entry.foods.filter { $0.preparedDishID == batchID }
                guard let batch = next.preparedDishes?.first(where: { $0.id == batchID }),
                      entry.eatenAt >= batch.preparedAt,
                      Calendar.current.startOfDay(for: entry.eatenAt) <= Calendar.current.startOfDay(for: batch.useBy),
                      foods.allSatisfy({ $0.recipeID == batch.food.recipeID }) else { return false }
                let needed = foods.reduce(0) { $0 + $1.servings }
                if batch.discardedAt != nil {
                    let previous = originals.first(where: { $0.id == entry.id })?.foods.filter { $0.preparedDishID == batchID }.reduce(0) { $0 + $1.servings } ?? 0
                    guard needed <= previous + 0.001 else { return false }
                } else {
                    guard needed <= batch.remaining(in: updated.filter { $0.id != entry.id }) + 0.001 else { return false }
                }
            }
        }
        return true
    }

    private func writeDiaryEntry(_ entry: DiaryEntry, into next: inout DemoState) {
        var saved = entry
        saved.updatedAt = .now
        next.diaryEntries = (next.diaryEntries ?? []).filter { $0.id != entry.id } + [saved]
        next.diaryDeletedAt?.removeValue(forKey: entry.id)
        if let planKey = entry.planKey {
            for slot in next.slots where planKey == DiaryCore.planKey(startDate: next.startDate, slotID: slot.id, memberID: entry.memberID) {
                next.eatenIDs.insert("\(slot.id)-\(entry.memberID)")
                next.skippedSlotIDs?.remove(slot.id)
            }
        }
    }

    func removeDiaryEntry(_ entry: DiaryEntry) {
        var next = state
        deleteDiaryEntry(entry, from: &next)
        state = next
    }

    private func deleteDiaryEntry(_ entry: DiaryEntry, from next: inout DemoState) {
        var deleted = next.diaryDeletedAt ?? [:]
        deleted[entry.id] = .now
        next.diaryDeletedAt = deleted
        if let planKey = entry.planKey {
            for slot in next.slots where planKey == DiaryCore.planKey(startDate: next.startDate, slotID: slot.id, memberID: entry.memberID) {
                next.eatenIDs.remove("\(slot.id)-\(entry.memberID)")
            }
        }
    }
    var preparedDishes: [PreparedDish] {
        (state.preparedDishes ?? []).filter { $0.discardedAt == nil && $0.remaining(in: diary) > 0.001 }
            .sorted { $0.useBy < $1.useBy }
    }
    struct PreparedConsumptionReport: Equatable {
        var consumed: Bool = false
        var shortIngredients: [String] = []
        var unknownStockIngredients: [String] = []
    }

    func savePreparedDish(_ dish: PreparedDish, cookedRecipe: Recipe? = nil, consumePantry: Bool = false) {
        _ = savePreparedDishWithReport(dish, cookedRecipe: cookedRecipe, consumePantry: consumePantry)
    }

    @discardableResult
    func savePreparedDishWithReport(_ dish: PreparedDish, cookedRecipe: Recipe? = nil, consumePantry: Bool = false) -> PreparedConsumptionReport {
        guard dish.totalServings.isFinite, dish.totalServings > 0, dish.totalServings <= 100,
              dish.food.isValid, dish.useBy >= dish.preparedAt else { return PreparedConsumptionReport() }
        var report = PreparedConsumptionReport()
        var next = state
        let isNew = !(next.preparedDishes ?? []).contains { $0.id == dish.id }
        if isNew && consumePantry, let recipe = cookedRecipe {
            report.consumed = true
            var items = pantry.map(IngredientMeasures.normalized)
            for ingredient in recipe.ingredients.map(IngredientMeasures.normalized) {
                guard let amount = ingredient.amount, amount > 0 else { continue }
                let targetKey = PlanningCore.key(for: ingredient)
                var needed = amount * dish.totalServings / max(1, recipe.baseServings)
                let indices = items.indices.sorted { (items[$0].expiresOn ?? .distantFuture) < (items[$1].expiresOn ?? .distantFuture) }
                var sawMatchingUnknown = false
                for index in indices where needed > 0.0001 && PlanningCore.key(for: items[index]) == targetKey {
                    guard items[index].expiresOn.map({ Calendar.current.startOfDay(for: $0) >= Calendar.current.startOfDay(for: dish.preparedAt) }) ?? true else { continue }
                    guard let available = items[index].quantity else {
                        sawMatchingUnknown = true
                        continue
                    }
                    let taken = min(needed, max(0, available))
                    items[index].quantity = max(0, available - taken)
                    needed -= taken
                }
                if needed > 0.001 {
                    if sawMatchingUnknown { report.unknownStockIngredients.append(ingredient.name) }
                    else { report.shortIngredients.append(ingredient.name) }
                }
            }
            next.pantryItems = items
        }
        next.preparedDishes = (next.preparedDishes ?? []).filter { $0.id != dish.id } + [dish]
        state = next
        return report
    }
    func discardPreparedDish(_ dish: PreparedDish) {
        guard let index = state.preparedDishes?.firstIndex(where: { $0.id == dish.id }) else { return }
        var next = state
        next.preparedDishes?[index].discardedAt = .now
        next.preparedDishes?[index].updatedAt = .now
        state = next
    }
    func attachPreparedDish(_ dish: PreparedDish, to slot: MealSlot) -> Bool {
        guard !isSkipped(slot), !state.eatenIDs.contains(where: { $0.hasPrefix(slot.id + "-") }),
              let recipeID = dish.food.recipeID, slot.allRecipeIDs.contains(recipeID),
              dish.remaining(in: diary) > 0, dish.discardedAt == nil,
              state.preparedDishes?.contains(where: { $0.id == dish.id && $0.discardedAt == nil }) == true,
              let index = state.slots.firstIndex(where: { $0.id == slot.id }) else { return false }
        let day = Calendar.current.date(byAdding: .day, value: slot.day, to: state.startDate) ?? now
        guard Calendar.current.startOfDay(for: day) <= Calendar.current.startOfDay(for: dish.useBy),
              Calendar.current.startOfDay(for: day) >= Calendar.current.startOfDay(for: dish.preparedAt) else { return false }
        var next = state
        var attached = next.slots[index].preparedDishIDs ?? [:]
        attached[recipeID] = dish.id
        next.slots[index].preparedDishIDs = attached
        state = next
        return true
    }
}
