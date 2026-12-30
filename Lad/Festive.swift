import SwiftUI

/// New Year decoration. It appears by itself from 15 December to 14 January and
/// can be kept on or switched off in the settings.
enum FestiveSeason {
    static let modeKey = "lad.festiveMode"
    static let automatic = "auto"
    static let modes = [automatic, "on", "off"]

    static func modeTitle(_ mode: String) -> String {
        switch mode {
        case "on": return L10n.text("Всегда")
        case "off": return L10n.text("Выключено")
        default: return L10n.text("С 15 декабря по 14 января")
        }
    }

    static func isSeason(_ date: Date, timeZone: TimeZone = .current) -> Bool {
        let day = calendar(timeZone).dateComponents([.month, .day], from: date)
        return (day.month == 12 && (day.day ?? 0) >= 15) || (day.month == 1 && (day.day ?? 99) <= 14)
    }

    static func isOn(_ mode: String, date: Date = .now, timeZone: TimeZone = .current) -> Bool {
        switch mode {
        case "on": return true
        case "off": return false
        default: return isSeason(date, timeZone: timeZone)
        }
    }

    /// Whole days until 1 January, `nil` once the new year has started or far from it.
    static func daysLeft(_ date: Date, timeZone: TimeZone = .current) -> Int? {
        let calendar = calendar(timeZone)
        let today = calendar.startOfDay(for: date)
        guard calendar.component(.month, from: today) == 12,
              let newYear = calendar.date(from: DateComponents(year: calendar.component(.year, from: today) + 1, month: 1, day: 1)) else { return nil }
        return calendar.dateComponents([.day], from: today, to: newYear).day
    }

    static func greeting(_ date: Date) -> String {
        guard let days = daysLeft(date) else { return L10n.text("С Новым годом!") }
        return days == 1 ? L10n.text("Сегодня встречаем Новый год!") : L10n.format("Дней до Нового года: %d", days)
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: Table

    struct Course: Identifiable {
        let id: String
        let title: String
        let recipeIDs: [String]
    }

    /// Dishes of the bundled menu that make a festive table.
    static let table: [Course] = [
        Course(id: "starters", title: "Салаты и закуски",
               recipeIDs: ["photo3_olivier_yogurt", "photo8_beef_turkey_aspic", "photo5_eggplant_cheese_rolls",
                           "dinner-beet-feta-walnut-salad", "photo2_boiled_shrimp"]),
        Course(id: "mains", title: "Горячее",
               recipeIDs: ["photo5_orange_cinnamon_duck", "photo3_pork_cheese_rolls", "dinner-salmon-zucchini-cherry"]),
        Course(id: "desserts", title: "Десерт",
               recipeIDs: ["photo5_baked_apple_mandarin_yogurt", "photo3_apple_curd_souffle"])
    ]
    static let maximumDishes = 5
}

private struct FestiveKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var festive: Bool {
        get { self[FestiveKey.self] }
        set { self[FestiveKey.self] = newValue }
    }
}

// MARK: - Drawing

