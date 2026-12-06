import Foundation

/// One thing a cook does inside a recipe step, read from the authored sentence:
/// what kind of work it is, how hot the stove is, how long it takes and how to
/// tell it is done. The cooking screen draws each action as its own row, so a
/// long paragraph turns into a short list a cook can follow at the stove.
struct StepAction: Hashable {
    enum Kind: String, CaseIterable {
        case prep, cut, shape, wash, mix, pour, fry, boil, simmer, bake, season, cool, rest, serve, other
        /// «Если соус выкипел, подлейте…» — advice for when things go off plan.
        case tip
        /// «Гуляш готов, когда…» — how the whole step is judged done.
        case done
    }

    enum Heat: Int, Comparable {
        case lowest, low, medium, high
        static func < (lhs: Heat, rhs: Heat) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    struct Duration: Hashable {
        enum Unit { case seconds, minutes, hours }
        /// The number as the step writes it, «1,5–2» or «5–6».
        let value: String
        let unit: Unit
    }

    var kind: Kind
    /// The instruction itself, without the «пока …» clause.
    var text: String
    var heat: Heat?
    var temperature: String?
    var durations: [Duration] = []
    var interval: Duration?
    /// «Пока со всех сторон не появится корочка».
    var doneWhen: String?
}

enum StepReader {
    /// Splits a step into actions: one per sentence or «;» clause.
    static func actions(in step: String, language: String) -> [StepAction] {
        var result: [StepAction] = []
        for clause in clauses(keepTogether(step), language: language) {
            if isDoneClause(clause, language: language) {
                result.append(StepAction(kind: .done, text: capitalized(clause)))
                continue
            }
            if isTipClause(clause, language: language) {
                result.append(StepAction(kind: .tip, text: capitalized(clause)))
                continue
            }
            if isDurationNote(clause, language: language), let last = result.indices.last, result[last].kind != .tip, result[last].kind != .done {
                let times = durations(in: clause, language: language).durations
                if result[last].durations.isEmpty { result[last].durations = times }
                continue
            }
            let (main, done) = splitDone(clause, language: language)
            var action = StepAction(kind: kind(of: main, language: language), text: capitalized(main))
            action.heat = heat(in: main, language: language)
            action.temperature = temperature(in: main)
            let times = durations(in: main, language: language)
            action.durations = times.durations
            action.interval = times.interval
            action.doneWhen = done.map(capitalized)
            result.append(action)
        }
        return result
    }

    /// Index of the action that first names a product, so its amount sits next to
    /// the work it is used in. `source` is the Russian catalogue name.
    static func actionIndex(for name: String, source: String, in actions: [StepAction]) -> Int? {
        let stems = nameStems(name) + nameStems(source) + aliases(for: source)
        guard !stems.isEmpty else { return nil }
        return actions.firstIndex { action in
            guard action.kind != .done else { return false }
            let words = tokens(action.text + " " + (action.doneWhen ?? ""))
            return words.contains { word in stems.contains { word.hasPrefix($0) } }
        }
    }

    /// Ranges of the numbers a cook acts on — minutes, centimetres, degrees —
    /// so the sentence can show them a little bolder.
    static func emphasis(in text: String) -> [Range<String.Index>] {
        let units = "(?:минут\\w*|мин\\.?|час\\w*|секунд\\w*|сек\\.?|хвилин\\w*|хв\\.?|годин\\w*|minutes?|mins?|hours?|hrs?|seconds?|secs?|см|мм|cm|mm|°\\s*[CС]?)"
        let pattern = number + "\\s*" + units + "(?![\\p{L}])"
        return matches(pattern, in: text).map(\.range)
    }

    // MARK: - Clauses

    private static let number = "\\d+(?:[.,]\\d+)?(?:[\\s\\u2060]*[–-][\\s\\u2060]*\\d+(?:[.,]\\d+)?)?"

    /// «2–3 см» and «5–6 минут» never break across lines: word joiners around
    /// the dash and a no-break space before the unit.
    private static func keepTogether(_ text: String) -> String {
        var result = text
        for (pattern, template) in [("(\\d)\\s*([–-])\\s*(?=\\d)", "$1\u{2060}–\u{2060}"),
                                    ("(\\d)\\s+(?=(?:см|мм|cm|mm|°|минут|мин|час|секунд|хвилин|хв|годин|minute|min|hour|second))", "$1\u{00A0}")] {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: template)
        }
        return result
    }

