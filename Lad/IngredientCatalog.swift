import Foundation

struct ProductCopy: Codable {
    let ru: String
    let en: String
    let uk: String
    var localized: String {
        switch L10n.languageCode {
        case "en": en
        case "uk": uk
        case "he": L10n.text(ru) == ru ? en : L10n.text(ru)
        default: ru
        }
    }
}

struct IngredientProfile: Identifiable, Codable {
    let id: String
    let name: String
    let category: String
    let image: String
    let description: ProductCopy
    let storage: ProductCopy
    let cooking: ProductCopy
    var title: String { L10n.text(name) }
    var nutrients: [String: NutrientValue] { NutrientEstimator.ingredientComposition(name: name) }
    var compositionSource: URL? { NutrientEstimator.ingredientSource(name: name) }
}

enum IngredientCatalog {
    static let all: [IngredientProfile] = {
        guard let url = Bundle.main.url(forResource: "ingredient-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let products = try? JSONDecoder().decode([IngredientProfile].self, from: data),
              Set(products.map(\.id)).count == products.count,
              Set(products.map { ProductNames.canonical($0.name) }).count == products.count else { return [] }
        return products
    }()
    static func product(_ name: String) -> IngredientProfile? {
        all.first { ProductNames.canonical($0.name) == ProductNames.canonical(name) }
    }
    private static let extraPhotos = [
        "Дрожжи": "dry-yeast", "Кукурузная мука": "corn-flour", "Сливочное масло": "butter",
        "Кинза": "cilantro", "Хмели-сунели": "khmeli-suneli", "Фасоль": "dry-beans",
        "Острый перец": "chili-pepper", "Баранина": "lamb", "Сулугуни": "suluguni",
        "Тархун": "tarragon", "Щавель": "sorrel", "Гранат": "pomegranate",
    ].reduce(into: [String: String]()) { $0[ProductNames.canonical($1.key)] = "Ingredient-" + $1.value }

    static func photo(for name: String) -> String? {
        if let image = product(name)?.image, !image.isEmpty { return image }
        return extraPhotos[ProductNames.canonical(name)]
    }

    static let storageSource = URL(string: "https://www.foodsafety.gov/food-safety-charts/cold-food-storage-charts")!
    static let foodKeeperSource = URL(string: "https://www.foodsafety.gov/keep-food-safe/foodkeeper-app")!
}

// A personal observed purchase price, not a market-price prediction. A deletion
// is retained as a tombstone so an older iCloud snapshot cannot resurrect it.
struct IngredientPrice: Codable, Identifiable {
    var productName: String
    var packagePrice: Double
    var packageQuantity: Double
    var packageUnit: String
    var currency: String
    var updatedAt: Date = .now
    var deletedAt: Date? = nil
    var reference: PriceReference? = nil
    /// Stable product variant reference (`LabelProduct.id`) when priced for a specific SKU/market.
    var productRef: String? = nil
    var id: String {
        if let productRef, !productRef.isEmpty { return "label:\(productRef)" }
        return ProductNames.canonical(productName)
    }
    var isValid: Bool {
        !productName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        packagePrice.isFinite && packagePrice >= 0 && packageQuantity.isFinite && packageQuantity > 0 &&
        ["г", "кг", "мл", "л", "шт."].contains(packageUnit) &&
        currency.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil
    }
}

struct IngredientCost {
    let amount: Double
    let maximum: Double
    let currency: String
    let approximate: Bool
    var wholePacksNeeded: Int? = nil
    var wholePacksCost: Double? = nil
    var packageQuantity: Double? = nil
    var packageUnit: String? = nil
}

struct RecipeCost {
    var totals: [String: Double] = [:]
    var maximums: [String: Double] = [:]
    var missingNames: [String] = []
    var approximate = false
    var isComplete: Bool { missingNames.isEmpty }
    var hasPrices: Bool { !totals.isEmpty }
}

struct ShoppingEstimate {
    let itemCosts: [String: IngredientCost]
    let totals: [String: Double]
    let wholePackTotals: [String: Double]
    let unpricedCount: Int

    init(needs: [ShoppingNeed], prices: [IngredientPrice], manualCount: Int = 0) {
        self.init(needs: needs, priceIndex: FoodCost.PriceIndex(prices), manualCount: manualCount)
    }