/// Slow snow. Without motion the flakes simply lie where they are.
struct Snowfall: View {
    var count = 26
    var color = Color.white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas { context, size in
                for index in 0..<count {
                    // Fixed pseudo-random spread: each flake keeps its own column, size and speed.
                    let seed = Double(index) * 0.618_034
                    let column = seed.truncatingRemainder(dividingBy: 1)
                    let depth = (seed * 7.3).truncatingRemainder(dividingBy: 1)
                    let radius = 1.2 + depth * 2.1
                    let speed = 9 + depth * 15
                    let travel = size.height + 16
                    let y = (time * speed + (seed * 3.7).truncatingRemainder(dividingBy: 1) * travel).truncatingRemainder(dividingBy: travel) - 8
                    let x = column * size.width + sin(time * 0.5 + seed * 5) * 9
                    context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(color.opacity(0.35 + depth * 0.5)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A string of fairy lights on a spruce garland.
struct Garland: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let gold = Color(red: 0.93, green: 0.72, blue: 0.33)
    private static let bulbs = [Palette.terracotta, gold, Color(red: 0.36, green: 0.58, blue: 0.62), Palette.peach]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 8, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
            Canvas { context, size in draw(&context, size: size, time: time) }
        }
        .frame(height: 34)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let swags = max(2, Int((size.width / 130).rounded()))
        let span = size.width / CGFloat(swags)
        let sag: CGFloat = 13
        func point(_ swag: Int, _ t: CGFloat) -> CGPoint {
            CGPoint(x: (CGFloat(swag) + t) * span, y: 2 + sag * 4 * t * (1 - t))
        }
        for swag in 0..<swags {
            var needles = Path()
            for step in 0...34 {
                let base = point(swag, CGFloat(step) / 34)
                let lean = CGFloat(step.isMultiple(of: 2) ? 1 : -1) * (2 + CGFloat(step % 3))
                needles.move(to: CGPoint(x: base.x, y: base.y - 1))
                needles.addLine(to: CGPoint(x: base.x + lean, y: base.y + 6))
                needles.move(to: CGPoint(x: base.x, y: base.y + 1))
                needles.addLine(to: CGPoint(x: base.x - lean, y: base.y - 4))
            }
            context.stroke(needles, with: .color(Color(red: 0.24, green: 0.42, blue: 0.30)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
        for swag in 0..<swags {
            for light in 0..<4 {
                let index = swag * 4 + light
                let base = point(swag, (CGFloat(light) + 0.5) / 4)
                let glow = 0.62 + 0.38 * sin(time * 1.7 + Double(index) * 1.9)
                let color = Self.bulbs[index % Self.bulbs.count]
                let bulb = CGRect(x: base.x - 3.4, y: base.y + 5, width: 6.8, height: 8.6)
                context.fill(Path(ellipseIn: bulb.insetBy(dx: -4.5, dy: -4.5)), with: .color(color.opacity(0.22 * glow)))
                context.fill(Path(roundedRect: CGRect(x: base.x - 1.6, y: base.y + 3, width: 3.2, height: 3), cornerRadius: 1), with: .color(Palette.ink))
                context.fill(Path(ellipseIn: bulb), with: .color(color.opacity(0.55 + 0.45 * glow)))
                context.fill(Path(ellipseIn: CGRect(x: base.x - 1.9, y: base.y + 6.6, width: 1.8, height: 2.6)), with: .color(.white.opacity(0.75)))
            }
        }
    }
}

/// Snow lying along the top edge of a card.
struct SnowCap: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let drifts = max(3, Int((rect.width / 62).rounded()))
        let step = rect.width / CGFloat(drifts)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.55))
        for index in stride(from: drifts - 1, through: 0, by: -1) {
            let start = rect.minX + CGFloat(index) * step
            let depth = rect.height * (index.isMultiple(of: 2) ? 1.0 : 0.62)
            path.addQuadCurve(to: CGPoint(x: start, y: rect.minY + rect.height * 0.55),
                              control: CGPoint(x: start + step / 2, y: rect.minY + depth * 1.5))
        }
        path.closeSubpath()
        return path
    }
}

extension View {
    /// Quiet snow behind a page, only in season.
    func festiveBackground(_ isOn: Bool) -> some View {
        background {
            ZStack {
                Palette.canvas
                if isOn { Snowfall(count: 34, color: Color(red: 0.70, green: 0.80, blue: 0.80)).opacity(0.75) }
            }
            .ignoresSafeArea()
        }
    }

    /// Garland across the full width of the page, above its first line.
    @ViewBuilder func festiveGarland(_ isOn: Bool, pagePadding: CGFloat = 21) -> some View {
        if isOn {
            VStack(alignment: .leading, spacing: 8) {
                Garland().padding(.horizontal, -pagePadding)
                self
            }
        } else { self }
    }

