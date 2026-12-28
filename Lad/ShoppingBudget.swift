import Foundation

struct ShoppingMonth {
    let interval: DateInterval

    init?(containing date: Date, calendar: Calendar = .current) {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return nil }
        self.interval = interval
    }

    func contains(_ date: Date) -> Bool {
        date >= interval.start && date < interval.end
    }

    func includesPendingItem(due: Date?) -> Bool {
        due.map { $0 < interval.end } ?? true
    }
}

struct MonthlyShoppingPlan {
    let slots: [MealSlot]
    let requirements: PlanRequirements
    let forecastStart: Date?

    var unplannedMealCount: Int {
        slots.filter {
            !$0.sharedMealMemberIDs.isEmpty && $0.recipeID == Recipe.unplanned.id
                && requirements.slots[$0.id]?.availability != .skipped
                && requirements.slots[$0.id]?.availability != .eaten
        }.count
    }
}

enum ShoppingSavingsLevel: String, Codable, CaseIterable, Identifiable {
    case balanced, economy, maximum

    var id: String { rawValue }
    var title: String {
        switch self {
        case .balanced: L10n.text("Соблюдать лимит")
        case .economy: L10n.text("Экономия")
        case .maximum: L10n.text("Максимум экономии")
        }
    }

    func target(for estimate: Double, remaining: Double?) -> Double {
        switch self {
        case .balanced: remaining ?? estimate
        case .economy: min(estimate * 0.90, remaining ?? estimate)
        case .maximum: 0
        }
    }
}

struct ShoppingBudget: Codable, Equatable {
    var currency: String
    var weeklyLimit: Double?
    var level: ShoppingSavingsLevel = .balanced

    static func amount(from input: String) -> Double? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard value.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else { return nil }
        return Double(value)
    }

    static func input(_ amount: Double) -> String {
        amount.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }
}

struct GroceryExpense: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var title: String
    var amount: Double
    var currency: String
    var date: Date
    var includedReceiptIDs: Set<String>? = nil

    var recordedReceiptIDs: Set<String> { (includedReceiptIDs ?? []).union([id]) }
}

struct ShoppingBudgetProjection: Equatable {
    let budget: ShoppingBudget
    let spent: Double
    let otherSpending: [String: Double]
    let expensesToComplete: Int
    let remainingEstimate: Double
    let unknownItems: Set<String>
    let manualCount: Int

    var projected: Double { spent + remainingEstimate }
    var availableToSpend: Double? { budget.weeklyLimit.map { max(0, $0 - spent) } }
    var difference: Double? { budget.weeklyLimit.map { $0 - projected } }
    var missingPrices: Int { unknownItems.count + manualCount }
    var isIncomplete: Bool { missingPrices > 0 || expensesToComplete > 0 || !otherSpending.isEmpty }

    init(budget: ShoppingBudget, expenses: [GroceryExpense], unpaidReceipts: Int, needs: [ShoppingNeed],
         prices: [IngredientPrice], manualCount: Int) {
        self.init(budget: budget, expenses: expenses, unpaidReceipts: unpaidReceipts, needs: needs,
                  priceIndex: FoodCost.PriceIndex(prices), manualCount: manualCount)
    }

    init(budget: ShoppingBudget, expenses: [GroceryExpense], unpaidReceipts: Int, needs: [ShoppingNeed],
         priceIndex: FoodCost.PriceIndex, manualCount: Int) {
        self.budget = budget
        let totals = Dictionary(grouping: expenses, by: \.currency).mapValues { $0.reduce(0) { $0 + $1.amount } }
        spent = totals[budget.currency] ?? 0
        otherSpending = totals.filter { $0.key != budget.currency }
        expensesToComplete = unpaidReceipts
        let estimate = ShoppingEstimate(needs: needs, priceIndex: priceIndex)
        remainingEstimate = estimate.totals[budget.currency] ?? 0
        unknownItems = Set(needs.filter { $0.amountUnknown || estimate.itemCosts[$0.id]?.currency != budget.currency }.map(\.id))
        self.manualCount = manualCount
    }
}

struct ShoppingBudgetImpact {
    let before: ShoppingBudgetProjection
    let after: ShoppingBudgetProjection
    let priceQuotes: [ShoppingBudgetPriceQuote]
}

struct ShoppingBudgetPriceQuote: Equatable {
    let product: String
    let unit: String
    let currency: String
    let quantity: Double
    let price: Double

    init(_ price: IngredientPrice) {
        product = price.id
        unit = price.packageUnit
        currency = price.currency
        quantity = price.packageQuantity
        self.price = price.packagePrice
    }
}

enum ShoppingBudgetPlanner {
    /// Compare the full shopping list after each substitution, so ingredients
    /// shared by several meals and fridge stock are only counted once.
    static func cheaperSlots(_ original: [MealSlot], options: [String: [String]], target: Double,
                             allowed: ([MealSlot]) -> Bool = { _ in true },
                             projection: ([MealSlot]) -> ShoppingBudgetProjection) -> [MealSlot] {
        var slots = original
        var current = projection(slots)
        for index in slots.indices.sorted(by: {
            (slots[$0].day, slots[$0].chronologicalOrder, slots[$0].id) < (slots[$1].day, slots[$1].chronologicalOrder, slots[$1].id)
        }) {
            if Task.isCancelled || current.remainingEstimate <= target + 0.005 { break }
            let slot = slots[index]
            let used = Set(slots.filter { $0.day == slot.day && $0.id != slot.id }.flatMap(\.allRecipeIDs))
                .union(slot.allRecipeIDs)
            var best: (id: String, projection: ShoppingBudgetProjection)?
            for id in options[slot.id] ?? [] where !used.contains(id) {
                var candidate = slots
                candidate[index].replaceSharedMeal(with: id)
                let estimate = projection(candidate)
                guard estimate.unknownItems.isSubset(of: current.unknownItems),
                      current.remainingEstimate - estimate.remainingEstimate >= 0.01 else { continue }
                if let best, estimate.remainingEstimate >= best.projection.remainingEstimate - 0.005 { continue }
                guard allowed(candidate) else { continue }
                best = (id, estimate)
            }
            if let best {
                slots[index].replaceSharedMeal(with: best.id)
                current = best.projection
            }
        }
        return slots
    }
}