    private static func clauses(_ step: String, language: String) -> [String] {
        let sentences = split(step, pattern: "(?<=[.!?…])\\s+(?=[\\p{Lu}\\p{Hebrew}\\d])")
        var parts: [String] = []
        for sentence in sentences {
            for clause in split(sentence, pattern: ";\\s+") {
                parts.append(contentsOf: splitThen(clause, language: language))
            }
        }
        return parts.map(trimmed).filter { !$0.isEmpty }
    }

    /// «…, пока края не зарумянятся, затем посыпьте зеленью» is two actions.
    private static func splitThen(_ clause: String, language: String) -> [String] {
        let pattern: String
        switch language {
        case "en": pattern = ",\\s+(?:and\\s+)?then\\s+"
        case "uk": pattern = ",\\s+(?:а\\s+)?(?:потім|після чого)\\s+"
        case "he": pattern = ",\\s+(?:ואז|לאחר מכן)\\s+"
        default: pattern = ",\\s+(?:а\\s+)?(?:затем|после чего|потом)\\s+"
        }
        return split(clause, pattern: pattern)
    }

    private static func isDoneClause(_ clause: String, language: String) -> Bool {
        let head = tokens(clause).prefix(6).joined(separator: " ")
        switch language {
        case "en":
            return firstMatch("^(?:\\S+\\s+){0,4}(?:is|are)\\s+(?:done|ready|cooked)\\s+when\\b", in: clause.lowercased()) != nil
        case "uk":
            return head.contains("готов") && firstMatch("готов\\p{L}*,?\\s+коли\\b", in: clause.lowercased()) != nil
        case "he":
            return firstMatch("מוכנ\\p{L}*\\s+(?:כאשר|כש)", in: head) != nil
        default:
            return head.contains("готов") && firstMatch("готов\\p{L}*,?\\s+когда\\b", in: clause.lowercased()) != nil
        }
    }

    /// «Это займёт 3–4 минуты» only times the action before it.
    private static func isDurationNote(_ clause: String, language: String) -> Bool {
        let head = tokens(clause).prefix(3)
        let stems: [String]
        switch language {
        case "en": stems = ["takes", "take"]
        case "uk": stems = ["займе", "забере", "піде"]
        case "he": stems = ["ייקח", "תיקח"]
        default: stems = ["займ", "уйд"]
        }
        return head.contains { word in stems.contains { word.hasPrefix($0) } } && tokens(clause).count <= 7
            && !durations(in: clause, language: language).durations.isEmpty
    }

    private static func isTipClause(_ clause: String, language: String) -> Bool {
        let first = tokens(clause).first ?? ""
        switch language {
        case "en": return first == "if"
        case "uk": return first == "якщо"
        case "he": return first == "אם"
        default: return first == "если"
        }
    }

    /// Cuts off «…, пока со всех сторон не появится корочка». A «пока» clause that
    /// says nothing about a change («пока духовка греется») stays in the text.
    private static func splitDone(_ clause: String, language: String) -> (String, String?) {
        let pattern: String
        switch language {
        case "en": pattern = ",?\\s+until\\s+"
        case "uk": pattern = ",\\s+(?:поки|доки)\\s+"
        case "he": pattern = ",?\\s+עד(?=\\s+[של])"
        default: pattern = ",\\s+пока\\s+"
        }
        guard let match = firstMatch(pattern, in: clause) else { return (clause, nil) }
        let main = String(clause[..<match.range.lowerBound])
        let rest = String(clause[match.range.lowerBound...]).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        if language == "ru" || language == "uk" {
            let firstPart = rest.split(separator: ",", maxSplits: 1).first.map(String.init) ?? rest
            guard tokens(firstPart).contains("не") else { return (clause, nil) }
        }
        guard !tokens(main).isEmpty else { return (clause, nil) }
        return (main, rest)
    }

    // MARK: - What kind of work

    private static let heatKinds: [(StepAction.Kind, [String])] = [
        (.bake, ["запекай", "запеки", "запечь", "запеч", "выпекай", "выпеки", "пеките", "испеки", "запікай", "випікай", "спечі", "bake", "roast", "grill"]),
        (.fry, ["обжар", "жарь", "жарит", "поджар", "подсуш", "підсуш", "подрум", "пассер", "смажте", "смажи", "обсмаж", "підсмаж", "підрум", "fry", "brown", "sear", "saute", "sauté", "toast"]),
        (.simmer, ["туш", "потуш", "томит", "томите", "томіт", "тушк", "simmer", "stew", "braise"]),
        (.boil, ["вари", "варит", "свари", "провар", "довед", "кипят", "вскипят", "звар", "доведі", "закип", "boil", "poach", "blanch"])
    ]

