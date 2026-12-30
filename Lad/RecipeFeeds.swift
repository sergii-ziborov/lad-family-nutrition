import CryptoKit
import Foundation
import NaturalLanguage

/// A public recipe feed (RSS or Atom) the user may connect. Nothing is requested
/// from a site until its feed is switched on.
struct RecipeFeed: Codable, Equatable, Hashable, Identifiable {
    let id: String
    var title: String
    let feed: URL
    let site: URL
    var license: String
    var licenseURL: URL? = nil
    var isCustom = false

    /// Only sources whose own licence allows any reuse, commercial included.
    static let builtIn: [RecipeFeed] = [
        RecipeFeed(id: "publicdomainrecipes", title: "Public Domain Recipes",
                   feed: URL(string: "https://publicdomainrecipes.com/index.xml")!,
                   site: URL(string: "https://publicdomainrecipes.com/")!,
                   license: "Public domain (The Unlicense)",
                   licenseURL: URL(string: "https://github.com/ronaldl29/public-domain-recipes/blob/main/LICENSE.md")),
        RecipeFeed(id: "basedcooking", title: "Based Cooking",
                   feed: URL(string: "https://based.cooking/index.xml")!,
                   site: URL(string: "https://based.cooking/")!,
                   license: "Public domain (The Unlicense)",
                   licenseURL: URL(string: "https://github.com/LukeSmithxyz/based.cooking/blob/master/LICENSE.md"))
    ]

    /// A link typed by the user. Plain http, credentials and local addresses are refused.
    static func custom(link: String) -> RecipeFeed? {
        var text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        guard let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https",
              let host = parts.host?.lowercased(), host.contains("."), host != "localhost", !host.hasSuffix(".local"),
              host.contains(where: \.isLetter), parts.user == nil, parts.password == nil,
              let url = parts.url, let site = URL(string: "https://\(host)/") else { return nil }
        return RecipeFeed(id: "custom:" + url.absoluteString, title: host, feed: url, site: site,
                          license: L10n.text("По условиям сайта"), isCustom: true)
    }
}

/// One recipe as published in a feed. Text stays in the language of the source.
struct FeedRecipe: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var title: String
    var link: URL?
    var intro = ""
    var image: URL?
    var minutes: Int?
    var servings: Int?
    var ingredients: [String] = []
    var steps: [String] = []

    var isComplete: Bool { !ingredients.isEmpty && !steps.isEmpty }

    /// An editable copy for the personal cookbook. Amounts the source leaves out stay empty.
    func personalDish(from feed: RecipeFeed) -> PersonalDish {
        var dish = PersonalDish()
        dish.name = String(title.prefix(120))
        dish.minutes = min(1_440, max(0, minutes ?? 0))
        dish.servings = min(100, max(1, servings ?? 1))
        dish.mealKinds = [1, 2]
        dish.ingredients = ingredients.map(FeedIngredient.parse)
        dish.steps = steps
        dish.manualOnly = true
        dish.source = RecipeSource(title: title, url: (link ?? feed.site).absoluteString, license: feed.license, site: feed.title)
        return dish
    }
}

// MARK: - Feed parsing

enum RecipeFeedParser {
    static let maximumItems = 2_000
    enum Failure: Error { case notAFeed }

    static func parse(_ data: Data) throws -> (title: String?, recipes: [FeedRecipe]) {
        // Feeds never need their own entities; refusing them removes entity-expansion tricks.
        guard data.range(of: Data("<!ENTITY".utf8)) == nil else { throw Failure.notAFeed }
        let reader = FeedXMLReader()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        let finished = parser.parse()
        guard reader.isFeed, finished || !reader.items.isEmpty else { throw Failure.notAFeed }
        var seen = Set<String>()
        let recipes = reader.items.compactMap { item -> FeedRecipe? in
            guard let recipe = recipe(from: item), seen.insert(recipe.id).inserted else { return nil }
            return recipe
        }
        let title = reader.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return (title.isEmpty ? nil : title, recipes)
    }

    private static func recipe(from item: FeedXMLReader.Item) -> FeedRecipe? {
        let title = FeedHTML.plain(item.title)
        guard !title.isEmpty else { return nil }
        let link = secureURL(item.link) ?? secureURL(item.guid)
        let body = item.content.isEmpty ? item.summary : item.content
        var result = FeedRecipe(id: item.guid.isEmpty ? (link?.absoluteString ?? title) : item.guid, title: title, link: link)
        read(FeedHTML.blocks(body), into: &result)
        if result.image == nil { result.image = secureURL(item.image) }
        return result
    }

