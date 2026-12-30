import Foundation

struct LocalizedText: Codable, Equatable, Hashable {
    var ru: String
    var en: String
    var uk: String
    var he: String

    var localized: String {
        localized(in: L10n.languageCode)
    }

    func localized(in language: String) -> String {
        switch language {
        case "en": return en
        case "uk": return uk
        case "he": return he
        default: return ru
        }
    }

    static func uniform(_ text: String) -> LocalizedText {
        LocalizedText(ru: text, en: text, uk: text, he: text)
    }
}

enum LabelNutritionBasis: String, Codable, CaseIterable {
    /// Product as sold in its package (dry powder, bottled milk, etc.).
    case asSold
    /// Prepared drink/meal whose label values already include added milk or liquid.
    /// Must NEVER be used as a dry editable ingredient combined with liquid again.
    case asPrepared
}

enum LabelAllergenStatus: String, Codable, CaseIterable {
    case declared
    case unknown
}

struct LabelNutrientRecord: Codable, Equatable, Hashable {
    var amount: Double
    var unit: String
    var note: String? = nil

    var isValid: Bool {
        amount.isFinite && amount >= 0 && !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct LabelPreparedReference: Codable, Equatable, Hashable {
    var description: LocalizedText
    var kcal: Double? = nil
    var protein: Double? = nil
}

struct LabelProductSource: Codable, Equatable, Hashable {
    var publisher: String
    var url: String? = nil
    var checkedDate: String
    var isUserEdited: Bool = false

    init(publisher: String, url: String? = nil, checkedDate: String, isUserEdited: Bool = false) {
        self.publisher = publisher
        self.url = url
        self.checkedDate = checkedDate
        self.isUserEdited = isUserEdited
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        publisher = try c.decode(String.self, forKey: .publisher)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        checkedDate = try c.decode(String.self, forKey: .checkedDate)
        isUserEdited = try c.decodeIfPresent(Bool.self, forKey: .isUserEdited) ?? false
    }

    var link: URL? {
        guard let url, let parsed = URL(string: url), parsed.scheme == "https" else { return nil }
        return parsed
    }
}

/// Verified or user-edited packaged product card with explicit market, SKU,
/// label revision, nutrition basis (`asSold` vs `asPrepared`), package size,
/// and strict separation of unknown (`nil`) vs confirmed zero (`0`).
struct LabelProduct: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var packID: String? = nil
    var brand: String
    var line: String
    /// Package title preserved from the label (language-independent identity).
    var packageTitle: String
    var flavorTitle: LocalizedText
    /// Market code ("IL", "GB", "US", "GLOBAL", etc.), never inferred from phone language.
    var marketCode: String
    var sku: String? = nil
    var barcode: String? = nil
    var labelRevision: String
    /// "powder", "liquid", or "food".
    var role: String
    var nutritionBasis: LabelNutritionBasis
    var basisQuantity: Double
    var basisUnit: String
    /// Optional energy per `basisQuantity`; `nil` means unknown, `0` means confirmed zero.
    var kcalPerBasis: Double? = nil
    /// Missing key means unknown; explicit `0` means confirmed zero on the label.
    var nutrientsPerBasis: [String: LabelNutrientRecord] = [:]
    var packageQuantity: Double? = nil
    var packageUnit: String? = nil
    var servingQuantity: Double? = nil
    var servingUnit: String? = nil
    var servingMeasureLabel: LocalizedText? = nil
    var allergens: [String] = []
    var allergenStatus: LabelAllergenStatus = .unknown
    var traceNote: LocalizedText? = nil
    var preparedReferences: [LabelPreparedReference]? = nil
    var category: String = "Коктейли и смеси"
    var source: LabelProductSource
    var isLocalOverride: Bool = false
    var parentProductID: String? = nil

    init(id: String, packID: String? = nil, brand: String, line: String, packageTitle: String,
         flavorTitle: LocalizedText, marketCode: String, sku: String? = nil, barcode: String? = nil,
         labelRevision: String, role: String, nutritionBasis: LabelNutritionBasis,
         basisQuantity: Double, basisUnit: String, kcalPerBasis: Double? = nil,
         nutrientsPerBasis: [String: LabelNutrientRecord] = [:],
         packageQuantity: Double? = nil, packageUnit: String? = nil,
         servingQuantity: Double? = nil, servingUnit: String? = nil,
         servingMeasureLabel: LocalizedText? = nil, allergens: [String] = [],
         allergenStatus: LabelAllergenStatus = .unknown, traceNote: LocalizedText? = nil,
         preparedReferences: [LabelPreparedReference]? = nil, category: String = "Коктейли и смеси",
         source: LabelProductSource, isLocalOverride: Bool = false, parentProductID: String? = nil) {
        self.id = id
        self.packID = packID
        self.brand = brand
        self.line = line
        self.packageTitle = packageTitle
        self.flavorTitle = flavorTitle
        self.marketCode = marketCode
        self.sku = sku
        self.barcode = barcode
        self.labelRevision = labelRevision
        self.role = role
        self.nutritionBasis = nutritionBasis
        self.basisQuantity = basisQuantity
        self.basisUnit = basisUnit
        self.kcalPerBasis = kcalPerBasis
        self.nutrientsPerBasis = nutrientsPerBasis
        self.packageQuantity = packageQuantity
        self.packageUnit = packageUnit
        self.servingQuantity = servingQuantity
        self.servingUnit = servingUnit
        self.servingMeasureLabel = servingMeasureLabel
        self.allergens = allergens
        self.allergenStatus = allergenStatus
        self.traceNote = traceNote
        self.preparedReferences = preparedReferences
        self.category = category
        self.source = source
        self.isLocalOverride = isLocalOverride
        self.parentProductID = parentProductID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        packID = try c.decodeIfPresent(String.self, forKey: .packID)
        brand = try c.decode(String.self, forKey: .brand)
        line = try c.decode(String.self, forKey: .line)
        packageTitle = try c.decode(String.self, forKey: .packageTitle)
        flavorTitle = try c.decode(LocalizedText.self, forKey: .flavorTitle)
        marketCode = try c.decode(String.self, forKey: .marketCode)
        sku = try c.decodeIfPresent(String.self, forKey: .sku)
        barcode = try c.decodeIfPresent(String.self, forKey: .barcode)
        labelRevision = try c.decode(String.self, forKey: .labelRevision)
        role = try c.decode(String.self, forKey: .role)
        nutritionBasis = try c.decode(LabelNutritionBasis.self, forKey: .nutritionBasis)
        basisQuantity = try c.decode(Double.self, forKey: .basisQuantity)
        basisUnit = try c.decode(String.self, forKey: .basisUnit)
        kcalPerBasis = try c.decodeIfPresent(Double.self, forKey: .kcalPerBasis)
        nutrientsPerBasis = try c.decodeIfPresent([String: LabelNutrientRecord].self, forKey: .nutrientsPerBasis) ?? [:]
        packageQuantity = try c.decodeIfPresent(Double.self, forKey: .packageQuantity)
        packageUnit = try c.decodeIfPresent(String.self, forKey: .packageUnit)
        servingQuantity = try c.decodeIfPresent(Double.self, forKey: .servingQuantity)
        servingUnit = try c.decodeIfPresent(String.self, forKey: .servingUnit)
        servingMeasureLabel = try c.decodeIfPresent(LocalizedText.self, forKey: .servingMeasureLabel)
        allergens = try c.decodeIfPresent([String].self, forKey: .allergens) ?? []
        allergenStatus = try c.decodeIfPresent(LabelAllergenStatus.self, forKey: .allergenStatus) ?? .unknown
        traceNote = try c.decodeIfPresent(LocalizedText.self, forKey: .traceNote)
        preparedReferences = try c.decodeIfPresent([LabelPreparedReference].self, forKey: .preparedReferences)
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Коктейли и смеси"
        source = try c.decode(LabelProductSource.self, forKey: .source)
        isLocalOverride = try c.decodeIfPresent(Bool.self, forKey: .isLocalOverride) ?? false
        parentProductID = try c.decodeIfPresent(String.self, forKey: .parentProductID)
    }

    static let supportedMarkets = ["IL", "GB", "US"]

    /// Stable cross-language key for pantry, shopping, and price matching.
    /// Keeps different markets, flavors, and formulations strictly separate.
    var productKey: String { "label:\(id)" }

    /// Only `asSold` products may enter an editable multi-component recipe.
    /// `asPrepared` aggregates already include liquid and must not be mixed with milk again.
    var isUsableAsEditableIngredient: Bool {
        nutritionBasis == .asSold && basisQuantity.isFinite && basisQuantity > 0 &&
            ["г", "мл"].contains(Self.canonicalUnit(basisUnit))
    }

    var isWater: Bool {
        role == "liquid" && ProductNames.normalized(line) == "water"
    }

    var countsAsLiquid: Bool {
        role == "liquid" && Self.canonicalUnit(basisUnit) == "мл"
    }

    var isReferenceLiquid: Bool {
        packID == "reference-liquids" || (role == "liquid" && marketCode == "GLOBAL")
    }

    var isValid: Bool {
        !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !packageTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !marketCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !labelRevision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        basisQuantity.isFinite && basisQuantity > 0 &&
        !basisUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (kcalPerBasis.map { $0.isFinite && $0 >= 0 } ?? true) &&
        (packageQuantity.map { $0.isFinite && $0 > 0 } ?? true) &&
        (servingQuantity.map { $0.isFinite && $0 > 0 } ?? true) &&
        nutrientsPerBasis.values.allSatisfy(\.isValid)
    }

    /// Pack price split by the label serving. `nil` when the units cannot be compared.
    func pricePerServing(_ price: IngredientPrice) -> Double? {
        guard let serving = servingQuantity, serving > 0, price.packageQuantity > 0, servingUnit == price.packageUnit else { return nil }
        return price.packagePrice * serving / price.packageQuantity
    }

    func displayTitle(includeMarket: Bool = true) -> String {
        if isReferenceLiquid {
            return flavorTitle.localized
        }
        let flavor = flavorTitle.localized
        let showLocalizedFlavor = !flavor.isEmpty &&
            packageTitle.localizedCaseInsensitiveContains(flavor) == false
        var base = showLocalizedFlavor ? "\(packageTitle) (\(flavor))" : packageTitle
        if includeMarket && marketCode != "GLOBAL" {
            base += " · \(Self.marketBadge(marketCode))"
        }
        return base
    }

    static func marketBadge(_ code: String) -> String {
        switch code {
        case "IL": return "IL"
        case "GB": return "UK/EU"
        case "US": return "US"
        default: return code
        }
    }

    static func marketDisplayName(_ code: String) -> String {
        switch code {
        case "IL": return L10n.text("Израиль (IL)")
        case "GB": return L10n.text("Великобритания и ЕС (UK/EU)")
        case "US": return L10n.text("США (US)")
        default: return code
        }
    }

    static func canonicalUnit(_ raw: String) -> String {
        switch ProductNames.normalized(raw) {
        case "г", "гр", "гр.", "g", "gram", "grams": return "г"
        case "кг", "kg": return "кг"
        case "мл", "ml": return "мл"
        case "л", "l", "liter", "litre": return "л"
        case "мерка", "ложка", "порция", "scoop", "serving": return "мерка"
        default: return ProductNames.normalized(raw)
        }
    }

    /// Converts an ingredient amount into this product's `basisUnit` strictly
    /// within the same physical dimension. Never equates `g` and `ml` for powders,
    /// and converts scoops only when the product declares an exact serving mass/volume.
    func quantityInBasisUnit(amount: Double, unit: String) -> Double? {
        guard amount.isFinite, amount > 0 else { return nil }
        let target = Self.canonicalUnit(basisUnit)
        let source = Self.canonicalUnit(unit)
        if source == target { return amount }
        if target == "г" && source == "кг" { return amount * 1000 }
        if target == "мл" && source == "л" { return amount * 1000 }
        if source == "мерка",
           let serving = servingQuantity, serving > 0,
           let servingUnit, Self.canonicalUnit(servingUnit) == target {
            return amount * serving
        }
        return nil
    }

    /// Creates a standalone diary food for a fixed prepared product or a single measured
    /// serving (never defaults to an entire canister!).
    func standaloneDiaryFood(quantity: Double? = nil, unit: String? = nil) -> DiaryFood? {
        let usedAmount = quantity ?? servingQuantity ?? basisQuantity
        let usedUnit = unit ?? servingUnit ?? basisUnit
        guard let inBasis = quantityInBasisUnit(amount: usedAmount, unit: usedUnit), basisQuantity > 0 else { return nil }
        let scale = inBasis / basisQuantity
        let kcal = kcalPerBasis.map { $0 * scale }
        var nutrients: [String: NutrientValue] = [:]
        for (key, rec) in nutrientsPerBasis {
            if let normalized = LabelCompositionResolver.normalizedNutrient(key: key, record: rec) {
                nutrients[key] = NutrientValue(amount: normalized.amount * scale,
                                               unit: normalized.unit,
                                               source: "\(brand) · \(labelRevision)",
                                               coverage: 1)
            }
        }
        var food = DiaryFood(title: displayTitle(includeMarket: true), servings: 1, kcal: kcal, nutrients: nutrients)
        if Self.canonicalUnit(usedUnit) == "г" {
            food.actualWeightGrams = inBasis
        }
        food.components = [DiaryFoodComponent(name: packageTitle, productRef: id, productRevision: labelRevision,
                                              marketCode: marketCode, amount: usedAmount, unit: usedUnit)]
        food.isFixedPortion = true
        if countsAsLiquid { food.liquidMillilitresPerServing = inBasis }
        return food
    }

    /// Creates a local user-edited revision without mutating the bundled product.
    func makeLocalRevision(kcal: Double?, nutrients: [String: LabelNutrientRecord],
                           packageQuantity: Double?, servingQuantity: Double?,
                           allergens: [String], allergenStatus: LabelAllergenStatus,
                           revisionTag: String? = nil) -> LabelProduct {
        var copy = self
        copy.id = isLocalOverride ? id : "\(id).local.\(UUID().uuidString.prefix(8).lowercased())"
        copy.parentProductID = parentProductID ?? id
        copy.isLocalOverride = true
        copy.kcalPerBasis = kcal
        copy.nutrientsPerBasis = nutrients
        copy.packageQuantity = packageQuantity
        copy.servingQuantity = servingQuantity
        copy.allergens = allergens
        copy.allergenStatus = allergenStatus
        let stamp = ISO8601DateFormatter.string(from: .now, timeZone: .current, formatOptions: [.withFullDate])
        copy.labelRevision = revisionTag ?? "local-\(stamp)"
        copy.source = LabelProductSource(publisher: L10n.text("Ваша этикетка"), url: source.url,
                                         checkedDate: stamp, isUserEdited: true)
        return copy
    }

    /// Adapter from `StoreProduct` into a reusable `LabelProduct`.
    /// Never turns a full package into a serving size; keeps serving optional until chosen.
    static func fromStoreProduct(_ product: StoreProduct, marketCode: String, basisUnit: String = "г", role: String = "food") -> LabelProduct {
        let unit = canonicalUnit(basisUnit) == "мл" ? "мл" : "г"
        var nutrients: [String: LabelNutrientRecord] = [:]
        if let v = product.protein100 { nutrients["protein"] = LabelNutrientRecord(amount: v, unit: "г") }
        if let v = product.fat100 { nutrients["fat"] = LabelNutrientRecord(amount: v, unit: "г") }
        if let v = product.carbs100 { nutrients["carbohydrate"] = LabelNutrientRecord(amount: v, unit: "г") }
        let stamp = ISO8601DateFormatter.string(from: .now, timeZone: .current, formatOptions: [.withFullDate])
        let cleanTitle = product.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return LabelProduct(
            id: "store.\(UUID().uuidString.prefix(10).lowercased())",
            packID: nil,
            brand: product.brand?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? product.brand! : product.source,
            line: cleanTitle,
            packageTitle: cleanTitle,
            flavorTitle: .uniform(cleanTitle),
            marketCode: marketCode,
            sku: nil,
            barcode: product.barcode,
            labelRevision: "store-\(stamp)",
            role: role,
            nutritionBasis: .asSold,
            basisQuantity: 100,
            basisUnit: unit,
            kcalPerBasis: product.kcal100,
            nutrientsPerBasis: nutrients,
            packageQuantity: product.grams,
            packageUnit: product.grams != nil ? unit : nil,
            servingQuantity: nil,
            servingUnit: unit,
            allergens: [],
            allergenStatus: .unknown,
            category: role == "liquid" ? "Молочные продукты" : "Коктейли и смеси",
            source: LabelProductSource(publisher: product.source, url: nil, checkedDate: stamp, isUserEdited: true),
            isLocalOverride: true
        )
    }
}

struct LabelProductPackPayload: Codable, Equatable {
    var schemaVersion: Int
    var minAppVersion: String? = nil
    var packID: String
    var packVersion: Int
    var checkedDate: String
    var products: [LabelProduct]