    init(needs: [ShoppingNeed], priceIndex: FoodCost.PriceIndex, manualCount: Int = 0) {
        var itemCosts: [String: IngredientCost] = [:]
        var totals: [String: Double] = [:]
        var wholePackTotals: [String: Double] = [:]
        for need in needs {
            var ingredient = Ingredient(name: need.name, amount: need.missing, unit: need.unit, category: need.category)
            ingredient.productRef = need.productRef
            guard let cost = FoodCost.ingredient(ingredient, priceIndex: priceIndex) else { continue }
            itemCosts[need.id] = cost
            totals[cost.currency, default: 0] += cost.amount
            if let packCost = cost.wholePacksCost {
                wholePackTotals[cost.currency, default: 0] += packCost
            }
        }
        self.itemCosts = itemCosts
        self.totals = totals
        self.wholePackTotals = wholePackTotals
        self.unpricedCount = needs.count - itemCosts.count + manualCount
    }

    var displayTotal: String {
        totals.keys.sorted().map { "≈ " + FoodCost.money(totals[$0] ?? 0, currency: $0) }.joined(separator: " · ")
    }

    var displayWholePackTotal: String {
        wholePackTotals.keys.sorted().map { FoodCost.money(wholePackTotals[$0] ?? 0, currency: $0) }.joined(separator: " · ")
    }
}

enum FoodCost {
    struct PriceIndex {
        private let prices: [String: IngredientPrice]

        init(_ prices: [IngredientPrice]) {
            self.prices = Dictionary(prices.map { ($0.id, $0) }, uniquingKeysWith: { original, next in
                original.updatedAt < next.updatedAt ? next : original
            })
        }

        fileprivate func price(for name: String) -> IngredientPrice? {
            FoodCost.price(for: name) { key in prices[key] }
        }

        fileprivate func price(for ingredient: Ingredient) -> IngredientPrice? {
            if let ref = ingredient.productRef, !ref.isEmpty {
                return prices["label:\(ref)"].flatMap { $0.deletedAt == nil && $0.isValid ? $0 : nil }
            }
            return price(for: ingredient.name)
        }
    }

    private static func pricingMeasure(_ ingredient: Ingredient) -> Ingredient {
        // Preserve physical pack units. Pantry's old 1 g/ml convention must
        // not turn a 500 ml oil bottle into a 500 g bottle for pricing.
        let units: [String: (String, Double)] = [
            "г": ("г", 1), "гр": ("г", 1), "гр.": ("г", 1), "g": ("г", 1),
            "кг": ("г", 1000), "kg": ("г", 1000),
            "мл": ("мл", 1), "ml": ("мл", 1), "л": ("мл", 1000), "l": ("мл", 1000),
            "шт.": ("шт.", 1), "шт": ("шт.", 1), "pcs": ("шт.", 1)
        ]
        guard let (unit, factor) = units[ProductNames.normalized(ingredient.unit)] else {
            return IngredientMeasures.normalized(ingredient)
        }
        var result = ingredient
        result.unit = unit
        result.amount = ingredient.amount.map { $0 * factor }
        result.amountMax = ingredient.amountMax.map { $0 * factor }
        return result
    }
    // USDA SR Legacy household weights: 4.5 g per 5 ml teaspoon of
    // these oils. Dairy and other thin liquids use the same 1 g/ml proxy the
    // pantry already uses. Never apply a density to an unnamed powder.
    private static func gramsPerMilliliter(_ name: String) -> Double? {
        let key = ProductNames.canonical(name)
        let oils = ["Оливковое масло", "Растительное масло", "Кунжутное масло", "Ореховое масло"]
        if oils.contains(where: { ProductNames.canonical($0) == key }) { return 0.9 }
        let thin = ["Молоко", "Вода", "Йогурт натуральный", "Йогурт греческий", "Сметана", "Кефир",
                    "Ряженка", "Мясной бульон", "Томатный сок", "Лимонный сок", "Соевый соус",
                    "Красное сухое вино", "Белое сухое вино", "Винный уксус", "Яблочный уксус", "Майонез"]
        if thin.contains(where: { ProductNames.canonical($0) == key }) { return 1 }
        return nil
    }
    /// Grams for a priced measure. Millilitres convert only through a named density.
    /// A piece or spoon uses the food-specific household weight, never 1 g.
    private static func pricedGrams(_ item: Ingredient, name: String) -> Double? {
        guard let amount = item.amount, amount.isFinite, amount > 0 else { return nil }
        switch item.unit {
        case "г": return amount
        case "мл":
            guard let density = gramsPerMilliliter(name) else { return nil }
            return amount * density
        default:
            return EnergyEstimator.estimatedGrams(for: item)
        }
    }
    // Same shopping category when the recipe name is more specific than the price list.
    // Keys go through ProductNames.normalized: diacritic folding turns й into и.
    private static let priceAliases: [String: String] = {
        let pairs = [
            "свиная вырезка": "Свинина", "свиные ножки": "Свинина", "свинина": "Свинина",
            "бурый рис": "Рис", "пропаренный рис": "Рис", "рис вареный": "Рис",
            "чечевица красная": "Чечевица", "йогурт греческий": "Йогурт натуральный",
            "куриный окорочок": "Куриное филе", "моцарелла": "Сыр", "фета": "Сыр",
            "брынза": "Сыр", "творожный сыр": "Сыр", "сыр с белой плесенью": "Сыр",
            "ржаная мука": "Мука", "рисовая мука": "Мука"
        ]
        return Dictionary(uniqueKeysWithValues: pairs.map { (ProductNames.normalized($0.key), $0.value) })
    }()
    /// Grams of the cooked food one gram of the dry pack makes, for cooked
    /// products priced from their dry pack. Rice: USDA FoodData Central gives
    /// about 365 kcal per 100 g raw and 130 cooked, so 1 g dry makes about 2.8 g.
    /// Without it 280 g of cooked rice was billed as 280 g of dry rice.
    private static let cookedYield: [String: Double] = [ProductNames.normalized("рис вареный"): 2.8]