    private static let otherKinds: [(StepAction.Kind, [String])] = [
        (.cut, ["нареж", "нарез", "пореж", "нашинк", "натр", "натир", "измельч", "наріж", "поріж", "подрібн", "очист", "почист", "разреж", "розріж", "разбер", "розбер", "раздав", "поруб", "наруб", "нашат", "ріж", "cut", "slice", "chop", "dice", "grate", "mince", "peel", "trim", "halve", "quarter"]),
        (.shape, ["скат", "сформ", "формуй", "расплющ", "слеп", "вылеп", "скач", "сліп", "розплющ", "розкач", "раскат", "shape", "form", "roll", "flatten"]),
        (.prep, ["застел", "выстел", "отожм", "віджм", "line", "grease", "squeeze"]),
        (.wash, ["промой", "помой", "ополосн", "замоч", "промий", "помий", "сполосн", "замоч", "обсуш", "pat", "откин", "слей", "відкин", "злий", "rinse", "wash", "soak", "drain", "strain"]),
        (.pour, ["влей", "залей", "налей", "подлей", "долей", "влий", "залий", "налий", "підлий", "долий", "pour"]),
        (.season, ["посол", "подсол", "поперч", "приправ", "посол", "посоліть", "посолі", "поперчі", "season", "salt"]),
        (.mix, ["перемеш", "смеш", "взбей", "взбив", "вмеша", "размеша", "разомн", "добав", "всып", "разбей", "розбий", "разотр", "розітр", "пюрир", "пробей", "разрыхл", "розпуш", "crack", "blend", "blitz", "pulse", "fluff", "переміш", "змішай", "змішайте", "збий", "вмішай", "розім", "додай", "додайте", "всип", "mix", "stir", "whisk", "add", "combine", "fold", "mash", "beat"]),
        (.cool, ["холодильн", "fridge", "остуд", "охлад", "остыт", "охолод", "остигн", "cool", "chill", "refrigerat"]),
        (.rest, ["размороз", "розмороз", "thaw", "оставь", "дайте", "постоя", "залиш", "дайте", "rest", "leave", "let"]),
        (.serve, ["подав", "подай", "разлож", "посып", "укра", "полей", "розклад", "посип", "приклад", "полий", "намаж", "намаст", "распредел", "розподіл", "serve", "spread", "top", "layer", "plate", "sprinkle", "garnish", "drizzle", "divide"])
    ]

    private static func kind(of text: String, language: String) -> StepAction.Kind {
        let words = tokens(text)
        func has(_ stems: [String]) -> Bool { words.contains { word in stems.contains { word.hasPrefix($0) } } }
        if language == "he" {
            if has(["אפו", "לאפות", "בתנור", "תנור"]) { return .bake }
            if has(["טגנו", "לטגן", "במחבת", "מחבת"]) { return .fry }
            if has(["הרתיחו", "לרתיחה", "לבשל", "בשלו"]) { return .boil }
            if has(["חתכו", "קצצו", "פרסו", "קלפו"]) { return .cut }
            if has(["שטפו", "לשטוף"]) { return .wash }
            if has(["ערבבו", "הוסיפו", "טרפו"]) { return .mix }
            if has(["הגישו", "להגיש"]) { return .serve }
        }
        if has(["термометр", "thermometer"]) { return .done }
        func position(_ stems: [String]) -> Int? { words.firstIndex { word in stems.contains { word.hasPrefix($0) } } }
        if let heated = heatKinds.compactMap({ kind, stems in position(stems).map { (kind, $0) } }).min(by: { $0.1 < $1.1 }) {
            return heated.0
        }
        if has(["духовк", "духовц", "oven"]) { return .bake }
        let pans = ["сковород", "сковор", "пательн", "skillet", "pan", "wok"]
        let warm = ["разогре", "нагре", "розігрі", "нагрі", "heat"]
        if has(warm) && has(pans) { return .fry }
        if let best = otherKinds.compactMap({ kind, stems in position(stems).map { (kind, $0) } }).min(by: { $0.1 < $1.1 }) {
            return best.0
        }
        if has(["готов", "готуй", "cook"]) { return .boil }
        if has(["тарел", "тарілк", "plate", "bowl"]) { return .serve }
        if heat(in: text, language: language) != nil { return .boil }
        return .other
    }