    static let currentSchemaVersion = 1

    /// Atomic validation: either every required card in the payload is valid,
    /// or the payload is rejected as a whole so half-broken cards never install.
    func validated(appVersion: String = LabelProductCatalog.appVersion) -> [LabelProduct]? {
        guard schemaVersion <= Self.currentSchemaVersion else { return nil }
        if let minAppVersion, Self.compareVersions(appVersion, minAppVersion) == .orderedAscending {
            return nil
        }
        guard !products.isEmpty,
              Set(products.map(\.id)).count == products.count,
              products.allSatisfy(\.isValid) else { return nil }
        return products
    }

    static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for index in 0..<count {
            let av = index < a.count ? a[index] : 0
            let bv = index < b.count ? b[index] : 0
            if av < bv { return .orderedAscending }
            if av > bv { return .orderedDescending }
        }
        return .orderedSame
    }
}

enum LabelProductCatalog {
    static let herbalifePackID = "herbalife-shakes"
    static let referenceLiquidsPackID = "reference-liquids"
    /// Tap water in a shake is not a shopping expense.
    static let drinkingWaterID = "ref.water.drinking.v1"

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.8"
    }

    static let bundled: [LabelProduct] = {
        guard let url = Bundle.main.url(forResource: "label-products", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(LabelProductPackPayload.self, from: data),
              let valid = payload.validated() else { return [] }
        return valid
    }()

    static func defaultMarket(forPriceCountry country: String) -> String {
        switch country {
        case "IL": return "IL"
        case "US": return "US"
        default: return "GB"
        }
    }

    static func index(bundled: [LabelProduct] = bundled,
                      packProducts: [LabelProduct] = [],
                      localProducts: [LabelProduct] = [],
                      snapshots: [String: LabelProduct] = [:]) -> [String: LabelProduct] {
        // Order of precedence: snapshots (fallback for removed packs) < bundled < pack updates < local user edits.
        var map = snapshots
        for product in bundled where product.isValid { map[product.id] = product }
        for product in packProducts where product.isValid { map[product.id] = product }
        for product in localProducts where product.isValid { map[product.id] = product }
        return map
    }
}

