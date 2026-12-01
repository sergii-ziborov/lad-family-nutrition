import Foundation

/// Fresh shelf prices for Ukraine and the US on top of the bundled medians.
/// Ukraine: the phone asks zakaz.ua for the same product in Novus, Metro or
/// Auchan (the shop answers shoppers' phones, not data centres). US: our server
/// returns the latest BLS city average. At most once in 20 hours per country.
struct LiveShelfQuote: Codable, Equatable {
    var price: Double
    var unit: String
    var day: String
}

struct LiveShelfSnapshot: Codable, Equatable {
    var country: String
    var fetchedAt: Date
    var quotes: [String: LiveShelfQuote]
}

enum LiveShelfPrices {
    static let refreshInterval: TimeInterval = 20 * 3600
    static let usEndpoint = URL(string: "https://46.225.60.104/ladlekin/api/v1/live/us")!
    static let zakazStores = ["novus": "48201070", "metro": "48215611", "auchan": "48246401"]

    /// What to ask for a bundled row: (store, code) for zakaz.ua, (nil, series) for BLS.
    static func key(of price: IngredientPrice) -> (store: String?, code: String)? {
        guard let source = price.reference?.sourceURL, let url = URL(string: source), let host = url.host?.lowercased() else { return nil }
        if host.hasSuffix("zakaz.ua"), let chain = host.split(separator: ".").first.map(String.init),
           let store = zakazStores[chain] {
            let slug = url.path.split(separator: "/").last.map(String.init) ?? ""
            guard let range = slug.range(of: "--", options: .backwards) else { return nil }
            let code = String(slug[range.upperBound...])
            guard code.range(of: "^[a-z]{0,8}[0-9]{6,20}$", options: .regularExpression) != nil else { return nil }
            return (store, code)
        }
        if host == "data.bls.gov", let series = url.path.split(separator: "/").last.map(String.init),
           series.range(of: "^APU[0-9A-Z]{6,14}$", options: .regularExpression) != nil {
            return (nil, series)
        }
        return nil
    }

    /// Bundled rows with the fresh price where one is known and the pack still matches.
    static func applying(_ snapshot: LiveShelfSnapshot?, to rows: [IngredientPrice]) -> [IngredientPrice] {
        guard let snapshot else { return rows }
        return rows.map { row in
            guard row.reference?.country == snapshot.country, let key = key(of: row),
                  let quote = snapshot.quotes[key.code], quote.price.isFinite, quote.price > 0, quote.price < 100_000,
                  let period = ShelfFileSync.period(quote.day), let reference = row.reference else { return row }
            var updated = row
            switch quote.unit {
            case "pcs", "series": updated.packagePrice = quote.price
            case "kg":
                let grams = row.packageUnit == "г" ? row.packageQuantity : row.packageUnit == "кг" ? row.packageQuantity * 1000 : 0
                guard grams > 0 else { return row }
                updated.packagePrice = (quote.price * grams / 1000 * 100).rounded() / 100
            default: return row
            }
            updated.reference = PriceReference(country: reference.country, period: period, publisher: reference.publisher,
                                               sourceURL: reference.sourceURL, licenseURL: reference.licenseURL,
                                               seriesID: reference.seriesID, sourceLabel: reference.sourceLabel, method: reference.method)
            return updated.isValid ? updated : row
        }
    }

    static func fetch(country: String) async -> LiveShelfSnapshot? {
        let keys = ShelfPrices.records(country: country).compactMap(key(of:))
        guard !keys.isEmpty else { return nil }
        var quotes: [String: LiveShelfQuote] = [:]
        if country == "US" {
            var parts = URLComponents(url: usEndpoint, resolvingAgainstBaseURL: false)
            parts?.queryItems = Array(Set(keys.map(\.code))).sorted().prefix(25).map { URLQueryItem(name: "code", value: $0) }
            guard let url = parts?.url,
                  let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 30)),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let payload = try? JSONDecoder().decode(USPayload.self, from: data), payload.currency == "USD" else { return nil }
            for item in payload.items where item.unit == "series" {
                quotes[item.code] = LiveShelfQuote(price: item.price, unit: "series", day: item.day)
            }
        } else if country == "UA" {
            let today = dayString(.now)
            await withTaskGroup(of: (String, LiveShelfQuote?).self) { group in
                var pending = keys.compactMap { key in key.store.map { ($0, key.code) } }[...]
                func next() {
                    guard let (store, code) = pending.popFirst() else { return }
                    group.addTask { (code, await zakazQuote(store: store, code: code, day: today)) }
                }
                for _ in 0..<4 { next() }
                while let (code, quote) = await group.next() {
                    if let quote { quotes[code] = quote }
                    next()
                }
            }
        }
        guard !quotes.isEmpty else { return nil }
        return LiveShelfSnapshot(country: country, fetchedAt: .now, quotes: quotes)
    }

    private struct USPayload: Decodable {
        struct Item: Decodable { let code: String; let price: Double; let unit: String; let day: String }
        let currency: String
        let items: [Item]
    }

    private static func zakazQuote(store: String, code: String, day: String) async -> LiveShelfQuote? {
        guard let url = URL(string: "https://stores-api.zakaz.ua/stores/\(store)/products/\(code)/") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("uk", forHTTPHeaderField: "Accept-Language")
        struct Body: Decodable {
            struct Product: Decodable { let price: Int; let unit: String; let currency: String? }
            let product: Product
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try? JSONDecoder().decode(Body.self, from: data),
              body.product.price > 0, ["pcs", "kg"].contains(body.product.unit),
              (body.product.currency ?? "uah") == "uah" else { return nil }
        return LiveShelfQuote(price: Double(body.product.price) / 100, unit: body.product.unit, day: day)
    }

    static func dayString(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func cacheURL(_ country: String) -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Lad", isDirectory: true).appendingPathComponent("live-shelf-\(country).json")
    }

    static func load(country: String) -> LiveShelfSnapshot? {
        guard let url = cacheURL(country), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LiveShelfSnapshot.self, from: data)
    }

    static func save(_ snapshot: LiveShelfSnapshot) {
        guard let url = cacheURL(snapshot.country), let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
