import Foundation

enum BodyMetric: String, CaseIterable, Identifiable {
    case weight, chest, waist, abdomen, hips, leftArm, rightArm, thigh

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
        case .thigh: "Бедро"
        }
    }

    var unit: String { L10n.text(self == .weight ? "кг" : "см") }
    var range: ClosedRange<Double> { self == .weight ? 10...500 : 5...400 }

    func text(_ value: Double, signed: Bool = false) -> String {
        let rounded = (value * 10).rounded() / 10
        let number = (rounded == 0 ? 0 : rounded).formatted(.number
            .locale(Locale(identifier: L10n.languageCode)).precision(.fractionLength(0...1)))
        return (signed && rounded > 0 ? "+" : "") + number + " " + unit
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
        let metrics = BodyMetric.allCases.filter { $0 != .weight }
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