/// Snapshot of one concrete ingredient + label revision stored inside `DiaryFood`
/// so historical food logs remain auditable even after pack updates or edits.
struct DiaryFoodComponent: Codable, Equatable, Hashable, Identifiable {
    var id: String { "\(productRef ?? name)|\(amount)|\(unit)" }
    var name: String
    var productRef: String? = nil
    var productRevision: String? = nil
    var marketCode: String? = nil
    var amount: Double
    var unit: String
}

/// Unified composition evaluation for label-based and mixed recipes.
/// Keeps fractional precision until UI display formatting, separates unknown (`nil`)
/// from confirmed zero (`0`), rejects `asPrepared` products as editable dry components,
/// and tracks liquid volume separately from final prepared yield.
struct LabelCompositionResult {
    var exactKcalPerServing: Double?
    var knownKcalPerServing: Double
    var energyIncomplete: Bool
    var nutrientsPerServing: [String: NutrientValue]
    var incompleteNutrientKeys: Set<String>
    var unresolvedIngredientNames: [String]
    var rejectedPreparedProductIDs: [String]
    var liquidMillilitresPerServing: Double?
    var liquidIncomplete: Bool
    var allergens: [String]
    var allergensVerified: Bool
    var usesApproximateReference: Bool
    var componentSnapshots: [DiaryFoodComponent]
    var provenanceSummary: String?