    private static func secureURL(_ text: String, base: URL? = nil) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: base)?.absoluteURL,
              url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    private enum Section { case intro, ingredients, steps, other }
    private static let ingredientWords = ["ingredient", "ингредиент", "інгредієнт", "продукты", "продукти", "מרכיבים", "מצרכים", "רכיבים"]
    private static let stepWords = ["direction", "instruction", "method", "preparation", "steps", "how to", "приготовлени", "приготуванн",
                                    "инструкци", "інструкці", "шаги", "кроки", "הכנה", "הוראות"]

    private static let asideWords = ["note", "equipment", "utensil", "storage", "nutrition", "comment"]

    private static func section(for heading: String) -> Section? {
        let text = heading.lowercased()
        if ingredientWords.contains(where: text.contains) { return .ingredients }
        if stepWords.contains(where: text.contains) { return .steps }
        return nil
    }

    private static func read(_ blocks: [FeedHTML.Block], into recipe: inout FeedRecipe) {
        var current = Section.intro
        // A sub-heading such as "For the preparation" must not end the list it sits in.
        var level = 7
        var intro: [String] = []
        var label: String?
        var minutes = 0
        var total: Int?
        for block in blocks {
            switch block {
            case .image(let source):
                if recipe.image == nil { recipe.image = secureURL(source, base: recipe.link) }
            case .heading(let depth, let text):
                label = nil
                if let next = section(for: text), depth <= level || current == .intro || current == .other {
                    current = next; level = depth
                } else if depth <= level, current == .steps || current == .ingredients && asideWords.contains(where: text.lowercased().contains) {
                    current = .other; level = depth
                }
            case .paragraph(let text):
                switch current {
                case .intro: intro.append(text)
                case .steps:
                    if text.hasSuffix(":") { label = text } else { recipe.steps.append(joined(&label, text)) }
                case .ingredients, .other: break
                }
            case .item(let text):
                switch current {
                case .intro:
                    if let time = FeedDuration.minutes(in: text) {
                        if text.lowercased().contains("total") { total = time } else { minutes += time }
                    }
                    else if let count = FeedDuration.servings(in: text) { recipe.servings = count }
                    else { intro.append(text) }
                case .ingredients: recipe.ingredients.append(text)
                case .steps: recipe.steps.append(joined(&label, text))
                case .other: break
                }
            }
        }
        recipe.minutes = total ?? (minutes > 0 ? minutes : nil)
        recipe.intro = intro.joined(separator: "\n\n")
        recipe.ingredients = Array(recipe.ingredients.prefix(80))
        recipe.steps = Array(recipe.steps.prefix(80))
    }

    private static func joined(_ label: inout String?, _ text: String) -> String {
        defer { label = nil }
        return label.map { "\($0) \(text)" } ?? text
    }
}

enum FeedDuration {
    /// Minutes from "Prep time: 1 h 20 min". A range counts by its longer end.
    static func minutes(in text: String) -> Int? {
        let lower = text.lowercased()
        guard ["time", "время", "час приготування", "זמן"].contains(where: lower.contains) else { return nil }
        var total = 0.0
        for match in lower.matches(of: #/(\d+(?:[.,]\d+)?)\s*(hours?|hrs?|h|часа?|час[а-я]*|годин[а-яі]*|год|שעות|שעה|minutes?|mins?|m|мин[а-я]*|хв[а-я]*|דקות)(?![a-zа-я])/#) {
            guard let value = Double(match.1.replacingOccurrences(of: ",", with: ".")) else { continue }
            let isHours = ["h", "ч", "г", "ש"].contains(String(match.2.prefix(1)))
            total += isHours ? value * 60 : value
        }
        return total > 0 && total <= 10_080 ? Int(total.rounded()) : nil
    }

    static func servings(in text: String) -> Int? {
        let lower = text.lowercased()
        guard ["serving", "serves", "yield", "порци", "порці", "מנות"].contains(where: lower.contains),
              let match = lower.firstMatch(of: #/\d+/#), let count = Int(match.0), (1...100).contains(count) else { return nil }
        return count
    }
}

private final class FeedXMLReader: NSObject, XMLParserDelegate {
    struct Item {
        var title = "", link = "", guid = "", summary = "", content = "", image = ""
    }

