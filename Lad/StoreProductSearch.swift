import SwiftUI

/// Something bought in a shop (crisps, a chocolate bar, yoghurt), found online
/// in the same sources the app reads prices from: Novus via zakaz.ua (Ukraine),
/// Shufersal via our price server (Israel). Open Food Facts adds products from
/// everywhere and the label nutrition for barcodes the shop does not describe.
struct StoreProduct: Identifiable, Hashable {
    let id: String
    let title: String
    var brand: String? = nil
    /// Package size in grams (or millilitres); nil for goods sold by weight.
    var grams: Double? = nil
    var price: Double? = nil
    var currency: String? = nil
    var kcal100: Double? = nil
    var protein100: Double? = nil
    var fat100: Double? = nil
    var carbs100: Double? = nil
    var barcode: String? = nil
    let source: String

    var hasNutrition: Bool { kcal100 != nil }

    /// The whole package as one diary serving (or 100 g for goods sold by weight).
    func diaryFood() -> DiaryFood {
        let portion = grams.map { min($0, 2000) } ?? 100
        let factor = portion / 100
        var nutrients: [String: NutrientValue] = [:]
        for (key, value) in [("protein", protein100), ("fat", fat100), ("carbohydrate", carbs100)] {
            if let value { nutrients[key] = NutrientValue(amount: value * factor, unit: "г", source: source, coverage: 1) }
        }
        let size = grams == nil ? " · 100 г" : ""
        var food = DiaryFood(title: String(title.prefix(280)) + size, kcal: kcal100.map { $0 * factor }, nutrients: nutrients)
        food.referenceWeightGrams = portion
        food.actualWeightGrams = portion
        return food
    }

    var summary: String {
        var parts: [String] = []
        if let grams { parts.append(L10n.format("%@ г", grams.formatted(.number.precision(.fractionLength(0...1))))) }
        if let kcal100 { parts.append(L10n.format("%d ккал/100 г", Int(kcal100.rounded()))) }
        if let price, let currency {
            parts.append(price.formatted(.currency(code: currency).precision(.fractionLength(2))))
        }
        return parts.joined(separator: " · ")
    }
}

enum StoreProductSearch {
    private static let agent = "Ladlekin/1.0 (iOS; food diary)"
    private static let api = URL(string: "https://46.225.60.104/ladlekin/api/v1/")!
    static let photoLicence = URL(string: "https://openfoodfacts.github.io/documentation/docs/Product-Opener/api/#before-you-start")!

    static func thumbnail(for barcode: String?) -> URL? {
        guard let code = safeBarcode(barcode) else { return nil }
        return api.appending(path: "product-thumbnails").appending(path: code + ".webp")
    }

    private static func safeBarcode(_ barcode: String?) -> String? {
        guard let barcode, (8...14).contains(barcode.utf8.count),
              barcode.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return barcode
    }

    private static func searchURL(source: String, query: String) -> URL? {
        var parts = URLComponents(url: api.appending(path: "catalogue-search"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [
            URLQueryItem(name: "source", value: source), URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "lang", value: L10n.languageCode)
        ]
        return parts?.url
    }

    enum Term: String {
        case chips, chocolate, yogurt

        init?(query: String) {
            let words = ProductNames.normalized(query).split(whereSeparator: { !$0.isLetter })
            if words.contains(where: { $0.hasPrefix("чип") || $0 == "chips" || $0 == "crisps" || $0 == "תפוציפס" }) ||
                query.contains("צ׳יפס") || query.contains("צ'יפס") { self = .chips }
            else if words.contains(where: { $0 == "шок" || $0.hasPrefix("шоко") || $0.hasPrefix("chocol") || $0 == "שוקולד" }) { self = .chocolate }
            else if words.contains(where: { $0.hasPrefix("иогур") || $0.hasPrefix("йогур") || $0.hasPrefix("yogur") || $0.hasPrefix("yoghu") || $0 == "יוגורט" }) { self = .yogurt }
            else { return nil }
        }

        func query(for country: String) -> String {
            switch (self, country) {
            case (.chips, "IL"): "תפוציפס"
            case (.chocolate, "IL"): "שוקולד"
            case (.yogurt, "IL"): "יוגורט"
            case (.chips, "UA"): "чипси"
            case (.chocolate, "UA"): "шоколад"
            case (.yogurt, "UA"): "йогурт"
            case (.chips, _): "chips"
            case (.chocolate, _): "chocolate"
            case (.yogurt, _): "yogurt"
            }
        }
    }

    static func shopProducts(_ raw: String, country: String) async -> [StoreProduct] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        let fallback = Term(query: query)?.query(for: country)
        let terms = query.split(whereSeparator: \.isWhitespace).count == 1 ? [fallback, query] : [query, fallback]
        var seen = Set<String>()
        for term in terms.compactMap({ $0 }) where seen.insert(term).inserted {
            guard !Task.isCancelled else { break }
            let found: [StoreProduct]
            switch country {
            case "UA": found = await zakaz(term)
            case "IL": found = await shufersal(term)
            default: return []
            }
            if !found.isEmpty { return found }
        }
        return []
    }