    var roundedKcalPerServing: Int? {
        exactKcalPerServing.map { Int($0.rounded()) }
    }

    /// Energy per 100 ml of finished drink is ONLY computable when the user
    /// explicitly supplied a measured final output volume (`outputVolumeMl`).
    func kcalPer100MlPrepared(outputVolumeMl: Double?) -> Double? {
        guard let exactKcalPerServing, let outputVolumeMl, outputVolumeMl.isFinite, outputVolumeMl > 0 else { return nil }
        return exactKcalPerServing * 100 / outputVolumeMl
    }

    /// Energy per 100 g of finished drink is ONLY computable when the user
    /// explicitly supplied a measured final output mass (`outputWeightGrams`).
    func kcalPer100GramsPrepared(outputWeightGrams: Double?) -> Double? {
        guard let exactKcalPerServing, let outputWeightGrams, outputWeightGrams.isFinite, outputWeightGrams > 0 else { return nil }
        return exactKcalPerServing * 100 / outputWeightGrams
    }
}

enum LabelCompositionResolver {
    /// Normalizes a label nutrient record to Lad's canonical unit for `key`.
    /// Never converts `% DV` / `% RI` into absolute amounts.
    static func normalizedNutrient(key: String, record: LabelNutrientRecord) -> (amount: Double, unit: String)? {
        guard record.isValid else { return nil }
        let targetUnit = NutrientNorms.units[key] ?? (key == "sodium" ? "мг" : nil)
        guard let targetUnit else { return nil }
        let rawUnit = ProductNames.normalized(record.unit)
        // Reject percentage units explicitly.
        if rawUnit.contains("%") || rawUnit.contains("dv") || rawUnit.contains("ri") || rawUnit.contains("nrv") {
            return nil
        }
        let sourceCanonical: String
        switch rawUnit {
        case "г", "g", "gr", "gram", "grams": sourceCanonical = "г"
        case "мг", "mg": sourceCanonical = "мг"
        case "мкг", "mcg", "µg", "μg", "ug": sourceCanonical = "мкг"
        default: return nil
        }
        if sourceCanonical == targetUnit {
            return (record.amount, targetUnit)
        }
        // Strict metric mass unit conversions only.
        switch (sourceCanonical, targetUnit) {
        case ("г", "мг"): return (record.amount * 1000, targetUnit)
        case ("мг", "г"): return (record.amount / 1000, targetUnit)
        case ("мг", "мкг"): return (record.amount * 1000, targetUnit)
        case ("мкг", "мг"): return (record.amount / 1000, targetUnit)
        default: return nil
        }
    }