    // MARK: - Heat, temperature, time

    static func heat(in text: String, language: String) -> StepAction.Heat? {
        let lower = text.lowercased()
        var found: [(StepAction.Heat, String.Index)] = []
        switch language {
        case "he":
            let levels: [(String, StepAction.Heat)] = [("נמוכה מאוד", .lowest), ("נמוכה", .low),
                                                       ("בינונית", .medium), ("גבוהה", .high)]
            for (word, level) in levels {
                let suffix = level == .low ? "(?!\\s+מאוד)" : ""
                for match in matches("(?:אש|להבה)\\s+" + word + suffix, in: lower) {
                    found.append((level, match.range.lowerBound))
                }
            }
        case "en":
            let pattern = "\\b(lowest|medium[- ]high|medium[- ]low|medium|low|high|gentle)(?=\\s+(?:heat|setting|flame|gas))|\\bto\\s+(?:the\\s+)?(lowest|low|medium|high)\\b"
            for match in matches(pattern, in: lower) {
                let word = match.groups.compactMap { $0 }.first ?? ""
                let level: StepAction.Heat
                switch word {
                case "lowest": level = .lowest
                case "low", "medium-low", "medium low", "gentle": level = .low
                case "medium": level = .medium
                default: level = .high
                }
                found.append((level, match.range.lowerBound))
            }
        case "uk":
            let pattern = "\\b(?:на|до)\\s+(найслабш|мінімальн|слабк|середн|помірн|сильн|максимальн)\\p{L}*"
            for match in matches(pattern, in: lower) where aboutFlame(match.range, in: lower, stems: ["вогн", "вогон", "вогні"]) {
                let stem = match.groups.compactMap { $0 }.first ?? ""
                let level: StepAction.Heat
                switch stem {
                case "найслабш", "мінімальн": level = .lowest
                case "слабк", "мал": level = .low
                case "середн", "помірн": level = .medium
                default: level = .high
                }
                found.append((level, match.range.lowerBound))
            }
        default:
            let pattern = "\\b(?:на|до)\\s+(сам\\p{L}*\\s+)?(слаб|минимальн|средн|умеренн|сильн|максимальн)\\p{L}*"
            for match in matches(pattern, in: lower) where aboutFlame(match.range, in: lower, stems: ["огн", "огон"]) {
                let most = match.groups.first.map { $0 != nil } ?? false
                let stem = match.groups.count > 1 ? (match.groups[1] ?? "") : ""
                let level: StepAction.Heat
                switch stem {
                case "слаб": level = most ? .lowest : .low
                case "минимальн": level = .lowest
                case "средн", "умеренн": level = .medium
                default: level = .high
                }
                found.append((level, match.range.lowerBound))
            }
        }
        return found.max { $0.1 < $1.1 }?.0
    }

    /// «на средней тёрке» is not a heat level: the flame has to be named right
    /// after the level or shortly before it («убавьте огонь до слабого»).
    private static func aboutFlame(_ range: Range<String.Index>, in text: String, stems: [String]) -> Bool {
        let after = tokens(String(text[range.upperBound...])).first ?? ""
        if stems.contains(where: { after.hasPrefix($0) }) { return true }
        let before = tokens(String(text[..<range.lowerBound])).suffix(3)
        return before.contains { word in stems.contains { word.hasPrefix($0) } }
    }

    static func temperature(in text: String) -> String? {
        guard let match = firstMatch("(\\d{2,3})\\s*(?:°\\s*[CС]?|מעלות)", in: text),
              let degrees = match.groups.first ?? nil else { return nil }
        return "\(degrees) °C"
    }