    static func countrylessProducts(_ raw: String) async -> [StoreProduct] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        let fallback = Term(query: query)?.query(for: "")
        let first = query.split(whereSeparator: \.isWhitespace).count == 1 ? (fallback ?? query) : query
        let exact = await openFoodFacts(first)
        if !exact.isEmpty || Task.isCancelled { return exact }
        if let second = (first == query ? fallback : query), second != first { return await openFoodFacts(second) }
        return []
    }

    static func merged(shop: [StoreProduct], world: [StoreProduct]) -> [StoreProduct] {
        let seen = Set(shop.compactMap(\.barcode).map(normalized))
        func signature(_ product: StoreProduct) -> String {
            product.title.lowercased() + "|" + (product.grams.map { String($0.rounded()) } ?? "")
        }
        var names = Set(shop.map(signature))
        let extra = world
            .filter { product in product.barcode.map { !seen.contains(normalized($0)) } ?? true }
            .filter { names.insert(signature($0)).inserted }
            .enumerated().sorted { ($0.element.hasNutrition ? 0 : 1, $0.offset) < ($1.element.hasNutrition ? 0 : 1, $1.offset) }
            .map(\.element)
        return Array((shop + extra).prefix(30))
    }

    /// Label nutrition for a barcode from Open Food Facts.
    static func withNutrition(_ product: StoreProduct) async -> StoreProduct {
        guard !product.hasNutrition, let code = safeBarcode(product.barcode),
              let json = await fetch(api.appending(path: "product-facts").appending(path: code)) as? [String: Any], let item = json["product"] as? [String: Any] else { return product }
        var result = product
        let values = item["nutriments"] as? [String: Any] ?? [:]
        result.kcal100 = number(values["energy-kcal_100g"])
        result.protein100 = number(values["proteins_100g"])
        result.fat100 = number(values["fat_100g"])
        result.carbs100 = number(values["carbohydrates_100g"])
        if result.grams == nil { result.grams = number(item["product_quantity"]).flatMap { $0 > 0 ? $0 : nil } }
        return result
    }

    // MARK: Sources

    private static func zakaz(_ query: String) async -> [StoreProduct] {
        guard let url = searchURL(source: "novus", query: query) else { return [] }
        var response = await fetch(url) as? [String: Any]
        // Novus may reject the server's data-centre address while accepting customers' devices.
        if response == nil, !Task.isCancelled {
            var direct = URLComponents(string: "https://stores-api.zakaz.ua/stores/48201070/products/search/")!
            direct.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "20")]
            if let url = direct.url { response = await fetch(url, language: "uk") as? [String: Any] }
        }
        guard let results = response?["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { item in
            guard let title = item["title"] as? String, let ean = item["ean"] as? String else { return nil }
            let facts = item["nutrition_facts"] as? [String: Any] ?? [:]
            let byWeight = (item["unit"] as? String) == "kg"
            return StoreProduct(
                id: "novus|" + ean, title: title,
                brand: (item["producer"] as? [String: Any])?["trademark"] as? String,
                grams: byWeight ? nil : number(item["weight"]) ?? number(item["volume"]),
                price: number(item["price"]).map { $0 / 100 }, currency: "UAH",
                kcal100: leadingNumber(facts["ingredient_energy"]),
                protein100: leadingNumber(facts["ingredient_protein"]),
                fat100: leadingNumber(facts["ingredient_fat"]),
                carbs100: leadingNumber(facts["ingredient_carbohydrates"]),
                barcode: ean, source: "Novus")
        }
    }

    private static func shufersal(_ query: String) async -> [StoreProduct] {
        var components = URLComponents(url: api.appending(path: "prices"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components.url, let json = await fetch(url) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard let name = item["name"] as? String, let code = item["barcode"] as? String else { return nil }
            let weighted = (item["weighted"] as? Bool) == true
            return StoreProduct(id: "shufersal|" + code, title: name,
                                grams: weighted ? nil : grams(number(item["quantity"]), unit: item["unit"] as? String),
                                price: number(item["price"]), currency: "ILS", barcode: code, source: "Shufersal")
        }
    }

    private static func openFoodFacts(_ query: String) async -> [StoreProduct] {
        guard let url = searchURL(source: "world", query: query), let json = await fetch(url) as? [String: Any],
              let hits = json["hits"] as? [[String: Any]] else { return [] }
        return hits.compactMap { hit in
            let names = [hit["product_name_" + L10n.languageCode], hit["product_name"], hit["product_name_en"]]
            guard let code = hit["code"] as? String,
                  let title = names.compactMap({ ($0 as? String)?.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty }) else { return nil }
            let values = hit["nutriments"] as? [String: Any] ?? [:]
            let brand = (hit["brands"] as? [String])?.first.map { $0.replacingOccurrences(of: "xx:", with: "") } ?? hit["brands"] as? String
            return StoreProduct(id: "off|" + code, title: title, brand: brand,
                                grams: number(hit["product_quantity"]).flatMap { $0 > 0 && $0 < 5000 ? $0 : nil },
                                kcal100: number(values["energy-kcal_100g"]), protein100: number(values["proteins_100g"]),
                                fat100: number(values["fat_100g"]), carbs100: number(values["carbohydrates_100g"]),
                                barcode: code, source: "Open Food Facts")
        }
    }

    // MARK: Helpers

    private static func fetch(_ url: URL, language: String? = nil) async -> Any? {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 12)
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let language { request.setValue(language, forHTTPHeaderField: "Accept-Language") }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 3_000_000 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value.isFinite ? value : nil }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue.isFinite ? value.doubleValue : nil }
        if let value = value as? String,
           let parsed = Double(value.replacingOccurrences(of: ",", with: ".")), parsed.isFinite { return parsed }
        return nil
    }

    /// "530.00ккал", "5.80г", "223.00kcal" → the number.
    static func leadingNumber(_ value: Any?) -> Double? {
        guard let text = value as? String,
              let range = text.range(of: "^[0-9]+([.,][0-9]+)?", options: .regularExpression) else { return nil }
        return Double(text[range].replacingOccurrences(of: ",", with: "."))
    }

    static func grams(_ quantity: Double?, unit: String?) -> Double? {
        guard let quantity, quantity > 0, let unit else { return nil }
        let lowered = unit.lowercased()
        if ["ק\"ג", "קג", "קילו", "ליטר", "ליטרים", "kg", "l"].contains(lowered) { return quantity * 1000 }
        if ["גרם", "גר", "מ\"ל", "מל", "g", "ml"].contains(lowered) { return quantity }
        return nil
    }

    private static func normalized(_ code: String) -> String {
        String(code.drop { $0 == "0" })
    }
}