    static func evaluate(ingredients: [Ingredient],
                         baseServings: Double,
                         products: [String: LabelProduct],
                         edibleYield: [String: Double] = [:]) -> LabelCompositionResult {
        let servings = max(1e-6, baseServings.isFinite && baseServings > 0 ? baseServings : 1)
        var batchKcal = 0.0
        var energyIncomplete = false
        var unresolved: [String] = []
        var rejectedPrepared: [String] = []
        var liquidBatchMl = 0.0
        var hasLiquidComponent = false
        var liquidIncomplete = false
        var allergenSet = Set<String>()
        var allAllergensDeclared = true
        var usesApproximate = false
        var snapshots: [DiaryFoodComponent] = []
        var provenanceParts: [String] = []

        // Per-component nutrient maps for strict per-component completeness checking.
        struct ComponentNutrients {
            let isWater: Bool
            let isSubstantialLabelProduct: Bool
            let source: String
            let values: [String: (amount: Double, unit: String)]
        }
        var componentNutrients: [ComponentNutrients] = []

        for ingredient in ingredients {
            if let ref = ingredient.productRef {
                guard let product = products[ref], product.isValid else {
                    unresolved.append(ingredient.name)
                    energyIncomplete = true
                    allAllergensDeclared = false
                    componentNutrients.append(ComponentNutrients(isWater: false, isSubstantialLabelProduct: true, source: "", values: [:]))
                    continue
                }
                guard product.isUsableAsEditableIngredient else {
                    rejectedPrepared.append(product.id)
                    unresolved.append(ingredient.name)
                    energyIncomplete = true
                    allAllergensDeclared = false
                    componentNutrients.append(ComponentNutrients(isWater: false, isSubstantialLabelProduct: true, source: "", values: [:]))
                    continue
                }
                guard let amount = ingredient.amount, amount > 0,
                      let inBasis = product.quantityInBasisUnit(amount: amount, unit: ingredient.unit) else {
                    unresolved.append(ingredient.name)
                    energyIncomplete = true
                    if product.countsAsLiquid { liquidIncomplete = true }
                    componentNutrients.append(ComponentNutrients(isWater: product.isWater, isSubstantialLabelProduct: !product.isWater, source: "", values: [:]))
                    continue
                }
                let scale = inBasis / product.basisQuantity
                if let kcal = product.kcalPerBasis {
                    batchKcal += kcal * scale
                } else {
                    energyIncomplete = true
                }
                if product.countsAsLiquid {
                    hasLiquidComponent = true
                    liquidBatchMl += inBasis
                }
                if product.isReferenceLiquid && !product.isLocalOverride && !product.isWater {
                    usesApproximate = true
                }
                allergenSet.formUnion(product.allergens)
                if product.allergenStatus != .declared {
                    allAllergensDeclared = false
                }
                snapshots.append(DiaryFoodComponent(name: product.packageTitle, productRef: product.id,
                                                    productRevision: ingredient.productRevision ?? product.labelRevision,
                                                    marketCode: product.marketCode, amount: amount, unit: ingredient.unit))
                if !product.isReferenceLiquid {
                    let skuText = product.sku.map { "SKU \($0)" } ?? product.labelRevision
                    provenanceParts.append("\(product.brand) \(product.marketCode) · \(skuText) · \(product.labelRevision)")
                }
                var values: [String: (amount: Double, unit: String)] = [:]
                for key in NutrientEstimator.calculationOrder {
                    if let rec = product.nutrientsPerBasis[key],
                       let norm = normalizedNutrient(key: key, record: rec) {
                        values[key] = (norm.amount * scale, norm.unit)
                    }
                }
                componentNutrients.append(ComponentNutrients(
                    isWater: product.isWater,
                    isSubstantialLabelProduct: !product.isWater,
                    source: "\(product.brand) \(product.marketCode) · \(product.labelRevision)",
                    values: values
                ))
            } else {
                // Ordinary non-label ingredient (e.g., fresh banana or drinking water added to a shake).
                let normalized = IngredientMeasures.normalized(ingredient)
                let canonicalName = ProductNames.canonical(normalized.name)
                let isPlainWater = canonicalName == ProductNames.canonical("Вода")
                if let amount = normalized.amount, amount > 0 {
                    snapshots.append(DiaryFoodComponent(name: normalized.name, productRef: nil, productRevision: nil,
                                                        marketCode: nil, amount: amount, unit: normalized.unit))
                }
                if isPlainWater {
                    if let amount = normalized.amount, amount > 0, LabelProduct.canonicalUnit(normalized.unit) == "мл" {
                        hasLiquidComponent = true
                        liquidBatchMl += amount
                    } else {
                        liquidIncomplete = true
                    }
                    componentNutrients.append(ComponentNutrients(isWater: true, isSubstantialLabelProduct: false, source: "Вода", values: [:]))
                    continue
                }
                usesApproximate = true
                allergenSet.formUnion(IngredientAllergens.inferred(from: [normalized]))
                if IngredientAllergens.containsUnspecifiedComposition([normalized]) {
                    allAllergensDeclared = false
                }
                guard let amount = normalized.amount, amount > 0,
                      let grams = EnergyEstimator.estimatedGrams(for: normalized) else {
                    unresolved.append(ingredient.name)
                    energyIncomplete = true
                    componentNutrients.append(ComponentNutrients(isWater: false, isSubstantialLabelProduct: false, source: "", values: [:]))
                    continue
                }
                let yield = edibleYield[normalized.name] ?? 1
                if let density = EnergyEstimator.energyDensity(for: normalized.name) {
                    batchKcal += grams * yield * density / 100
                } else {
                    unresolved.append(ingredient.name)
                    energyIncomplete = true
                }
                let usda = NutrientEstimator.ingredientComposition(name: normalized.name)
                var values: [String: (amount: Double, unit: String)] = [:]
                for (key, val) in usda {
                    values[key] = (val.amount * grams * yield / 100, val.unit)
                }
                componentNutrients.append(ComponentNutrients(
                    isWater: false,
                    isSubstantialLabelProduct: false,
                    source: "USDA FoodData Central",
                    values: values
                ))
            }
        }

        // Assemble nutrients with strict per-component completeness (Section 3.5 & 6.7).
        // Water never supplies micronutrients and never turns unknown values into zeros.
        let nonWater = componentNutrients.filter { !$0.isWater }
        var nutrients: [String: NutrientValue] = [:]
        var incompleteKeys = Set<String>()

        for key in NutrientEstimator.calculationOrder {
            guard !nonWater.isEmpty else { continue }
            var total = 0.0
            var unit: String? = nil
            var knownCount = 0
            var missingSubstantial = false
            var sources: [String] = []
            for comp in nonWater {
                if let item = comp.values[key] {
                    total += item.amount
                    unit = unit ?? item.unit
                    knownCount += 1
                    if !comp.source.isEmpty && !sources.contains(comp.source) {
                        sources.append(comp.source)
                    }
                } else {
                    if comp.isSubstantialLabelProduct { missingSubstantial = true }
                }
            }
            guard knownCount > 0, let finalUnit = unit else {
                // Unknown across all non-water components: leave nil (never emit 0!).
                incompleteKeys.insert(key)
                continue
            }
            let allKnown = knownCount == nonWater.count && unresolved.isEmpty
            let coverage: Double
            if allKnown {
                coverage = 1.0
            } else {
                incompleteKeys.insert(key)
                let ratio = Double(knownCount) / Double(nonWater.count)
                // If any substantial label component lacks this nutrient, cap coverage
                // strictly below 0.75 so stats never report "norm met" on partial data.
                coverage = missingSubstantial ? min(0.5, ratio) : min(0.74, ratio)
            }
            nutrients[key] = NutrientValue(
                amount: total / servings,
                unit: finalUnit,
                source: sources.joined(separator: " + "),
                coverage: coverage
            )
        }

        let exactKcal: Double? = (!energyIncomplete && !ingredients.isEmpty && rejectedPrepared.isEmpty)
            ? (batchKcal / servings) : nil
        let liquidPerServing: Double? = (hasLiquidComponent && !liquidIncomplete) ? (liquidBatchMl / servings) : nil

        return LabelCompositionResult(
            exactKcalPerServing: exactKcal,
            knownKcalPerServing: batchKcal / servings,
            energyIncomplete: energyIncomplete || !rejectedPrepared.isEmpty || ingredients.isEmpty,
            nutrientsPerServing: nutrients,
            incompleteNutrientKeys: incompleteKeys,
            unresolvedIngredientNames: unresolved,
            rejectedPreparedProductIDs: rejectedPrepared,
            liquidMillilitresPerServing: liquidPerServing,
            liquidIncomplete: liquidIncomplete,
            allergens: allergenSet.sorted(),
            allergensVerified: allAllergensDeclared && unresolved.isEmpty,
            usesApproximateReference: usesApproximate,
            componentSnapshots: snapshots,
            provenanceSummary: provenanceParts.isEmpty ? nil : provenanceParts.joined(separator: " · ")
        )
    }
}

/// The 4 editable shake forms (Section 6.2). Starting quantities come strictly
/// from the selected product's verified label and stay visible & editable.
struct ShakeTemplate: Identifiable, Hashable {
    let id: String
    let title: LocalizedText
    let subtitle: LocalizedText
    let imageName: String
    let usesSecondPowder: Bool
    let defaultLiquidID: String
    let defaultLiquidMl: Double
    let includesBanana: Bool