    static func durations(in text: String, language: String) -> (durations: [StepAction.Duration], interval: StepAction.Duration?) {
        let units: [(String, StepAction.Duration.Unit)]
        let every: String
        let before: String
        switch language {
        case "en":
            units = [("minutes?|mins?", .minutes), ("hours?|hrs?", .hours), ("seconds?|secs?", .seconds)]
            every = "every"
            before = "^\\s+before\\b"
        case "uk":
            units = [("хвилин\\p{L}*|хв\\.?", .minutes), ("годин\\p{L}*", .hours), ("секунд\\p{L}*|сек\\.?", .seconds)]
            every = "кожн\\p{L}*"
            before = "^\\s+до\\s+кін"
        case "he":
            units = [("דקה|דקות", .minutes), ("שעה|שעות", .hours), ("שנייה|שניה|שניות", .seconds)]
            every = "כל"
            before = "^\\s+לפני"
        default:
            units = [("минут\\p{L}*|мин\\.?", .minutes), ("час(?:а|ов)?(?![\\p{L}])|ч\\.", .hours), ("секунд\\p{L}*|сек\\.?", .seconds)]
            every = "кажд\\p{L}*"
            before = "^\\s+до\\s+кон"
        }
        var found: [(StepAction.Duration, String.Index)] = []
        var interval: StepAction.Duration?
        for (unitPattern, unit) in units {
            let extra = language == "en" ? "(?:(?:more|extra|further)\\s+)?" : ""
            for match in matches("(?:(\\p{L}+)\\s+)?(" + number + ")\\s*" + extra + "(?:" + unitPattern + ")(?![\\p{L}])", in: text) {
                let previous = (match.groups.first ?? nil)?.lowercased() ?? ""
                let value = (match.groups.count > 1 ? match.groups[1] : nil) ?? ""
                let duration = StepAction.Duration(value: value.replacingOccurrences(of: "-", with: "–")
                    .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{2060}", with: "")
                    .replacingOccurrences(of: "\u{00A0}", with: ""), unit: unit)
                let after = String(text[match.range.upperBound...])
                if firstMatch("^" + every + "$", in: previous) != nil {
                    interval = interval ?? duration
                } else if ["за", "in"].contains(previous) && language != "en" || firstMatch(before, in: after) != nil {
                    continue
                } else {
                    found.append((duration, match.range.lowerBound))
                }
            }
        }
        return (found.sorted { $0.1 < $1.1 }.map(\.0), interval)
    }

    // MARK: - Products

    private static func aliases(for source: String) -> [String] {
        switch ProductNames.canonical(source) {
        case ProductNames.canonical("Соль"): return ["посол", "подсол", "посолі", "salt", "сіл", "солі"]
        case ProductNames.canonical("Чёрный перец"): return ["поперч", "pepper", "перц", "перч"]
        case ProductNames.canonical("Вода"): return ["кипят", "кип’ят", "окроп"]
        case ProductNames.canonical("Растительное масло"), ProductNames.canonical("Оливковое масло"): return ["масл", "олі", "oil"]
        case ProductNames.canonical("Яйцо"): return ["яйц", "яиц", "яєц", "egg"]
        default: return []
        }
    }

    /// Stem of the first word of a product name: «говядина» finds «говядину».
    private static func nameStems(_ name: String) -> [String] {
        guard let word = tokens(name).first(where: { $0.count >= 3 }) else { return [] }
        let count = word.count
        let keep = count >= 6 ? count - 2 : count >= 4 ? count - 1 : count
        return [String(word.prefix(keep))]
    }

    // MARK: - Text helpers

    static func tokens(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "’", with: "").replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "ʼ", with: "")
            .split { !$0.isLetter }.map(String.init)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".;,")))
    }

    private static func capitalized(_ text: String) -> String {
        let clean = trimmed(text)
        guard let first = clean.first else { return clean }
        return first.uppercased() + clean.dropFirst()
    }

    private struct Match {
        let range: Range<String.Index>
        let groups: [String?]
    }

    private static func matches(_ pattern: String, in text: String) -> [Match] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
            guard let range = Range(result.range, in: text) else { return nil }
            let groups: [String?] = (1..<max(1, result.numberOfRanges)).map { index in
                Range(result.range(at: index), in: text).map { String(text[$0]) }
            }
            return Match(range: range, groups: groups)
        }
    }

    private static func firstMatch(_ pattern: String, in text: String) -> Match? {
        matches(pattern, in: text).first
    }

    private static func split(_ text: String, pattern: String) -> [String] {
        var parts: [String] = []
        var start = text.startIndex
        for match in matches(pattern, in: text) {
            parts.append(String(text[start..<match.range.lowerBound]))
            start = match.range.upperBound
        }
        parts.append(String(text[start...]))
        return parts
    }
}
