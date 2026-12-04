import Foundation

enum BodyMetric: String, Codable, CaseIterable, Identifiable {
    case weight, chest, waist, abdomen, hips, leftArm, rightArm, thigh
    case leftThigh, rightThigh, leftCalf, rightCalf

    var id: String { rawValue }
    var title: String {
        switch self {
        case .weight: "Вес"
        case .chest: "Грудь"
        case .waist: "Талия"
        case .abdomen: "Живот"
        case .hips: "Бёдра"
        case .leftArm: "Левая рука"
        case .rightArm: "Правая рука"
        case .thigh: "Бедро без стороны"
        case .leftThigh: "Левое бедро"
        case .rightThigh: "Правое бедро"
        case .leftCalf: "Левая голень"
        case .rightCalf: "Правая голень"
        }
    }

    var unit: String { L10n.text(self == .weight ? "кг" : "см") }
    var range: ClosedRange<Double> { self == .weight ? 10...500 : 5...400 }
    static var circumferenceMetrics: [Self] { allCases.filter { $0 != .weight } }
    static var newCircumferenceMetrics: [Self] { circumferenceMetrics.filter { $0 != .thigh } }

    var tapePlacement: String? {
        switch self {
        case .weight: nil
        case .chest: "По линии наиболее выступающей части груди. Держите ленту горизонтально."
        case .waist: "Посередине между нижним ребром и верхним краем тазовой кости."
        case .abdomen: "Вокруг живота на уровне пупка. Стойте прямо и дышите спокойно."
        case .hips: "По самой широкой линии бёдер и ягодиц, стопы вместе."
        case .leftArm, .rightArm: "Посередине между плечом и локтем. Рука свободно опущена."
        case .thigh: nil
        case .leftThigh, .rightThigh: "В середине верхней части ноги. Повторяйте замер на той же высоте."
        case .leftCalf, .rightCalf: "Вокруг самой широкой части икры."
        }
    }

    func parse(_ input: String) -> Double? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(value), range.contains(amount) else { return nil }
        return amount
    }

    var invalidAmountMessage: String {
        L10n.format("Проверьте «%@»: от %@ до %@.", L10n.text(title), text(range.lowerBound), text(range.upperBound))
    }

    func text(_ value: Double, signed: Bool = false) -> String {
        let rounded = (value * 10).rounded() / 10
        let number = (rounded == 0 ? 0 : rounded).formatted(.number
            .locale(Locale(identifier: L10n.languageCode)).precision(.fractionLength(0...1)))
        return (signed && rounded > 0 ? "+" : "") + number + " " + unit
    }
}

struct BodyMetricTrend {
    struct Point: Identifiable {
        let id: String
        let date: Date
        let value: Double
    }

    let points: [Point]

    init(metric: BodyMetric, entries: [BodyMeasurement]) {
        points = entries.compactMap { entry in
            entry[metric].map { Point(id: entry.id, date: entry.measuredAt, value: $0) }
        }
    }

    var change: Double? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        return last.value - first.value
    }
}

enum BodyChange: Equatable {
    case increased, decreased, stable

    init(_ difference: Double) {
        if difference >= 0.05 { self = .increased }
        else if difference <= -0.05 { self = .decreased }
        else { self = .stable }
    }

    var symbol: String {
        switch self {
        case .increased: "arrow.up.right"
        case .decreased: "arrow.down.right"
        case .stable: "equal"
        }
    }

    func matchesWeightGoal(_ member: FamilyMember) -> Bool? {
        guard !member.hidesEnergyNumbers, (member.ageYears ?? 0) >= 18, self != .stable else { return nil }
        switch member.goal {
        case "Снижение": return self == .decreased
        case "Набор": return self == .increased
        default: return nil
        }
    }
}

struct BodyMeasurement: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var memberID: String
    var measuredAt: Date
    // Older versions stored only kilograms using the same key.
    var kilograms: Double? = nil
    var circumferences: [String: Double]? = nil
    var note = ""

    subscript(metric: BodyMetric) -> Double? {
        get { metric == .weight ? kilograms : circumferences?[metric.rawValue] }
        set {
            if metric == .weight { kilograms = newValue }
            else {
                var values = circumferences ?? [:]
                values[metric.rawValue] = newValue
                circumferences = values.isEmpty ? nil : values
            }
        }
    }

    var isValid: Bool {
        let values = BodyMetric.allCases.compactMap { metric in self[metric].map { (metric, $0) } }
        return !id.isEmpty && !memberID.isEmpty && measuredAt.timeIntervalSince1970.isFinite && note.count <= 1000
            && !values.isEmpty && values.allSatisfy { metric, value in value.isFinite && metric.range.contains(value) }
    }
}

enum BodyJournal {
    static func entries(_ state: DemoState, memberID: String) -> [BodyMeasurement] {
        guard state.phoneOwner?.id == memberID else { return [] }
        return (state.weightEntries ?? []).filter { $0.memberID == memberID && $0.isValid }
            .sorted { ($0.measuredAt, $0.id) < ($1.measuredAt, $1.id) }
    }

    static func csv(_ entries: [BodyMeasurement], name: String) -> String {
        let iso = ISO8601DateFormatter()
        let locale = Locale(identifier: "en_US_POSIX")
        let metrics = BodyMetric.circumferenceMetrics
        func cell(_ value: String) -> String {
            let safe = ["=", "+", "-", "@", "\t", "\r", "\n"].contains(where: { value.hasPrefix($0) }) ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func number(_ value: Double?) -> String {
            value.map { String(format: "%.2f", locale: locale, $0) } ?? ""
        }
        let columns = ["entry_id", "person", "measured_at", "weight_kg", "note"] + metrics.map { $0.rawValue + "_cm" }
        let rows = entries.map { entry in
            ([cell(entry.id), cell(name), cell(iso.string(from: entry.measuredAt)), number(entry.kilograms), cell(entry.note)]
                + metrics.map { number(entry[$0]) }).joined(separator: ",")
        }
        return ([columns.joined(separator: ",")] + rows).joined(separator: "\r\n")
    }
}

extension LadStore {
    func saveBodyMeasurement(_ entry: BodyMeasurement) -> Bool {
        guard !protectedStateReadFailed, entry.isValid, entry.measuredAt <= Date.now,
              state.phoneOwner?.id == entry.memberID,
              let index = state.members.firstIndex(where: { $0.id == entry.memberID }),
              state.weightEntries?.contains(where: { $0.id == entry.id && $0.memberID != entry.memberID }) != true else { return false }
        var next = state
        let previous = (next.weightEntries ?? []).first { $0.id == entry.id }
        next.weightEntries = (next.weightEntries ?? []).filter { $0.id != entry.id } + [entry]
        if previous?.kilograms != nil || entry.kilograms != nil,
           let latestWeight = BodyJournal.entries(next, memberID: entry.memberID).reversed().compactMap(\.kilograms).first {
            next.members[index].weightKg = latestWeight
        }
        let weightChanged = state.members[index].weightKg != next.members[index].weightKg
        state = next
        if weightChanged && maintainsDayMenu { fillTodayMenu() }
        return true
    }

    func removeBodyMeasurement(_ entry: BodyMeasurement) {
        guard !protectedStateReadFailed, state.phoneOwner?.id == entry.memberID else { return }
        state.weightEntries = state.weightEntries?.filter { $0.id != entry.id || $0.memberID != entry.memberID }
    }
}