    static let all: [ShakeTemplate] = [
        ShakeTemplate(
            id: "f1-milk",
            title: LocalizedText(
                ru: "Formula 1 с выбранным молоком",
                en: "Formula 1 with chosen milk",
                uk: "Formula 1 з обраним молоком",
                he: "פורמולה 1 עם חלב לבחירה"
            ),
            subtitle: LocalizedText(
                ru: "Порошок по вашей этикетке + точный вид и объём молока",
                en: "Dry powder from your label + specific milk type and ml",
                uk: "Порошок за вашою етикеткою + точний вид і об'єм молока",
                he: "אבקה לפי התווית שלכם + סוג וכמות חלב מדויקת"
            ),
            imageName: "Shake-banana-milk",
            usesSecondPowder: false,
            defaultLiquidID: "ref.milk.semi-skimmed-1-5.v1",
            defaultLiquidMl: 250,
            includesBanana: false
        ),
        ShakeTemplate(
            id: "f1-plant",
            title: LocalizedText(
                ru: "Formula 1 с растительным напитком",
                en: "Formula 1 with plant drink",
                uk: "Formula 1 з рослинним напоєм",
                he: "פורמולה 1 עם משקה צמחי"
            ),
            subtitle: LocalizedText(
                ru: "Порошок + соевый или овсяный напиток по отдельной карточке",
                en: "Dry powder + soy or oat drink with its own label values",
                uk: "Порошок + соєвий або вівсяний напій за окремою карткою",
                he: "אבקה + משקה סויה או שיבולת שועל עם ערכים נפרדים"
            ),
            imageName: "Shake-chocolate-milk",
            usesSecondPowder: false,
            defaultLiquidID: "ref.plant.soy-fortified.v1",
            defaultLiquidMl: 250,
            includesBanana: false
        ),
        ShakeTemplate(
            id: "f1-pdm-water",
            title: LocalizedText(
                ru: "Formula 1 + PDM + вода",
                en: "Formula 1 + PDM + water",
                uk: "Formula 1 + PDM + вода",
                he: "פורמולה 1 + PDM + מים"
            ),
            subtitle: LocalizedText(
                ru: "Две раздельные сухие смеси в граммах + объём воды",
                en: "Two separate dry mixes in grams + actual water volume",
                uk: "Дві окремі сухі суміші в грамах + фактичний об'єм води",
                he: "שתי אבקות נפרדות בגרמים + נפח מים מדויק"
            ),
            imageName: "Shake-vanilla-protein",
            usesSecondPowder: true,
            defaultLiquidID: "ref.water.drinking.v1",
            defaultLiquidMl: 300,
            includesBanana: false
        ),
        ShakeTemplate(
            id: "f1-fruit",
            title: LocalizedText(
                ru: "Мой фруктовый вариант",
                en: "My fruit shake",
                uk: "Мій фруктовий варіант",
                he: "השייק הפירותי שלי"
            ),
            subtitle: LocalizedText(
                ru: "Выбранная основа + взвешенный банан или ягоды",
                en: "Chosen shake base + measured banana or berries",
                uk: "Обрана основа + зважений банан або ягоди",
                he: "בסיס שייק לבחירה + בננה או פירות מדודים"
            ),
            imageName: "Shake-fruit-blend",
            usesSecondPowder: false,
            defaultLiquidID: "ref.milk.lowfat-1.v1",
            defaultLiquidMl: 250,
            includesBanana: true
        )
    ]

    static func defaultLiquidID(for template: ShakeTemplate, marketCode: String) -> String {
        guard template.id == "f1-milk" else { return template.defaultLiquidID }
        switch marketCode {
        case "IL": return "ref.milk.lowfat-1.v1"
        case "US": return "ref.milk.nonfat-0-1.v1"
        default: return "ref.milk.semi-skimmed-1-5.v1"
        }
    }

    static func defaultLiquidMl(for template: ShakeTemplate, marketCode: String) -> Double {
        if template.id == "f1-milk" && marketCode == "US" { return 240 }
        return template.defaultLiquidMl
    }

    static func defaultSteps(for template: ShakeTemplate, hasAddIns: Bool? = nil) -> [String] {
        if hasAddIns ?? template.includesBanana {
            return [
                L10n.text("Отмерьте жидкость, сухую смесь и добавки по вашим количествам."),
                L10n.text("Взбейте в блендере до однородности и подавайте сразу.")
            ]
        }
        return [
            L10n.text("Налейте выбранную жидкость в шейкер или блендер и добавьте отмеренную сухую смесь."),
            L10n.text("Тщательно взбейте до однородности.")
        ]
    }
}

/// One weighed ingredient added to a shake next to the dry mix and the liquid.
struct ShakeAddIn: Hashable {
    /// Catalogue ingredient name (Russian key), so energy, price and allergens resolve.
    let name: String
    let grams: Double
}

/// A ready combination for the shake builder. It only prefills the form: the mix
/// and its serving still come from the label of the chosen market, and every
/// amount stays editable. Ideas describe taste, never an effect on the body.
struct ShakeIdea: Identifiable, Hashable {
    let id: String
    let title: LocalizedText
    let imageName: String
    /// Preferred flavours as fragments of `LabelProduct.id`, best first.
    let flavors: [String]
    let liquidID: String?
    let addIns: [ShakeAddIn]
    var isNewYear = false

    /// Neutral base: one dry mix with a liquid.
    var template: ShakeTemplate {
        ShakeTemplate.all.first { $0.id == (liquidID == nil ? "f1-milk" : "f1-plant") } ?? ShakeTemplate.all[0]
    }

    func powder(from candidates: [LabelProduct]) -> LabelProduct? {
        for flavor in flavors {
            if let match = candidates.first(where: { $0.id.contains(flavor) }) { return match }
        }
        return candidates.first
    }

    var addInsLine: String {
        addIns.map { "\(L10n.text($0.name)) \($0.grams.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text("г"))" }
            .joined(separator: " · ")
    }

    static func ordered(newYearFirst: Bool) -> [ShakeIdea] {
        guard newYearFirst else { return all }
        return all.filter(\.isNewYear) + all.filter { !$0.isNewYear }
    }

