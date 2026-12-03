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
    var imageURL: URL? = nil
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
    static let novus = "48201070"

    static func search(_ raw: String, country: String) async -> [StoreProduct] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        async let world = openFoodFacts(query)
        var shop: [StoreProduct] = []
        switch country {
        case "UA": shop = await zakaz(query)
        case "IL": shop = await shufersal(query)
        default: break
        }
        let seen = Set(shop.compactMap(\.barcode).map(normalized))
        let others = await world
        // Labels with nutrition first; one row per name and size.
        var names = Set(shop.map { $0.title.lowercased() + "|" + ($0.grams.map { String(Int($0)) } ?? "") })
        let extra = others
            .filter { product in product.barcode.map { !seen.contains(normalized($0)) } ?? true }
            .filter { names.insert($0.title.lowercased() + "|" + ($0.grams.map { String(Int($0)) } ?? "")).inserted }
            .enumerated().sorted { ($0.element.hasNutrition ? 0 : 1, $0.offset) < ($1.element.hasNutrition ? 0 : 1, $1.offset) }
            .map(\.element)
        return Array((shop + extra).prefix(30))
    }

    /// Label nutrition for a barcode from Open Food Facts.
    static func withNutrition(_ product: StoreProduct) async -> StoreProduct {
        guard !product.hasNutrition, let code = product.barcode.map(normalized), code.count >= 8,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=nutriments,product_quantity,image_front_small_url"),
              let json = await fetch(url) as? [String: Any], let item = json["product"] as? [String: Any] else { return product }
        var result = product
        let values = item["nutriments"] as? [String: Any] ?? [:]
        result.kcal100 = number(values["energy-kcal_100g"])
        result.protein100 = number(values["proteins_100g"])
        result.fat100 = number(values["fat_100g"])
        result.carbs100 = number(values["carbohydrates_100g"])
        if result.grams == nil { result.grams = number(item["product_quantity"]).flatMap { $0 > 0 ? $0 : nil } }
        if result.imageURL == nil { result.imageURL = (item["image_front_small_url"] as? String).flatMap(URL.init(string:)) }
        return result
    }

    // MARK: Sources

    private static func zakaz(_ query: String) async -> [StoreProduct] {
        var components = URLComponents(string: "https://stores-api.zakaz.ua/stores/\(novus)/products/search/")!
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "20")]
        guard let url = components.url, let json = await fetch(url, language: "uk") as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { item in
            guard let title = item["title"] as? String, let ean = item["ean"] as? String else { return nil }
            let facts = item["nutrition_facts"] as? [String: Any] ?? [:]
            let byWeight = (item["unit"] as? String) == "kg"
            let images = item["img"] as? [String: Any]
            return StoreProduct(
                id: "novus|" + ean, title: title,
                brand: (item["producer"] as? [String: Any])?["trademark"] as? String,
                grams: byWeight ? nil : number(item["weight"]) ?? number(item["volume"]),
                price: number(item["price"]).map { $0 / 100 }, currency: "UAH",
                kcal100: leadingNumber(facts["ingredient_energy"]),
                protein100: leadingNumber(facts["ingredient_protein"]),
                fat100: leadingNumber(facts["ingredient_fat"]),
                carbs100: leadingNumber(facts["ingredient_carbohydrates"]),
                barcode: ean, imageURL: (images?["s150x150"] as? String).flatMap(URL.init(string:)), source: "Novus")
        }
    }

    private static func shufersal(_ query: String) async -> [StoreProduct] {
        var components = URLComponents(string: "https://46.225.60.104/ladlekin/api/v1/prices")!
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
        var components = URLComponents(string: "https://search.openfoodfacts.org/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query), URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "langs", value: [L10n.languageCode, "en"].joined(separator: ",")),
            URLQueryItem(name: "fields", value: "code,product_name,product_name_ru,product_name_uk,product_name_en,brands,product_quantity,nutriments,image_front_small_url")
        ]
        guard let url = components.url, let json = await fetch(url) as? [String: Any],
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
                                barcode: code, imageURL: (hit["image_front_small_url"] as? String).flatMap(URL.init(string:)),
                                source: "Open Food Facts")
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
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String { return Double(value.replacingOccurrences(of: ",", with: ".")) }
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
        if ["ק\"ג", "קג", "קילו", "ליטר", "ליטרים", "kg", "l"].contains(where: { lowered.contains($0) }) { return quantity * 1000 }
        if ["גרם", "גר", "מ\"ל", "מל", "g", "ml"].contains(where: { lowered.contains($0) }) { return quantity }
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
    @State private var products: [StoreProduct] = []
    @State private var searching = false
    @State private var adding: String?

    private var dishes: [Recipe] {
        guard query.trimmingCharacters(in: .whitespaces).count >= 2 else { return [] }
        return Array(store.visibleRecipes.filter { !$0.isUnavailable && !$0.isUnplanned &&
            (L10n.text($0.title).localizedCaseInsensitiveContains(query) || $0.title.localizedCaseInsensitiveContains(query)) }.prefix(4))
    }

    var body: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField(L10n.text("Найти: чипсы, шоколад, йогурт…"), text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                if searching { ProgressView() }
                else if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                        .buttonStyle(.plain).accessibilityLabel(L10n.text("Очистить"))
                }
            }
            ForEach(dishes) { recipe in
                Button { addRecipe(recipe); query = "" } label: {
                    HStack(spacing: 12) {
                        RecipePicture(recipe: recipe, thumbnail: true).frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text(recipe.title)).foregroundStyle(Palette.ink).lineLimit(2)
                            Text(L10n.text("Блюдо из каталога")).font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
            ForEach(products) { product in
                Button { add(product) } label: { StoreProductRow(product: product, busy: adding == product.id) }
                    .disabled(adding != nil)
            }
            if !searching && query.trimmingCharacters(in: .whitespaces).count >= 2 && products.isEmpty && dishes.isEmpty {
                Text(L10n.text("Ничего не нашли. Попробуйте другое слово или запишите свою еду."))
                    .font(.caption).foregroundStyle(Palette.muted)
            }
        } footer: {
            if !products.isEmpty {
                Text(L10n.text("Добавляется вся упаковка; долю можно поменять в порции. Состав и цена — из магазина или Open Food Facts (ODbL)."))
            }
        }
        .task(id: query) {
            let current = query
            guard current.trimmingCharacters(in: .whitespaces).count >= 2 else { products = []; searching = false; return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            searching = true
            defer { if current == query { searching = false } }
            let found = await StoreProductSearch.search(current, country: store.referencePriceCountry)
            guard !Task.isCancelled, current == query else { return }
            products = found
        }
    }

    private func add(_ product: StoreProduct) {
        adding = product.id
        Task {
            let complete = await StoreProductSearch.withNutrition(product)
            addFood(complete.diaryFood())
            adding = nil
            query = ""
        }
    }
}

struct StoreProductRow: View {
    let product: StoreProduct
    var busy = false
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: product.imageURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Image(systemName: "bag").foregroundStyle(Palette.sage)
            }
            .frame(width: 44, height: 44)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(product.title).foregroundStyle(Palette.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text([product.brand.flatMap { $0.caseInsensitiveCompare(product.title) == .orderedSame ? nil : $0 },
                      product.summary.isEmpty ? nil : product.summary, product.source]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Palette.muted).lineLimit(2)
            }
            Spacer(minLength: 4)
            if busy { ProgressView() } else { Image(systemName: "plus.circle.fill").foregroundStyle(Palette.sage) }
        }
    }
}