    private(set) var items: [Item] = []
    private(set) var title = ""
    private(set) var isFeed = false
    private var item: Item?
    private var text = ""
    private var depth = 0
    private var itemDepth = 0

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        depth += 1
        text = ""
        if depth == 1 { isFeed = ["rss", "feed", "rdf:RDF"].contains(name) }
        guard isFeed else { parser.abortParsing(); return }
        switch name {
        case "item", "entry":
            item = Item(); itemDepth = depth
        case "link":
            // Atom keeps the address in an attribute.
            if let href = attributes["href"], ["alternate", nil].contains(attributes["rel"]), item?.link.isEmpty == true { item?.link = href }
        case "enclosure", "media:content", "media:thumbnail":
            if let url = attributes["url"], item?.image.isEmpty == true,
               attributes["type"]?.hasPrefix("image") ?? (attributes["medium"] == "image" || name == "media:thumbnail") { item?.image = url }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA data: Data) { text += String(decoding: data, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        defer { depth -= 1; text = "" }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item != nil else {
            if name == "title", title.isEmpty { title = value }
            return
        }
        if depth == itemDepth, let finished = item {
            items.append(finished); item = nil
            if items.count >= RecipeFeedParser.maximumItems { parser.abortParsing() }
            return
        }
        guard depth == itemDepth + 1 else { return }
        switch name {
        case "title": item?.title = value
        case "link": if !value.isEmpty { item?.link = value }
        case "guid", "id": item?.guid = value
        case "description", "summary": item?.summary = value
        case "content:encoded", "content": item?.content = value
        default: break
        }
    }
}

/// A small reader for the simple HTML of a feed: headings, paragraphs, list items
/// and pictures. Scripts, styles and all other markup are dropped, never executed.
enum FeedHTML {
    enum Block: Equatable {
        case heading(Int, String), paragraph(String), item(String), image(String)
    }

    static func blocks(_ html: String) -> [Block] {
        var result: [Block] = []
        var buffer = ""
        var heading: Int?
        var listDepth = 0
        var hidden: String?
        func flush() {
            let text = collapse(decode(buffer))
            buffer = ""
            guard !text.isEmpty else { return }
            if let heading { result.append(.heading(heading, text)) }
            else if listDepth > 0 { result.append(.item(text)) }
            else { result.append(.paragraph(text)) }
        }
        var rest = Substring(html)
        while let open = rest.firstIndex(of: "<") {
            if hidden == nil { buffer += rest[..<open] }
            rest = rest[open...]
            if rest.hasPrefix("<!--") {
                guard let end = rest.range(of: "-->") else { rest = ""; break }
                rest = rest[end.upperBound...]
                continue
            }
            guard let close = rest.firstIndex(of: ">") else { rest = ""; break }
            let tag = rest[rest.index(after: open)..<close]
            rest = rest[rest.index(after: close)...]
            let isEnd = tag.first == "/"
            let name = tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber }.lowercased()
            if let waiting = hidden {
                if isEnd, name == waiting { hidden = nil }
                continue
            }
            switch name {
            case "script", "style", "iframe", "form":
                if !isEnd, tag.last != "/" { hidden = name }
            case "h1", "h2", "h3", "h4", "h5", "h6":
                flush()
                heading = isEnd ? nil : Int(name.suffix(1))
            case "li":
                flush()
                listDepth = isEnd ? max(0, listDepth - 1) : listDepth + 1
            case "p", "ul", "ol", "div", "br", "hr", "blockquote", "section", "table", "tr", "figure":
                flush()
            case "img":
                if let match = tag.firstMatch(of: #/src\s*=\s*["']([^"']+)["']/#) { result.append(.image(decode(String(match.1)))) }
            default: break
            }
        }
        if hidden == nil { buffer += rest }
        flush()
        return result
    }

    static func plain(_ text: String) -> String {
        collapse(blocks(text).compactMap {
            switch $0 {
            case .heading(_, let value), .paragraph(let value), .item(let value): return value
            case .image: return nil
            }
        }.joined(separator: " "))
    }