    static let all: [ShakeIdea] = [
        ShakeIdea(id: "banana-cinnamon",
                  title: LocalizedText(ru: "Банан и корица", en: "Banana and cinnamon", uk: "Банан і кориця", he: "בננה וקינמון"),
                  imageName: "Shake-banana-milk", flavors: ["banana", "vanilla"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Банан", grams: 80), ShakeAddIn(name: "Корица", grams: 1)]),
        ShakeIdea(id: "berries",
                  title: LocalizedText(ru: "Ягодный", en: "Berry", uk: "Ягідний", he: "פירות יער"),
                  imageName: "Shake-fruit-blend", flavors: ["summer-berries", "strawberry", "vanilla", "banana"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Ягоды", grams: 80)]),
        ShakeIdea(id: "chocolate-banana",
                  title: LocalizedText(ru: "Шоколад и банан", en: "Chocolate and banana", uk: "Шоколад і банан", he: "שוקולד ובננה"),
                  imageName: "Shake-chocolate-milk", flavors: ["smooth-chocolate", "dutch-chocolate", "chocolate"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Банан", grams: 80)]),
        ShakeIdea(id: "apple-cinnamon",
                  title: LocalizedText(ru: "Яблоко и корица", en: "Apple and cinnamon", uk: "Яблуко і кориця", he: "תפוח וקינמון"),
                  imageName: "Shake-vanilla-protein", flavors: ["vanilla", "cookie", "banana"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Яблоко", grams: 100), ShakeAddIn(name: "Корица", grams: 1)]),
        ShakeIdea(id: "oats-berries",
                  title: LocalizedText(ru: "Овсянка и ягоды", en: "Oats and berries", uk: "Вівсянка і ягоди", he: "שיבולת שועל ופירות יער"),
                  imageName: "Shake-fruit-blend", flavors: ["cookie", "strawberry", "vanilla", "banana"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Овсяные хлопья", grams: 15), ShakeAddIn(name: "Ягоды", grams: 60)]),
        ShakeIdea(id: "kiwi-spinach",
                  title: LocalizedText(ru: "Киви и шпинат", en: "Kiwi and spinach", uk: "Ківі та шпинат", he: "קיווי ותרד"),
                  imageName: "Shake-vanilla-protein", flavors: ["vanilla", "banana"], liquidID: "ref.plant.oat-unsweetened.v1",
                  addIns: [ShakeAddIn(name: "Киви", grams: 70), ShakeAddIn(name: "Шпинат", grams: 20)]),
        ShakeIdea(id: "orange",
                  title: LocalizedText(ru: "Апельсиновый", en: "Orange", uk: "Апельсиновий", he: "תפוז"),
                  imageName: "Shake-banana-milk", flavors: ["vanilla", "banana"], liquidID: "ref.plant.soy-fortified.v1",
                  addIns: [ShakeAddIn(name: "Апельсин", grams: 100)]),
        ShakeIdea(id: "new-year-mandarin",
                  title: LocalizedText(ru: "Новогодний: мандарин и корица", en: "New Year: mandarin and cinnamon",
                                       uk: "Новорічний: мандарин і кориця", he: "לשנה החדשה: מנדרינה וקינמון"),
                  imageName: "Shake-banana-milk", flavors: ["vanilla", "banana"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Мандарин", grams: 100), ShakeAddIn(name: "Корица", grams: 1)], isNewYear: true),
        ShakeIdea(id: "new-year-chocolate-orange",
                  title: LocalizedText(ru: "Новогодний: шоколад, апельсин и имбирь", en: "New Year: chocolate, orange and ginger",
                                       uk: "Новорічний: шоколад, апельсин та імбир", he: "לשנה החדשה: שוקולד, תפוז וג׳ינג׳ר"),
                  imageName: "Shake-chocolate-milk", flavors: ["smooth-chocolate", "dutch-chocolate", "chocolate"], liquidID: nil,
                  addIns: [ShakeAddIn(name: "Апельсин", grams: 80), ShakeAddIn(name: "Имбирь", grams: 2)], isNewYear: true)
    ]
}

/// Per-dish participant & explicit fixed-serving assignment inside one `MealSlot`.
struct DishAssignment: Codable, Equatable, Hashable {
    var memberIDs: [String]
    /// Explicit planned serving count per member (e.g., 1.0 fixed shake).
    var fixedServingsByMember: [String: Double]? = nil

    func sanitized(validMemberIDs: Set<String>) -> DishAssignment {
        var seen = Set<String>()
        let uniqueMembers = memberIDs.filter { validMemberIDs.contains($0) && seen.insert($0).inserted }
        let validSet = Set(uniqueMembers)
        let cleanedServings = fixedServingsByMember?.filter { validSet.contains($0.key) && $0.value.isFinite && $0.value > 0 }
        return DishAssignment(memberIDs: uniqueMembers,
                              fixedServingsByMember: (cleanedServings?.isEmpty == false) ? cleanedServings : nil)
    }
}

/// Single unified resolver answering "which dishes and how many servings does this
/// person get in this meal slot?". Used by `PersonalPortions`, `PlanningCore`,
/// `LadStore`, `FoodDiary`, `NutritionStats`, and every view.
enum MealSlotResolver {
    static func participants(for recipeID: String, in slot: MealSlot, membersByID: [String: FamilyMember]) -> [FamilyMember] {
        guard recipeID != Recipe.unplanned.id else { return [] }
        let slotSet = Set(slot.memberIDs)
        if let assignment = slot.dishAssignments?[recipeID] {
            var seen = Set<String>()
            return assignment.memberIDs.compactMap { id in
                guard slotSet.contains(id), seen.insert(id).inserted else { return nil }
                return membersByID[id]
            }
        }
        // Legacy fallback (or unassigned dish): all slot participants eat it.
        var seen = Set<String>()
        return slot.memberIDs.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return membersByID[id]
        }
    }

    static func participantIDs(for recipeID: String, in slot: MealSlot) -> [String] {
        guard recipeID != Recipe.unplanned.id else { return [] }
        let slotSet = Set(slot.memberIDs)
        if let assignment = slot.dishAssignments?[recipeID] {
            var seen = Set<String>()
            return assignment.memberIDs.filter { slotSet.contains($0) && seen.insert($0).inserted }
        }
        var seen = Set<String>()
        return slot.memberIDs.filter { seen.insert($0).inserted }
    }

    static func recipeIDs(for memberID: String, in slot: MealSlot) -> [String] {
        guard slot.memberIDs.contains(memberID) else { return [] }
        return slot.allRecipeIDs.filter { id in
            guard id != Recipe.unplanned.id else { return false }
            if let assignment = slot.dishAssignments?[id] {
                return assignment.memberIDs.contains(memberID)
            }
            return true
        }
    }

    static func explicitFixedServings(for memberID: String, recipe: Recipe, in slot: MealSlot) -> Double? {
        if let fixed = slot.dishAssignments?[recipe.id]?.fixedServingsByMember?[memberID],
           fixed.isFinite, fixed > 0 {
            return fixed
        }
        if recipe.isFixedPortion { return 1.0 }
        return nil
    }

    static func portion(for member: FamilyMember,
                        recipe: Recipe,
                        slot: MealSlot,
                        allSlots: [MealSlot],
                        byID: [String: Recipe],
                        skippedIDs: Set<String>,
                        cachedFoodShare: (() -> Double)? = nil) -> Double {
        if let fixed = explicitFixedServings(for: member.id, recipe: recipe, in: slot) {
            return fixed
        }
        guard !recipe.isBeverage, !recipe.mealKinds.contains(3) else { return member.portion }
        return cachedFoodShare?() ?? PersonalPortions.foodShare(
            member: member, day: slot.day, slots: allSlots, byID: byID, skippedIDs: skippedIDs
        )
    }

    /// Removes a dish from a slot and cleans up its assignment cleanly.
    static func removeDish(_ recipeID: String, from slot: inout MealSlot) {
        slot.extraRecipeIDs?.removeAll { $0 == recipeID }
        slot.dishAssignments?.removeValue(forKey: recipeID)
        if slot.dishAssignments?.isEmpty == true { slot.dishAssignments = nil }
    }

    /// Removes a member from every dish assignment in a slot.
    static func removeMember(_ memberID: String, from slot: inout MealSlot) {
        guard var assignments = slot.dishAssignments else { return }
        for key in Array(assignments.keys) {
            assignments[key]?.memberIDs.removeAll { $0 == memberID }
            assignments[key]?.fixedServingsByMember?.removeValue(forKey: memberID)
            if assignments[key]?.fixedServingsByMember?.isEmpty == true {
                assignments[key]?.fixedServingsByMember = nil
            }
            if assignments[key]?.memberIDs.isEmpty == true {
                assignments.removeValue(forKey: key)
                if key == slot.recipeID {
                    slot.recipeID = Recipe.unplanned.id
                    slot.recipeChosenManually = false
                    slot.budgetRecipeID = nil
                } else {
                    slot.extraRecipeIDs?.removeAll { $0 == key }
                }
            }
        }
        slot.dishAssignments = assignments.isEmpty ? nil : assignments
    }

    /// Assigns `recipe` to `memberID` in `slot` with an explicit serving count,
    /// leaving all other family members' dishes completely intact. Idempotent!
    static func assignPersonalDish(_ recipe: Recipe,
                                   to memberID: String,
                                   servings: Double = 1.0,
                                   in slot: MealSlot,
                                   replaceMemberExisting: Bool) -> MealSlot {
        var updated = slot
        if !updated.memberIDs.contains(memberID) {
            updated.memberIDs.append(memberID)
        }
        let validSet = Set(updated.memberIDs)
        var assignments = updated.dishAssignments ?? [:]

        // Materialize explicit assignments for existing dishes if not yet materialized.
        for existingID in updated.allRecipeIDs where existingID != Recipe.unplanned.id {
            if assignments[existingID] == nil {
                assignments[existingID] = DishAssignment(memberIDs: slot.memberIDs)
            }
        }

        if replaceMemberExisting {
            for key in Array(assignments.keys) where key != recipe.id {
                assignments[key]?.memberIDs.removeAll { $0 == memberID }
                assignments[key]?.fixedServingsByMember?.removeValue(forKey: memberID)
                if assignments[key]?.fixedServingsByMember?.isEmpty == true {
                    assignments[key]?.fixedServingsByMember = nil
                }
                if assignments[key]?.memberIDs.isEmpty == true {
                    assignments.removeValue(forKey: key)
                    if key != updated.recipeID {
                        updated.extraRecipeIDs?.removeAll { $0 == key }
                    }
                }
            }
        }

        // Keep shared family recipe as `recipeID` whenever other people still eat it.
        // Add the personal shake to `extraRecipeIDs` (or update in place if already there)
        // so family meals and manual shakes coexist cleanly without creating a 2nd slot.
        if updated.recipeID != recipe.id {
            var extras = updated.extraRecipeIDs ?? []
            if !extras.contains(recipe.id) {
                extras.append(recipe.id)
            }
            updated.extraRecipeIDs = extras
        }

        var targetAssignment = assignments[recipe.id] ?? DishAssignment(memberIDs: [])
        if !targetAssignment.memberIDs.contains(memberID) {
            targetAssignment.memberIDs.append(memberID)
        }
        var fixedMap = targetAssignment.fixedServingsByMember ?? [:]
        fixedMap[memberID] = servings
        targetAssignment.fixedServingsByMember = fixedMap
        assignments[recipe.id] = targetAssignment.sanitized(validMemberIDs: validSet)

        // Clean up empty assignments and remove orphaned extras.
        let cleaned = assignments.compactMapValues { item -> DishAssignment? in
            let s = item.sanitized(validMemberIDs: validSet)
            return s.memberIDs.isEmpty ? nil : s
        }
        updated.dishAssignments = cleaned.isEmpty ? nil : cleaned
        if updated.recipeID != Recipe.unplanned.id, cleaned[updated.recipeID] == nil {
            // Nobody eats the old main dish anymore -> mark main as unplanned while
            // keeping the assigned personal dish visible and active!
            updated.recipeID = Recipe.unplanned.id
            updated.recipeChosenManually = false
        }
        return updated
    }
}

/// Starter repeat layouts (Section 5.4 — examples only, never auto-activated).
enum BreakfastRepeatPreset: String, CaseIterable, Identifiable {
    case weekdays
    case everyOtherDay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weekdays: return L10n.text("Выбранные будние завтраки")
        case .everyOtherDay: return L10n.text("Через день")
        }
    }

    func days(openDays: [Int], startDate: Date, calendar: Calendar = .current) -> Set<Int> {
        let sorted = openDays.sorted()
        switch self {
        case .weekdays:
            return Set(sorted.filter { day in
                guard let date = calendar.date(byAdding: .day, value: day, to: startDate) else { return false }
                let weekday = calendar.component(.weekday, from: date)
                return (2...6).contains(weekday)
            })
        case .everyOtherDay:
            return Set(sorted.enumerated().compactMap { $0.offset.isMultiple(of: 2) ? $0.element : nil })
        }
    }
}

/// Fills the open breakfasts of the week with several saved shakes in turn.
enum BreakfastRotation {
    static func fill(openDays: [Int], recipeIDs: [String]) -> [Int: String] {
        guard !recipeIDs.isEmpty else { return [:] }
        return Dictionary(uniqueKeysWithValues: Set(openDays).sorted().enumerated().map { offset, day in
            (day, recipeIDs[offset % recipeIDs.count])
        })
    }
}