    static func price(for name: String, prices: [IngredientPrice]) -> IngredientPrice? {
        price(for: name) { key in
            prices.filter { $0.id == key }.max { $0.updatedAt < $1.updatedAt }
        }
    }
    private static func price(for name: String, lookup: (String) -> IngredientPrice?) -> IngredientPrice? {
        func match(_ name: String) -> IngredientPrice? {
            lookup(ProductNames.canonical(name)).flatMap { $0.deletedAt == nil && $0.isValid ? $0 : nil }
        }
        if let direct = match(name) { return direct }
        let key = ProductNames.normalized(name)
        if let alias = priceAliases[key] { return match(alias) }
        return nil
    }
    static func price(forProductRef ref: String, prices: [IngredientPrice]) -> IngredientPrice? {
        let key = "label:\(ref)"
        return prices.filter { $0.id == key }.max { $0.updatedAt < $1.updatedAt }
            .flatMap { $0.deletedAt == nil && $0.isValid ? $0 : nil }
    }
    /// A reference milk card is generic milk, so without its own price it costs
    /// what the family's milk costs. Branded label products never borrow a price.
    private static func genericMilk(for source: Ingredient) -> Ingredient? {
        guard source.productRef?.hasPrefix("ref.milk.") == true else { return nil }
        return Ingredient(name: "Молоко", amount: source.amount, unit: source.unit, category: source.category)
    }
    static func ingredient(_ source: Ingredient, prices: [IngredientPrice], multiplier: Double = 1) -> IngredientCost? {
        if let ref = source.productRef, !ref.isEmpty {
            if let own = price(forProductRef: ref, prices: prices) { return ingredient(source, price: own, multiplier: multiplier) }
            return genericMilk(for: source).flatMap { ingredient($0, prices: prices, multiplier: multiplier) }
        }
        return ingredient(source, price: price(for: source.name, prices: prices), multiplier: multiplier)
    }
    static func ingredient(_ source: Ingredient, priceIndex: PriceIndex, multiplier: Double = 1) -> IngredientCost? {
        if let cost = ingredient(source, price: priceIndex.price(for: source), multiplier: multiplier) { return cost }
        return genericMilk(for: source).flatMap { ingredient($0, price: priceIndex.price(for: $0), multiplier: multiplier) }
    }
    private static func ingredient(_ source: Ingredient, price: IngredientPrice?, multiplier: Double) -> IngredientCost? {
        guard multiplier.isFinite, multiplier > 0, let price else { return nil }
        let food = pricingMeasure(source)
        let pack = pricingMeasure(Ingredient(name: source.name, amount: price.packageQuantity,
                                                            unit: price.packageUnit, category: source.category))
        guard let used = food.amount, used.isFinite, used > 0,
              let paid = pack.amount, paid.isFinite, paid > 0 else { return nil }
        var ratio: Double
        var approximate = food.aiEstimated == true || pack.aiEstimated == true || price.reference != nil ||
            (source.productRef == nil && ProductNames.canonical(price.productName) != ProductNames.canonical(source.name))
        var wholePacksNeeded: Int? = nil
        var wholePacksCost: Double? = nil
        if food.unit == pack.unit {
            ratio = used / paid
            let needed = used * multiplier
            let packs = max(1, Int(ceil(needed / paid - 1e-9)))
            wholePacksNeeded = packs
            wholePacksCost = Double(packs) * price.packagePrice
        }
        else if source.productRef == nil,
                let usedGrams = pricedGrams(food, name: source.name),
                let paidGrams = pricedGrams(pack, name: source.name), paidGrams > 0 {
            ratio = usedGrams / paidGrams
            approximate = approximate || ProductNames.canonical(source.name) != ProductNames.canonical("Вода")
            let packs = max(1, Int(ceil((usedGrams * multiplier) / paidGrams - 1e-9)))
            wholePacksNeeded = packs
            wholePacksCost = Double(packs) * price.packagePrice
        }
        else { return nil }
        if source.productRef == nil,
           ProductNames.canonical(price.productName) != ProductNames.canonical(source.name),
           let yield = cookedYield[ProductNames.normalized(source.name)] {
            ratio /= yield
        }
        let total = price.packagePrice * ratio * multiplier
        let maximum = total * max(1, (food.amountMax ?? used) / used)
        guard total.isFinite, maximum.isFinite else { return nil }
        return IngredientCost(amount: total, maximum: maximum, currency: price.currency, approximate: approximate,
                              wholePacksNeeded: wholePacksNeeded, wholePacksCost: wholePacksCost,
                              packageQuantity: price.packageQuantity, packageUnit: price.packageUnit)
    }
    static func recipe(_ recipe: Recipe, prices: [IngredientPrice], servings: Double = 1) -> RecipeCost {
        self.recipe(recipe, priceIndex: PriceIndex(prices), servings: servings)
    }
    static func recipe(_ recipe: Recipe, priceIndex: PriceIndex, servings: Double = 1) -> RecipeCost {
        var result = RecipeCost()
        guard servings.isFinite, servings > 0, recipe.baseServings > 0 else { return result }
        for ingredient in recipe.ingredients where ingredient.productRef != LabelProductCatalog.drinkingWaterID {
            if let cost = self.ingredient(ingredient, priceIndex: priceIndex, multiplier: servings / recipe.baseServings) {
                result.totals[cost.currency, default: 0] += cost.amount
                result.maximums[cost.currency, default: 0] += cost.maximum
                result.approximate = result.approximate || cost.approximate
            } else { result.missingNames.append(ingredient.name) }
        }
        result.missingNames = Array(Set(result.missingNames)).sorted()
        return result
    }
    static func money(_ value: Double, currency: String) -> String {
        value.formatted(.currency(code: currency).locale(Locale(identifier: L10n.languageCode)))
    }
    static func merge(_ first: [IngredientPrice], _ second: [IngredientPrice]) -> [IngredientPrice] {
        var entries: [String: IngredientPrice] = [:]
        for price in first + second {
            if entries[price.id].map({ current in
                current.updatedAt < price.updatedAt ||
                    (current.updatedAt == price.updatedAt && (current.deletedAt == nil || price.deletedAt != nil))
            }) ?? true { entries[price.id] = price }
        }
        return entries.values.sorted { $0.id < $1.id }
    }
}

extension LadStore {
    var personalIngredientPrices: [IngredientPrice] { state.ingredientPrices ?? [] }
    var shelfPrices: [IngredientPrice] {
        guard referencePriceCountry == "IL" else {
            return LiveShelfPrices.applying(liveShelf[referencePriceCountry], to: ShelfPrices.records(country: referencePriceCountry))
        }
        guard let snapshot = shelfFileSnapshot else { return ShelfPrices.records(country: "IL") }
        return ShelfPrices.applying(snapshot.quotes)
    }
    var ingredientPrices: [IngredientPrice] {
        referencePriceCatalog.effectivePrices(personal: personalIngredientPrices, country: referencePriceCountry, shelf: shelfPrices)
    }
    func setIngredientPrice(_ price: IngredientPrice) {
        guard price.isValid else { return }
        var next = state
        var updated = price
        updated.reference = nil
        updated.updatedAt = now
        next.ingredientPrices = FoodCost.merge(personalIngredientPrices, [updated])
        state = next
    }
    func removeIngredientPrice(_ name: String) {
        guard var price = FoodCost.price(for: name, prices: personalIngredientPrices) else { return }
        price.updatedAt = now
        price.deletedAt = now
        var next = state
        next.ingredientPrices = FoodCost.merge(personalIngredientPrices, [price])
        state = next
    }
}