/// Search at the top of «Что я съел»: dishes from the catalogue and products
/// from the shop in one list. A tap adds the whole package.
struct DiaryQuickSearch: View {
    @EnvironmentObject var store: LadStore
    @Binding var query: String
    let addRecipe: (Recipe) -> Void
    let addFood: (DiaryFood) -> Void
    let enrichFood: (String, StoreProduct) -> Void
    var showCatalogue = false
    @State private var products: [StoreProduct] = []
    @State private var searching = false
    @FocusState private var searchFocused: Bool

    private var dishes: [Recipe] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let browse = showCatalogue && term.isEmpty
        guard browse || term.count >= 2 else { return [] }
        return Array(store.visibleRecipes.lazy.filter { !$0.isUnavailable && !$0.isUnplanned &&
            (browse || $0.displayTitle.localizedStandardContains(term) || $0.title.localizedStandardContains(term)) }
            .prefix(browse ? 80 : 8))
    }

    var body: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField(L10n.text("Найти: чипсы, шоколад, йогурт…"), text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                    .focused($searchFocused)
                if searching { ProgressView() }
                else if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                        .buttonStyle(.plain).accessibilityLabel(L10n.text("Очистить"))
                }
            }
            if showCatalogue && query.isEmpty {
                ChipFlow(spacing: 6) {
                    ForEach(["Чипсы", "Шоколад", "Йогурт"], id: \.self) { title in
                        Button { query = title } label: {
                            Text(L10n.text(title)).font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(Palette.paleSage, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            ForEach(products) { product in
                Button { add(product) } label: {
                    StoreProductRow(product: product, category: StoreProductSearch.Term(query: query))
                }
            }
            ForEach(dishes) { recipe in
                Button { addRecipe(recipe); query = ""; searchFocused = false } label: {
                    HStack(spacing: 12) {
                        RecipePicture(recipe: recipe, thumbnail: true).frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recipe.displayTitle).foregroundStyle(Palette.ink).lineLimit(2)
                            Text(L10n.text("Блюдо из каталога")).font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
            if !searching && query.trimmingCharacters(in: .whitespaces).count >= 2 && products.isEmpty && dishes.isEmpty {
                Text(L10n.text("Ничего не нашли. Попробуйте другое слово или запишите свою еду."))
                    .font(.caption).foregroundStyle(Palette.muted)
            }
        } footer: {
            if searchFocused || showCatalogue {
                Text("Для поиска товаров слова запроса отправляются в каталог. Вводите только названия продуктов.")
                    .font(.caption)
            }
            if !products.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Добавляется вся упаковка; долю можно поменять в порции. Состав и цена — из магазина или Open Food Facts (ODbL).")
                    Link("Фото упаковок: Open Food Facts (CC BY-SA). Остальные изображения иллюстрируют категорию.",
                         destination: StoreProductSearch.photoLicence)
                }
            }
        }
        .task(id: query) {
            let current = query
            products = []
            searching = current.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
            guard searching else { return }
            defer { if current == query && !Task.isCancelled { searching = false } }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            async let world = StoreProductSearch.countrylessProducts(current)
            let shop = await StoreProductSearch.shopProducts(current, country: store.referencePriceCountry)
            guard !Task.isCancelled, current == query else { return }
            products = shop
            let global = await world
            guard !Task.isCancelled, current == query else { return }
            products = StoreProductSearch.merged(shop: shop, world: global)
        }
    }

    private func add(_ product: StoreProduct) {
        // Save the selected pack immediately. Price-only results are valid
        // diary foods even when the nutrition service is unavailable.
        let food = product.diaryFood()
        addFood(food)
        query = ""
        searchFocused = false
        if !product.hasNutrition && product.barcode != nil {
            Task {
                let details = await StoreProductSearch.withNutrition(product)
                if details.hasNutrition { enrichFood(food.id, details) }
            }
        }
    }
}

struct StoreProductRow: View {
    let product: StoreProduct
    let category: StoreProductSearch.Term?

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: StoreProductSearch.thumbnail(for: product.barcode)) { phase in
                Group {
                    if let image = phase.image {
                        image.resizable().scaledToFit().padding(3)
                    } else if let term = StoreProductSearch.Term(query: product.title) ?? category {
                        PackPhoto(name: "Store-" + term.rawValue, maxPixels: 160) { _ in
                            Image(systemName: "bag").foregroundStyle(Palette.sage)
                        }
                    } else {
                        Image(systemName: "bag").foregroundStyle(Palette.sage)
                    }
                }.frame(width: 48, height: 48)
                    .background(Palette.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(product.title).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text([product.brand.flatMap { $0.caseInsensitiveCompare(product.title) == .orderedSame ? nil : $0 },
                      product.summary.isEmpty ? nil : product.summary, product.source]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Palette.muted).lineLimit(2)
            }
            Spacer(minLength: 4)
            Image(systemName: "plus.circle.fill").foregroundStyle(Palette.sage)
        }
    }
}