    /// Snow and a snow cap on a dark card.
    @ViewBuilder func festiveCard(_ isOn: Bool, cornerRadius: CGFloat) -> some View {
        if isOn {
            overlay {
                ZStack(alignment: .top) {
                    Snowfall(count: 18).opacity(0.5)
                    SnowCap().fill(.white.opacity(0.94)).frame(height: 13)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .allowsHitTesting(false)
            }
        } else { self }
    }
}

// MARK: - New Year table

struct NewYearTableCard: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.festive) private var festive
    @State private var showTable = false

    var body: some View {
        if festive {
            Button { showTable = true } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(FestiveSeason.greeting(store.now))
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Garland.gold)
                        Text(L10n.text("Новогодний стол"))
                            .font(.system(size: 23, weight: .semibold, design: .serif)).foregroundStyle(.white)
                        Text(L10n.text("Соберите праздничный ужин: блюда попадут в меню, продукты — в список покупок."))
                            .font(.system(size: 13)).foregroundStyle(Palette.paleSage)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
                .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [Color(red: 0.42, green: 0.15, blue: 0.13), Palette.terracotta],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 23))
                .festiveCard(true, cornerRadius: 23)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showTable) { NewYearTableSheet() }
        }
    }
}

struct NewYearTableSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: [String] = []
    @State private var slotID: String?

    private var slots: [MealSlot] { store.holidayTableSlots }
    private var slot: MealSlot? { slots.first { $0.id == slotID } }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L10n.format("Выберите до %d блюд на один приём. Граммы на каждого приложение посчитает само.", FestiveSeason.maximumDishes))
                        .font(.system(size: 14)).foregroundStyle(Palette.muted)
                    if slots.isEmpty {
                        Label(L10n.text(store.hasSelectedCourses ? "На этой неделе нет открытых обедов и ужинов." : "Сначала выберите курс в каталоге."),
                              systemImage: "calendar.badge.exclamationmark")
                            .font(.system(size: 14)).foregroundStyle(Palette.terracotta)
                    } else {
                        HStack {
                            Text(L10n.text("Когда")).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                            Picker(L10n.text("Когда"), selection: $slotID) {
                                ForEach(slots) { slot in
                                    Text("\(store.dateLabel(slot.day)) · \(store.kinds[slot.kind])").tag(Optional(slot.id))
                                }
                            }.tint(Palette.sage).fixedSize()
                        }
                        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    ForEach(FestiveSeason.table) { course in
                        let dishes = course.recipeIDs.compactMap { store.recipesByID[$0] }
                        if !dishes.isEmpty {
                            SectionHeading(title: course.title)
                            ForEach(dishes) { row($0) }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 21).padding(.vertical, 16)
            }
            .festiveBackground(true)
            .safeAreaInset(edge: .bottom) {
                Button {
                    guard let slot else { return }
                    let preview = store.makeHolidayTablePreview(recipeIDs: chosen, slot: slot)
                    dismiss()
                    // The preview sheet belongs to the page below, so this one has to close first.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { store.replanPreview = preview }
                } label: {
                    Text(L10n.format("Поставить в меню · %d", chosen.count))
                        .font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(.white)
                        .background(chosen.isEmpty || slot == nil ? Palette.muted : Palette.terracotta, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain).disabled(chosen.isEmpty || slot == nil)
                .padding(.horizontal, 21).padding(.vertical, 10).background(Palette.canvas)
            }
            .navigationTitle(L10n.text("Новогодний стол"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Закрыть")) { dismiss() } } }
            .onAppear { if slotID == nil { slotID = store.defaultHolidayTableSlot?.id } }
            .onChange(of: slotID) { _, _ in
                if let slot { chosen.removeAll { id in store.recipesByID[id].map { store.incompatibility(slot, recipe: $0) != nil } ?? true } }
            }
        }
    }

    private func row(_ recipe: Recipe) -> some View {
        let isChosen = chosen.contains(recipe.id)
        let issue = slot.flatMap { store.incompatibility($0, recipe: recipe) }
        let isFull = chosen.count >= FestiveSeason.maximumDishes && !isChosen
        return Button {
            if isChosen { chosen.removeAll { $0 == recipe.id } } else { chosen.append(recipe.id) }
        } label: {
            HStack(spacing: 13) {
                RecipePicture(recipe: recipe, thumbnail: true).frame(width: 66, height: 66).clipShape(RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(recipe.displayTitle).font(.system(size: 16, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    Text(issue ?? L10n.format("%d мин", recipe.minutes))
                        .font(.system(size: 12)).foregroundStyle(issue == nil ? Palette.muted : Palette.terracotta)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23)).foregroundStyle(isChosen ? Palette.terracotta : Palette.muted)
            }
            .padding(12)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(isChosen ? Palette.terracotta : .clear, lineWidth: 1.5))
            .opacity(issue == nil && !isFull ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(issue != nil || isFull)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

extension LadStore {
    /// Lunches and dinners of this week that can still change.
    var holidayTableSlots: [MealSlot] {
        guard hasSelectedCourses else { return [] }
        return state.slots.filter { slot in
            [1, 2].contains(slot.kind) && slot.day >= currentDay && !isPastWindow(slot) && !isSkipped(slot) && !slot.memberIDs.isEmpty &&
                !state.eatenIDs.contains { $0.hasPrefix("\(slot.id)-") }
        }
        .sorted { ($0.day, $0.kind) < ($1.day, $1.kind) }
    }

    /// Dinner on 31 December when this week has it, otherwise the nearest open dinner.
    var defaultHolidayTableSlot: MealSlot? {
        let dinners = holidayTableSlots.filter { $0.kind == 2 }
        return dinners.first { slot in
            guard let date = Calendar.current.date(byAdding: .day, value: slot.day, to: state.startDate) else { return false }
            return FestiveSeason.daysLeft(date) == 1
        } ?? dinners.first ?? holidayTableSlots.first
    }

    /// Puts the chosen dishes on one table through the usual preview, so the shopping
    /// change is visible first and the plan can be undone. Dishes assigned to one
    /// person only (a saved shake, for example) stay with that person.
    func makeHolidayTablePreview(recipeIDs: [String], slot requested: MealSlot) -> ReplanPreview {
        let title = L10n.text("Новогодний стол")
        var seen = Set<String>()
        let dishes = recipeIDs.filter { seen.insert($0).inserted }.compactMap { recipesByID[$0] }
        guard let slot = holidayTableSlots.first(where: { $0.id == requested.id }), let main = dishes.max(by: { $0.isFestiveMain < $1.isFestiveMain }) else {
            return holidayPreview(title: title, explanation: L10n.text("Выберите блюда и открытый приём пищи."), changes: [])
        }
        if let issue = dishes.lazy.compactMap({ self.incompatibility(slot, recipe: $0) }).first {
            return holidayPreview(title: title, explanation: issue, changes: [])
        }
        var updated = slot
        let personal = slot.assignedExtraRecipeIDs.filter { !seen.contains($0) }
        updated.replaceSharedMeal(with: main.id)
        let extras = personal + dishes.map(\.id).filter { $0 != main.id }
        guard extras.count < FestiveSeason.maximumDishes else {
            return holidayPreview(title: title, explanation: L10n.text("На один приём можно добавить не больше пяти блюд."), changes: [])
        }
        updated.extraRecipeIDs = extras.isEmpty ? nil : extras
        updated.dishAssignments = updated.dishAssignments?.filter { updated.recipeID == $0.key || extras.contains($0.key) }
        let change = PlannedChange(
            slotID: slot.id, previousID: slot.recipeID, nextID: updated.recipeID,
            previousExtraRecipeIDs: slot.extraRecipeIDs, nextExtraRecipeIDs: updated.extraRecipeIDs ?? [],
            extrasChanged: (updated.extraRecipeIDs ?? []) != (slot.extraRecipeIDs ?? []),
            previousDishAssignments: slot.dishAssignments, nextDishAssignments: updated.dishAssignments,
            assignmentsChanged: updated.dishAssignments != slot.dishAssignments,
            previousMemberIDs: slot.memberIDs, nextMemberIDs: slot.memberIDs,
            summaryDetail: main.displayTitle)
        return holidayPreview(title: title, explanation: L10n.format("%@ · %@. Остальное меню не меняется.", dateLabel(slot.day), kinds[slot.kind]),
                              changes: updated.recipeID == slot.recipeID && !change.extrasChanged ? [] : [change])
    }
}

private extension Recipe {
    var isFestiveMain: Int { FestiveSeason.table.first { $0.id == "mains" }?.recipeIDs.contains(id) == true ? 1 : 0 }
}
