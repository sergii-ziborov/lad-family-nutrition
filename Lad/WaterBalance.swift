import SwiftUI

/// Water from drinks per person and day. Goals follow EFSA adequate intakes for
/// total water, of which drinks give about 80%; food gives the rest.
enum WaterBalance {
    static let glass = 250
    static let maximumPerDay = 6000

    static func goal(for member: FamilyMember) -> Int {
        let age = member.ageYears
        var total: Int
        switch age {
        case .some(let years) where years < 4: total = 1_200
        case .some(let years) where years < 9: total = 1_600
        case .some(let years) where years < 14: total = member.energySex == .female ? 1_900 : 2_100
        default:
            switch member.energySex {
            case .female: total = 2_000
            case .male: total = 2_500
            case nil: total = 2_250
            }
        }
        if member.conditions.contains(.pregnancy) { total += 300 }
        return Int((Double(total) * 0.8 / 50).rounded()) * 50
    }

    static func key(_ date: Date, memberID: String) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d|%@", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, memberID)
    }

    /// Millilitres of liquid in one serving of a drink from the course: water,
    /// tea, coffee, kefir, milk and juice count; wine does not.
    static let drinkMillilitres: [String: Double] = {
        var result: [String: Double] = [:]
        for drink in CourseBeverages.all where !drink.id.contains("wine") {
            let liquid = drink.ingredients.filter { $0.unit == "мл" }.compactMap(\.amount).reduce(0, +)
            if liquid > 0 { result[drink.id] = liquid }
        }
        return result
    }()

    /// Liquid drunk with meals and logged in the diary for this person on this day.
    static func fromDrinks(_ entries: [DiaryEntry], on date: Date, memberID: String) -> Int {
        let calendar = Calendar.current
        var total = 0.0
        for entry in entries where entry.memberID == memberID && calendar.isDate(entry.eatenAt, inSameDayAs: date) {
            for food in entry.foods {
                if let liquid = food.liquidMillilitresPerServing, liquid.isFinite, liquid > 0 {
                    total += liquid * max(0, food.servings)
                    continue
                }
                guard let id = food.recipeID?.replacingOccurrences(of: "private:", with: ""),
                      let millilitres = drinkMillilitres[id] else { continue }
                total += millilitres * max(0, food.servings)
            }
        }
        return Int(total.rounded())
    }

    /// Drops days before `date`, so the log does not grow forever.
    static func trimmed(_ log: [String: Int]?, before date: Date) -> [String: Int]? {
        guard let log else { return nil }
        let limit = key(date, memberID: "")
        return log.filter { String($0.key.prefix(10)) >= String(limit.prefix(10)) }
    }
}

extension LadStore {
    func date(ofDay day: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: day, to: state.startDate) ?? state.startDate
    }
    /// Everything drunk that day: glasses added on the water card plus drinks
    /// ticked with meals (water, tea, kefir…).
    func water(day: Int, memberID: String) -> Int {
        glassesOfWater(day: day, memberID: memberID) + drinksWater(day: day, memberID: memberID)
    }
    func glassesOfWater(day: Int, memberID: String) -> Int {
        state.waterLog?[WaterBalance.key(date(ofDay: day), memberID: memberID)] ?? 0
    }
    func drinksWater(day: Int, memberID: String) -> Int {
        WaterBalance.fromDrinks(diary, on: date(ofDay: day), memberID: memberID)
    }
    func addWater(_ millilitres: Int, day: Int, memberID: String) {
        guard day <= currentDay else { return }
        var next = state
        var log = next.waterLog ?? [:]
        let key = WaterBalance.key(date(ofDay: day), memberID: memberID)
        let value = min(WaterBalance.maximumPerDay, max(0, (log[key] ?? 0) + millilitres))
        log[key] = value == 0 ? nil : value
        next.waterLog = log
        state = next
    }
}

/// Today's water for the selected person: a glass that fills with a moving
/// surface, and one-tap buttons for a glass more or less.
struct WaterCard: View {
    @EnvironmentObject var store: LadStore
    let day: Int
    var compact = false
    @State private var shownLevel: Double = 0

    private var member: FamilyMember { store.currentMember }