    private static func collapse(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "deg": "°",
        "frac12": "½", "frac14": "¼", "frac34": "¾", "times": "×", "ndash": "–", "mdash": "—", "hellip": "…",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»", "middot": "·", "bull": "•",
        "eacute": "é", "egrave": "è", "ecirc": "ê", "agrave": "à", "acirc": "â", "aacute": "á", "ntilde": "ñ",
        "ouml": "ö", "uuml": "ü", "auml": "ä", "ccedil": "ç", "icirc": "î", "iacute": "í", "oacute": "ó", "uacute": "ú"
    ]

    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = Substring(text)
        while let start = rest.firstIndex(of: "&") {
            result += rest[..<start]
            rest = rest[rest.index(after: start)...]
            guard let end = rest.prefix(12).firstIndex(of: ";") else { result += "&"; continue }
            let code = String(rest[..<end])
            var value = named[code]
            if value == nil, code.hasPrefix("#") {
                let digits = code.dropFirst()
                let number = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
                value = number.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            }
            guard let value else { result += "&"; continue }
            result += value
            rest = rest[rest.index(after: end)...]
        }
        return result + rest
    }
}

// MARK: - Ingredient lines

/// Turns "1 1/2 cups flour, sifted" into an app ingredient. A measure without an
/// honest weight (a pinch, a can, a handful) leaves the amount empty for the user.
enum FeedIngredient {
    static func parse(_ line: String) -> Ingredient {
        let text = simplified(line)
        var rest = Substring(text)
        let count = takeNumber(&rest)
        // "2 x 400 g cans": the second number is the size of each pack.
        if let count, let match = rest.prefixMatch(of: #/\s*[x×]\s*/#) {
            rest = rest[match.range.upperBound...]
            if let size = takeNumber(&rest), let unit = takeUnit(&rest), case .metric(let name, let factor) = unit {
                return ingredient(rest, amount: count * size * factor, unit: name)
            }
        }
        var measure = count == nil ? nil : takeUnit(&rest)
        // "or 250 g" and "(250 g)" are the source's own metric amount, better than a converted cup.
        if case .metric = measure {} else if let metric = metricAmount(in: text) {
            let isEach = text.range(of: #"\beach\b"#, options: .regularExpression) != nil
            return ingredient(rest, amount: metric.amount * (isEach ? count ?? 1 : 1), unit: metric.unit)
        }
        if case .stick = measure, !rest.contains("butter") { measure = .vague }
        let food = name(rest)
        guard !food.isEmpty else { return PersonalDish.ingredient(named: line, amount: nil, unit: "г") }
        if food == "Чеснок", let count, text.contains("clove") {
            return PersonalDish.ingredient(named: food, amount: count * 3, unit: "г")
        }
        guard let count else { return PersonalDish.ingredient(named: food, amount: nil, unit: "г") }
        switch measure {
        case .metric(let unit, let factor): return PersonalDish.ingredient(named: food, amount: rounded(count * factor), unit: unit)
        case .spoon(let unit): return PersonalDish.ingredient(named: food, amount: count, unit: unit)
        case .cup:
            if let grams = gramsPerCup[food] { return PersonalDish.ingredient(named: food, amount: rounded(count * grams), unit: "г") }
            return PersonalDish.ingredient(named: food, amount: rounded(count * 240), unit: "мл")
        case .stick: return PersonalDish.ingredient(named: food, amount: rounded(count * 113), unit: "г")
        case .piece: return PersonalDish.ingredient(named: food, amount: count, unit: "шт.")
        case .vague: return PersonalDish.ingredient(named: food, amount: nil, unit: "г")
        case nil: return PersonalDish.ingredient(named: food, amount: count, unit: "шт.")
        }
    }

    private enum Measure { case metric(String, Double), spoon(String), cup, stick, piece, vague }

    private static let units: [String: Measure] = {
        var map: [String: Measure] = [:]
        func add(_ names: String, _ measure: Measure) { names.split(separator: " ").forEach { map[String($0)] = measure } }
        add("g gr gm gms gram grams г гр", .metric("г", 1))
        add("kg kilo kilos kilogram kilograms кг", .metric("г", 1000))
        add("oz ounce ounces", .metric("г", 28.35))
        add("lb lbs pound pounds", .metric("г", 453.6))
        add("ml milliliter milliliters millilitre millilitres мл", .metric("мл", 1))
        add("cl", .metric("мл", 10))
        add("dl", .metric("мл", 100))
        add("l liter liters litre litres л", .metric("мл", 1000))
        add("tbsp tbsps tbs tb tablespoon tablespoons", .spoon("ст. л."))
        add("tsp tsps teaspoon teaspoons", .spoon("ч. л."))
        add("cup cups", .cup)
        add("stick sticks", .stick)
        add("clove cloves", .piece)
        add("pinch pinches dash dashes handful handfuls bunch bunches can cans tin tins jar jars pack packs package packages packet packets tub bag bags slice slices inch inches sprig sprigs stalk stalks rib ribs head heads piece pieces knob drop drops part parts bottle bottles sheet sheets leaf leaves box boxes", .vague)
        return map
    }()

    private static func simplified(_ line: String) -> String {
        var text = line.lowercased()
        for (symbol, value) in ["½": " 1/2", "¼": " 1/4", "¾": " 3/4", "⅓": " 1/3", "⅔": " 2/3", "⅛": " 1/8", "–": "-", "—": "-", "⁄": "/", "’": "'"] {
            text = text.replacingOccurrences(of: symbol, with: value)
        }
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while let word = ["about ", "approx. ", "approximately ", "around ", "~", "- ", "• "].first(where: text.hasPrefix) { text.removeFirst(word.count) }
        return text
    }

    /// Reads "1", "1.5", "1/2", "1 1/2", "1-1/2" or the lower end of "2-3". Returns `nil` and consumes nothing otherwise.
    private static func takeNumber(_ text: inout Substring) -> Double? {
        guard let match = text.prefixMatch(of: #/\s*(?:(\d+)[\s-]+)?(\d+)\s*/\s*(\d+)|\s*(\d+(?:[.,]\d+)?)/#) else { return nil }
        var value: Double?
        if let top = match.2.flatMap({ Double($0) }), let bottom = match.3.flatMap({ Double($0) }), bottom > 0 {
            value = (match.1.flatMap { Double($0) } ?? 0) + top / bottom
        } else if let plain = match.4 { value = Double(plain.replacingOccurrences(of: ",", with: ".")) }
        guard let value, value > 0, value <= 100_000 else { return nil }
        text = text[match.range.upperBound...]
        if let range = text.prefixMatch(of: #/\s*(?:-|to)\s*\d+(?:[.,]\d+|\s*/\s*\d+)?/#) { text = text[range.range.upperBound...] }
        return value
    }

    private static func takeUnit(_ text: inout Substring) -> Measure? {
        if let fluid = text.prefixMatch(of: #/\s*(?:fl\.?|fluid)\s*(?:oz|ounces?)\.?/#) {
            text = text[fluid.range.upperBound...]
            return .metric("мл", 29.57)
        }
        guard let match = text.prefixMatch(of: #/\s*(\p{L}+)\.?/#), let unit = units[String(match.1)] else { return nil }
        text = text[match.range.upperBound...]
        return unit
    }

    private static func metricAmount(in text: String) -> (amount: Double, unit: String)? {
        guard let match = text.firstMatch(of: #/(\d+(?:[.,]\d+)?)\s*(kg|g|grams?|ml|l)\b/#),
              let value = Double(match.1.replacingOccurrences(of: ",", with: ".")), value > 0,
              case .metric(let unit, let factor)? = units[String(match.2)] else { return nil }
        return (value * factor, unit)
    }

    private static func ingredient(_ rest: Substring, amount: Double, unit: String) -> Ingredient {
        PersonalDish.ingredient(named: name(rest), amount: rounded(amount), unit: unit)
    }

    private static func rounded(_ value: Double) -> Double {
        value >= 10 ? value.rounded() : (value * 10).rounded() / 10
    }

    // MARK: Names

    private static func name(_ text: Substring) -> String {
        var value = String(text).replacing(#/\([^)]*\)/#, with: " ")
        value = value.replacing(#/\b(or|about)?\s*\d+(?:[.,]\d+)?\s*(kg|g|grams?|ml|l|oz|lbs?)\b\.?/#, with: " ")
        if let cut = value.firstIndex(where: { ",;:(".contains($0) }) { value = String(value[..<cut]) }
        // "50 g chicory leaves. Pick young ones": the advice after the name is not a food.
        if let stop = value.firstMatch(of: #/(\p{L}{3,})\.\s+\p{L}/#), value[..<stop.1.endIndex].contains(" ") { value = String(value[..<stop.1.endIndex]) }
        for tail in [" to taste", " for ", " plus ", " or ", " - "] {
            if let range = value.range(of: tail) { value = String(value[..<range.lowerBound]) }
        }
        var words = value.split(whereSeparator: { $0.isWhitespace || $0 == "." }).map(String.init)
        while let first = words.first, words.count > 1, ["a", "an", "of"].contains(first) || units[first] != nil { words.removeFirst() }
        let full = words.joined(separator: " ")
        guard !full.isEmpty else { return "" }
        if let known = catalogueName(full) { return known }
        var core = words
        while core.count > 1, let first = core.first, descriptors.contains(first) { core.removeFirst() }
        while core.count > 1, let last = core.last, descriptors.contains(last) { core.removeLast() }
        // Unknown foods keep the source wording: a wrong match would hide an allergen or a price.
        return catalogueName(core.joined(separator: " ")) ?? full.prefix(1).uppercased() + full.dropFirst()
    }

    private static func catalogueName(_ text: String) -> String? {
        let key = singular(text)
        return aliases[key] ?? catalogueNames[key]
    }

    /// The last word without a plural ending, so "tomatoes" and "tomato" meet.
    private static func singular(_ text: String) -> String {
        var words = ProductNames.normalized(text).split(separator: " ").map(String.init)
        guard var last = words.popLast() else { return text }
        if last.hasSuffix("ies"), last.count > 4 { last = last.dropLast(3) + "y" }
        else if last.hasSuffix("oes") { last.removeLast(2) }
        else if last.hasSuffix("leaves") { last = last.dropLast(3) + "f" }
        else if last.hasSuffix("s"), !last.hasSuffix("ss"), last.count > 3 { last.removeLast() }
        return (words + [last]).joined(separator: " ")
    }

    private static let catalogueNames: [String: String] = IngredientCatalog.all.reduce(into: [:]) { map, profile in
        for language in L10n.supportedLanguages {
            map[singular(L10n.translated(profile.name, in: language))] = profile.name
        }
    }

    private static let descriptors: Set<String> = [
        "fresh", "freshly", "chopped", "diced", "minced", "sliced", "grated", "shredded", "crushed", "peeled", "large", "medium",
        "small", "whole", "ripe", "raw", "dried", "dry", "ground", "finely", "roughly", "thinly", "extra", "virgin", "organic",
        "warm", "hot", "cold", "softened", "melted", "unsalted", "salted", "plain", "boneless", "skinless", "frozen", "big",
        "heaping", "level", "cleaned", "washed", "some", "a", "an", "few", "good", "quality", "leaves", "leaf", "cubed", "halved", "boiled", "sweet", "sea", "fine", "coarse", "kosher", "table"
    ]

    /// English food names in their singular form. The value is an app name; the app translates it.
    static let aliases: [String: String] = [
        "flour": "Мука", "all-purpose flour": "Мука", "all purpose flour": "Мука", "wheat flour": "Мука", "white flour": "Мука",
        "plain flour": "Мука", "bread flour": "Мука", "ap flour": "Мука",
        "butter": "Сливочное масло", "unsalted butter": "Сливочное масло", "salted butter": "Сливочное масло",
        "oil": "Растительное масло", "cooking oil": "Растительное масло", "sunflower oil": "Растительное масло",
        "canola oil": "Растительное масло", "neutral oil": "Растительное масло", "extra virgin olive oil": "Оливковое масло",
        "extra-virgin olive oil": "Оливковое масло",
        "egg": "Яйцо", "garlic": "Чеснок", "garlic clove": "Чеснок", "clove garlic": "Чеснок", "clove of garlic": "Чеснок",
        "yellow onion": "Лук", "white onion": "Лук", "red onion": "Лук", "brown onion": "Лук",
        "spring onion": "Зелёный лук", "green onion": "Зелёный лук", "scallion": "Зелёный лук",
        "whole milk": "Молоко", "pepper": "Чёрный перец", "black pepper": "Чёрный перец", "ground black pepper": "Чёрный перец",
        "sea salt": "Соль", "kosher salt": "Соль", "table salt": "Соль",
        "mushroom": "Шампиньоны", "button mushroom": "Шампиньоны", "white mushroom": "Шампиньоны",
        "ground beef": "Мясной фарш", "minced beef": "Мясной фарш", "minced meat": "Мясной фарш", "ground pork": "Мясной фарш",
        "minced chicken": "Куриный фарш", "chicken breast": "Куриное филе", "chicken fillet": "Куриное филе",
        "bell pepper": "Перец сладкий", "red bell pepper": "Перец сладкий", "green bell pepper": "Перец сладкий",
        "yellow bell pepper": "Перец сладкий", "bay leaf": "Лавровый лист", "bayleaf": "Лавровый лист",
        "cilantro": "Кинза", "spaghetti": "Макароны", "macaroni": "Макароны", "penne": "Макароны", "noodle": "Макароны",
        "courgette": "Кабачок", "aubergine": "Баклажан", "oat": "Овсяные хлопья", "oatmeal": "Овсяные хлопья",
        "yogurt": "Йогурт натуральный", "yoghurt": "Йогурт натуральный", "greek yoghurt": "Йогурт греческий",
        "prawn": "Креветки", "beet": "Свёкла", "red lentil": "Чечевица красная", "white rice": "Рис", "basmati rice": "Рис",
        "long grain rice": "Рис", "jasmine rice": "Рис", "feta cheese": "Фета", "mozzarella cheese": "Моцарелла",
        "white wine": "Белое сухое вино", "red wine": "Красное сухое вино", "white cabbage": "Капуста",
        "gherkin": "Солёные огурцы", "pickle": "Солёные огурцы", "smoked paprika": "Паприка", "sweet paprika": "Паприка",
        "spice": "Специи", "raspberry": "Ягоды", "blueberry": "Ягоды", "strawberry": "Ягоды", "walnut": "Грецкие орехи",
        "tangerine": "Мандарин", "pea": "Зелёный горошек", "frozen pea": "Зелёный горошек", "green pea": "Зелёный горошек",
        "sugar": "Сахар", "white sugar": "Сахар", "granulated sugar": "Сахар", "caster sugar": "Сахар",
        "brown sugar": "Коричневый сахар", "powdered sugar": "Сахарная пудра", "icing sugar": "Сахарная пудра",
        "honey": "Мёд", "maple syrup": "Кленовый сироп", "nutmeg": "Мускатный орех", "cumin": "Кумин", "turmeric": "Куркума",
        "thyme": "Тимьян", "rosemary": "Розмарин", "garlic powder": "Чесночный порошок", "onion powder": "Луковый порошок",
        "cayenne pepper": "Кайенский перец", "chili powder": "Порошок чили", "curry powder": "Карри", "baking soda": "Пищевая сода",
        "cornstarch": "Кукурузный крахмал", "corn starch": "Кукурузный крахмал", "yeast": "Дрожжи", "dry yeast": "Дрожжи",
        "instant yeast": "Дрожжи", "active dry yeast": "Дрожжи", "vanilla extract": "Ванильный экстракт", "vanilla": "Ваниль",
        "cream": "Сливки", "heavy cream": "Сливки", "whipping cream": "Сливки", "heavy whipping cream": "Сливки",
        "parmesan": "Пармезан", "parmesan cheese": "Пармезан", "cheddar": "Чеддер", "cheddar cheese": "Чеддер", "ricotta": "Рикотта",
        "tomato sauce": "Томатный соус", "ketchup": "Кетчуп", "worcestershire sauce": "Вустерский соус",
        "chicken stock": "Куриный бульон", "chicken broth": "Куриный бульон", "vegetable broth": "Овощной бульон",
        "vegetable stock": "Овощной бульон", "vinegar": "Уксус", "white vinegar": "Уксус", "dijon mustard": "Горчица",
        "lime": "Лайм", "leek": "Лук-порей", "shallot": "Лук-шалот", "coconut milk": "Кокосовое молоко",
        "peanut butter": "Арахисовая паста", "raisin": "Изюм", "bread crumb": "Панировочные сухари", "breadcrumb": "Панировочные сухари",
        "panko breadcrumb": "Панировочные сухари", "panko": "Панировочные сухари", "bacon": "Бекон", "ham": "Ветчина", "sweet potato": "Батат", "mint": "Мята",
        "cocoa powder": "Какао", "cocoa": "Какао", "chicken": "Курица", "almond": "Миндаль"
    ]

    /// Kitchen averages. The editor shows the converted grams, so they can be corrected.
    private static let gramsPerCup: [String: Double] = [
        "Мука": 125, "Сахар": 200, "Коричневый сахар": 200, "Сахарная пудра": 120, "Рис": 185, "Овсяные хлопья": 90,
        "Сливочное масло": 227, "Сыр": 113, "Пармезан": 100, "Чеддер": 113, "Моцарелла": 113, "Гречка": 170, "Чечевица": 190,
        "Чечевица красная": 190, "Нут": 165, "Ягоды": 145, "Лук": 150, "Морковь": 125, "Томаты": 180, "Томаты черри": 150,
        "Творог": 225, "Йогурт натуральный": 245, "Йогурт греческий": 245, "Сметана": 230, "Шпинат": 30, "Шампиньоны": 70,
        "Грецкие орехи": 100, "Миндаль": 140, "Изюм": 150, "Панировочные сухари": 100, "Мёд": 340, "Какао": 85, "Арахисовая паста": 255,
        "Макароны": 100, "Кукурузный крахмал": 125, "Картофель": 150, "Капуста": 90, "Зелёный горошек": 145, "Зелёный лук": 50, "Петрушка": 30, "Кинза": 20
    ]
}

// MARK: - Connections

/// Feeds the user switched on, with an offline copy of their recipes. The copy can be
/// downloaded again at any time, so it stays out of backups; saved dishes live in the cookbook.
@MainActor
final class RecipeFeedLibrary: ObservableObject {
    static let shared = RecipeFeedLibrary()

    struct Snapshot: Codable {
        var feed: RecipeFeed
        var updatedAt: Date
        var recipes: [FeedRecipe]
        /// Main language of the recipes, so a translation can be offered.
        var language: String? = nil
    }

    enum Phase: Equatable { case idle, loading, failed(String) }

    @Published private(set) var snapshots: [Snapshot] = []
    @Published private(set) var phases: [String: Phase] = [:]

    nonisolated static let maximumBytes = 8_000_000
    private static let staleAfter: TimeInterval = 7 * 86_400
    private let folder: URL?
    private let download: (URL) async throws -> Data

    init(folder: URL? = RecipeFeedLibrary.defaultFolder, download: @escaping (URL) async throws -> Data = RecipeFeedLibrary.fetch) {
        self.folder = folder
        self.download = download
        let files = folder.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        snapshots = files.filter { $0.pathExtension == "json" }.compactMap {
            (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
        }
        sortSnapshots()
    }

    var available: [RecipeFeed] {
        RecipeFeed.builtIn + snapshots.map(\.feed).filter(\.isCustom)
    }
    /// The same dish is often published by both open collections: show it once.
    var recipes: [(feed: RecipeFeed, recipe: FeedRecipe)] {
        var seen = Set<String>()
        return snapshots.flatMap { snapshot in snapshot.recipes.map { (snapshot.feed, $0) } }
            .filter { seen.insert(ProductNames.normalized($0.1.title)).inserted }
    }

    func snapshot(_ id: String) -> Snapshot? { snapshots.first { $0.feed.id == id } }
    func isConnected(_ id: String) -> Bool { snapshot(id) != nil }
    func phase(_ id: String) -> Phase { phases[id] ?? .idle }

    @discardableResult
    func connect(_ feed: RecipeFeed) async -> Bool {
        guard phase(feed.id) != .loading else { return false }
        phases[feed.id] = .loading
        do {
            let data = try await download(feed.feed)
            let (parsed, language) = try await Task.detached(priority: .userInitiated) {
                let parsed = try RecipeFeedParser.parse(data)
                return (parsed, Self.language(of: parsed.recipes))
            }.value
            guard !parsed.recipes.isEmpty else { throw RecipeFeedParser.Failure.notAFeed }
            var named = feed
            if feed.isCustom, let title = parsed.title { named.title = String(title.prefix(80)) }
            let snapshot = Snapshot(feed: named, updatedAt: .now, recipes: parsed.recipes, language: language)
            try save(snapshot)
            snapshots.removeAll { $0.feed.id == feed.id }
            snapshots.append(snapshot)
            sortSnapshots()
            phases[feed.id] = .idle
            return true
        } catch is RecipeFeedParser.Failure {
            phases[feed.id] = .failed(L10n.text("По этой ссылке нет ленты RSS с рецептами."))
        } catch {
            phases[feed.id] = .failed(L10n.text("Не удалось загрузить ленту. Проверьте интернет и попробуйте снова."))
        }
        return false
    }

    func disconnect(_ id: String) {
        if let snapshot = snapshot(id), let file = file(for: snapshot.feed) { try? FileManager.default.removeItem(at: file) }
        snapshots.removeAll { $0.feed.id == id }
        phases[id] = nil
    }

    /// Weekly refresh, only while the user is looking at the recipes.
    func refreshStale(now: Date = .now) async {
        for snapshot in snapshots where now.timeIntervalSince(snapshot.updatedAt) > Self.staleAfter { await connect(snapshot.feed) }
    }
    func refreshAll() async {
        for snapshot in snapshots { await connect(snapshot.feed) }
    }

    private func sortSnapshots() {
        let order = RecipeFeed.builtIn.map(\.id)
        snapshots.sort { (order.firstIndex(of: $0.feed.id) ?? order.count, $0.feed.title) < (order.firstIndex(of: $1.feed.id) ?? order.count, $1.feed.title) }
    }

    private func file(for feed: RecipeFeed) -> URL? {
        let digest = SHA256.hash(data: Data(feed.id.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder?.appendingPathComponent(String(digest.prefix(32)) + ".json")
    }

    private func save(_ snapshot: Snapshot) throws {
        guard var folder, let file = file(for: snapshot.feed) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
    }

    nonisolated static func language(of recipes: [FeedRecipe]) -> String? {
        let sample = recipes.prefix(20).map { ([$0.title] + $0.steps.prefix(3)).joined(separator: ". ") }.joined(separator: "\n")
        return NLLanguageRecognizer.dominantLanguage(for: sample)?.rawValue
    }

    nonisolated static var defaultFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("RecipeFeeds", isDirectory: true)
    }

    /// No cookies, no cache, no account data: the site sees an ordinary anonymous request.
    nonisolated static func fetch(_ url: URL) async throws -> Data {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 90
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), http.url?.scheme == "https",
              http.expectedContentLength <= Int64(maximumBytes) else { throw URLError(.badServerResponse) }
        var data = Data()
        data.reserveCapacity(max(0, Int(http.expectedContentLength)))
        for try await byte in bytes {
            data.append(byte)
            if data.count > maximumBytes { throw URLError(.dataLengthExceedsMaximum) }
        }
        return data
    }
}