    var body: some View {
        let drunk = store.water(day: day, memberID: member.id)
        let goal = WaterBalance.goal(for: member)
        let level = goal > 0 ? min(1, Double(drunk) / Double(goal)) : 0
        Group {
            if compact { compactBody(drunk: drunk, goal: goal) } else { fullBody(drunk: drunk, goal: goal) }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shownLevel = level } }
        .onChange(of: level) { _, value in withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { shownLevel = value } }
    }

    /// One line in the diary: the glass, how much, and the two buttons.
    private func compactBody(drunk: Int, goal: Int) -> some View {
        let glasses = store.glassesOfWater(day: day, memberID: member.id)
        return HStack(spacing: 14) {
            WaterGlass(level: shownLevel)
                .frame(width: 34, height: 48)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("Вода")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                Text(L10n.format("%@ из %@", litres(drunk), litres(goal)))
                    .font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 6)
            Button { change(-WaterBalance.glass) } label: {
                Image(systemName: "minus").frame(width: 40, height: 40)
                    .background(Palette.paleSage, in: Circle())
            }
            .disabled(glasses == 0)
            .accessibilityLabel(L10n.text("Убрать стакан"))
            Button { change(WaterBalance.glass) } label: {
                Image(systemName: "plus").frame(width: 40, height: 40)
                    .foregroundStyle(.white)
                    .background(Palette.sage, in: Circle())
            }
            .accessibilityLabel(L10n.text("Добавить стакан воды"))
        }
        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.sage)
        .buttonStyle(.plain)
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain)
        .accessibilityValue(L10n.format("%@ из %@", litres(drunk), litres(goal)))
    }

    private func fullBody(drunk: Int, goal: Int) -> some View {
        let withMeals = store.drinksWater(day: day, memberID: member.id)
        let glasses = store.glassesOfWater(day: day, memberID: member.id)
        return HStack(alignment: .center, spacing: 18) {
            WaterGlass(level: shownLevel)
                .frame(width: 74, height: 104)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(L10n.text("Вода"), systemImage: "drop.fill")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                    Spacer()
                    if drunk >= goal {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.sage)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(L10n.format("%@ из %@", litres(drunk), litres(goal)))
                    .font(.system(size: 22, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                Text(L10n.format("Стаканов по 250 мл: %d из %d", drunk / WaterBalance.glass, max(1, goal / WaterBalance.glass)))
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                if withMeals > 0 {
                    Label(L10n.format("Напитки с едой: %@", litres(withMeals)), systemImage: "cup.and.saucer.fill")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.sage)
                }
                HStack(spacing: 8) {
                    Button { change(-WaterBalance.glass) } label: {
                        Image(systemName: "minus").frame(width: 40, height: 38)
                            .background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(glasses == 0)
                    .accessibilityLabel(L10n.text("Убрать стакан"))
                    Button { change(WaterBalance.glass) } label: {
                        Label(L10n.text("Стакан"), systemImage: "plus")
                            .frame(maxWidth: .infinity).frame(height: 38)
                            .foregroundStyle(.white)
                            .background(Palette.sage, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityLabel(L10n.text("Добавить стакан воды"))
                }
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.sage)
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityValue(L10n.format("%@ из %@", litres(drunk), litres(goal)))
    }

    private func change(_ millilitres: Int) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            store.addWater(millilitres, day: day, memberID: member.id)
        }
    }

    private func litres(_ millilitres: Int) -> String {
        L10n.format("%@ л", (Double(millilitres) / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: L10n.languageCode))))
    }
}

/// A glass whose water level eases to `level` (0…1) with a gently moving surface.
struct WaterGlass: View {
    var level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let phase = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate * 2.2
            ZStack {
                GlassShape().fill(Palette.paleSage.opacity(0.45))
                WaterWave(level: level, phase: phase, amplitude: 4)
                    .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.78, blue: 0.86), Color(red: 0.30, green: 0.58, blue: 0.72)],
                                         startPoint: .top, endPoint: .bottom))
                    .clipShape(GlassShape())
                WaterWave(level: level, phase: phase * 1.4 + 1.3, amplitude: 3)
                    .fill(Color.white.opacity(0.18))
                    .clipShape(GlassShape())
                GlassShape().stroke(Palette.sage.opacity(0.55), lineWidth: 2)
            }
        }
    }
}

private struct GlassShape: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.width * 0.12
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.maxY - 6))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - inset - 6, y: rect.maxY), control: CGPoint(x: rect.maxX - inset, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + inset + 6, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + inset, y: rect.maxY - 6), control: CGPoint(x: rect.minX + inset, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct WaterWave: Shape {
    var level: Double
    var phase: Double
    var amplitude: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(1, max(0, level))
        let surface = rect.maxY - rect.height * clamped
        let wave = clamped <= 0.001 || clamped >= 0.999 ? 0 : amplitude
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 24
        for step in 0...steps {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            let y = surface + sin(Double(step) / Double(steps) * .pi * 2 + phase) * wave
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
