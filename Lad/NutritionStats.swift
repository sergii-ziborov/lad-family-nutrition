import SwiftUI
import Charts

/// Daily reference intakes from the National Academies DRI tables, as
/// published by NIH ODS: RDA where one exists, otherwise AI. They describe
/// what covers most healthy people of that age and sex. They are a scale for
/// charts and a ranking hint, not a personal prescription.
enum NutrientNorms {
    static let sourceURL = URL(string: "https://ods.od.nih.gov/HealthInformation/nutrientrecommendations.aspx")!
    static let keys = ["vitamin_a", "vitamin_c", "vitamin_d", "vitamin_e", "vitamin_k",
                       "vitamin_b1", "vitamin_b2", "vitamin_b3", "vitamin_b6", "vitamin_b12",
                       "folate", "choline", "calcium", "iron", "magnesium", "phosphorus",
                       "potassium", "zinc", "selenium"]

    private static func row(_ values: [Double]) -> [String: Double] {
        Dictionary(uniqueKeysWithValues: zip(keys, values))
    }

    /// Nil under 1 year and during pregnancy or breastfeeding, which have
    /// their own tables that the app does not use.
    static func daily(for member: FamilyMember) -> [String: Double]? {
        guard let age = member.ageYears, age >= 1, !member.conditions.contains(.pregnancy) else { return nil }
        let male: [Double]
        let female: [Double]
        //           A    C   D   E   K    B1   B2   B3  B6   B12  Fol  Chol  Ca    Fe  Mg   P     K     Zn  Se
        switch age {
        case 1...3:
            male = [300, 15, 15, 6, 30, 0.5, 0.5, 6, 0.5, 0.9, 150, 200, 700, 7, 80, 460, 2000, 3, 20]
            female = male
        case 4...8:
            male = [400, 25, 15, 7, 55, 0.6, 0.6, 8, 0.6, 1.2, 200, 250, 1000, 10, 130, 500, 2300, 5, 30]
            female = male
        case 9...13:
            male = [600, 45, 15, 11, 60, 0.9, 0.9, 12, 1.0, 1.8, 300, 375, 1300, 8, 240, 1250, 2500, 8, 40]
            female = [600, 45, 15, 11, 60, 0.9, 0.9, 12, 1.0, 1.8, 300, 375, 1300, 8, 240, 1250, 2300, 8, 40]
        case 14...18:
            male = [900, 75, 15, 15, 75, 1.2, 1.3, 16, 1.3, 2.4, 400, 550, 1300, 11, 410, 1250, 3000, 11, 55]
            female = [700, 65, 15, 15, 75, 1.0, 1.0, 14, 1.2, 2.4, 400, 400, 1300, 15, 360, 1250, 2300, 9, 55]
        case 19...30:
            male = [900, 90, 15, 15, 120, 1.2, 1.3, 16, 1.3, 2.4, 400, 550, 1000, 8, 400, 700, 3400, 11, 55]
            female = [700, 75, 15, 15, 90, 1.1, 1.1, 14, 1.3, 2.4, 400, 425, 1000, 18, 310, 700, 2600, 8, 55]
        case 31...50:
            male = [900, 90, 15, 15, 120, 1.2, 1.3, 16, 1.3, 2.4, 400, 550, 1000, 8, 420, 700, 3400, 11, 55]
            female = [700, 75, 15, 15, 90, 1.1, 1.1, 14, 1.3, 2.4, 400, 425, 1000, 18, 320, 700, 2600, 8, 55]
        case 51...70:
            male = [900, 90, 15, 15, 120, 1.2, 1.3, 16, 1.7, 2.4, 400, 550, 1000, 8, 420, 700, 3400, 11, 55]
            female = [700, 75, 15, 15, 90, 1.1, 1.1, 14, 1.5, 2.4, 400, 425, 1200, 8, 320, 700, 2600, 8, 55]
        default:
            male = [900, 90, 20, 15, 120, 1.2, 1.3, 16, 1.7, 2.4, 400, 550, 1200, 8, 420, 700, 3400, 11, 55]
            female = [700, 75, 20, 15, 90, 1.1, 1.1, 14, 1.5, 2.4, 400, 425, 1200, 8, 320, 700, 2600, 8, 55]
        }
        switch member.energySex {
        case .male: return row(male)
        case .female: return row(female)
        case nil: return row(zip(male, female).map { ($0 + $1) / 2 })
        }
    }

    // National Academies DRI tables for adult total intake. These entries
    // can be compared to the forms and units recorded by the food catalogue.
    // RDA/AI and a tolerable upper limit are different reference values.
    static func upperLimits(for member: FamilyMember) -> [String: Double] {
        guard let age = member.ageYears, age >= 19, !member.conditions.contains(.pregnancy),
              member.energyContext != .specialDiet else { return [:] }
        return ["vitamin_c": 2000, "vitamin_d": 100, "calcium": age <= 50 ? 2500 : 2000,
                "iron": 45, "zinc": 40, "selenium": 400]
    }

    /// Protein RDA: fixed values for children, 0.8 g per kg for adults.
    static func protein(for member: FamilyMember) -> Double? {
        guard let age = member.ageYears, age >= 1, !member.conditions.contains(.pregnancy) else { return nil }
        switch age {
        case 1...3: return 13
        case 4...8: return 19
        case 9...13: return 34
        case 14...18:
            switch member.energySex { case .male: return 52; case .female: return 46; case nil: return 49 }
        default:
            if let weight = member.weightKg, weight.isFinite, (30...300).contains(weight) {
                return WeightGap.proteinGramsPerKilogram * weight
            }
            switch member.energySex { case .male: return 56; case .female: return 46; case nil: return 51 }
        }
    }

    static let units: [String: String] = [
        "protein": "г", "fat": "г", "carbohydrate": "г", "fiber": "г",
        "vitamin_a": "мкг", "vitamin_c": "мг", "vitamin_d": "мкг", "vitamin_e": "мг", "vitamin_k": "мкг",
        "vitamin_b1": "мг", "vitamin_b2": "мг", "vitamin_b3": "мг", "vitamin_b6": "мг", "vitamin_b12": "мкг",
        "folate": "мкг", "choline": "мг", "calcium": "мг", "iron": "мг", "magnesium": "мг",
        "phosphorus": "мг", "potassium": "мг", "zinc": "мг", "selenium": "мкг"
    ]

    /// Energy the person's plate is sized to, when the profile gives one.
    static func energy(for member: FamilyMember) -> Double? {
        guard !member.hidesEnergyNumbers else { return nil }
        return PersonalPortions.energyTarget(member) ?? PersonalPortions.profileDailyEnergy(member)
    }
}

struct DayIntake: Identifiable {
    let day: Int
    var kcal: Double = 0
    var hasEnergy = false
    var nutrients: [String: Double] = [:]
    var coveredMeals: [String: Double] = [:]
    var mealCount = 0
    var hasFood: Bool { mealCount > 0 }
    var id: Int { day }

    mutating func add(kcal: Double?, values: [String: NutrientValue], isBeverage: Bool, portion: Double = 1) {
        if !isBeverage { mealCount += 1 }
        if let kcal, kcal.isFinite, kcal >= 0 {
            self.kcal += kcal * portion
            hasEnergy = hasEnergy || !isBeverage
        }
        for (key, value) in values where value.amount.isFinite && value.amount >= 0 {
            nutrients[key, default: 0] += value.amount * portion
            if !isBeverage { coveredMeals[key, default: 0] += min(1, max(0, value.coverage)) }
        }
    }
}

enum IntakeSource: String, CaseIterable, Identifiable {
    case plan, eaten
    var id: String { rawValue }
    var title: String { self == .plan ? "По плану" : "Съедено" }
}

struct NutritionStatsView: View {
    @EnvironmentObject var store: LadStore
    @State private var memberID: String?
    @State private var source: IntakeSource = .plan
    @State private var showAllNutrients = false

    private var member: FamilyMember {
        store.state.members.first { $0.id == memberID } ?? store.currentMember
    }

    private func intake(day: Int) -> DayIntake {
        var result = DayIntake(day: day)
        switch source {
        case .plan:
            for item in store.dayRecipes(for: member, day: day) {
                var nutrients = item.recipe.nutrients
                if nutrients["protein"] == nil, let protein = item.recipe.protein {
                    nutrients["protein"] = NutrientValue(amount: Double(protein), unit: "г", source: "", coverage: 1)
                }
                result.add(kcal: item.recipe.effectiveKcal, values: nutrients,
                           isBeverage: item.recipe.isBeverage, portion: item.portion)
            }
        case .eaten:
            guard let start = Calendar.current.date(byAdding: .day, value: day, to: store.state.startDate),
                  let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return result }
            for entry in store.diary where entry.memberID == member.id && entry.eatenAt >= start && entry.eatenAt < end {
                for food in entry.foods {
                    result.add(kcal: food.kcal, values: food.nutrients, isBeverage: food.isBeverage)
                }
            }
        }
        return result
    }

    /// Everything the cards show, computed once per render.
    private struct Snapshot {
        let days: [DayIntake]
        let counted: [DayIntake]
        let coverage: [Coverage]
    }

    private func makeSnapshot() -> Snapshot {
        let days = (0..<7).map(intake)
        let counted = days.filter { $0.hasFood && (source == .plan || $0.day <= store.currentDay) }
        let limits = NutrientNorms.upperLimits(for: member)
        func row(_ key: String, target: Double, unit: String) -> Coverage? {
            let estimates = counted.compactMap { $0.nutrients[key] }
            guard !estimates.isEmpty else { return nil }
            let knownCoverage = counted.reduce(0.0) { $0 + ($1.coveredMeals[key] ?? 0) }
                / Double(max(1, counted.reduce(0) { $0 + $1.mealCount }))
            return Coverage(key: key, amount: estimates.reduce(0, +) / Double(estimates.count), norm: target,
                            unit: unit, coverage: knownCoverage, upperLimit: limits[key])
        }
        var rows: [Coverage] = []
        if let norm = NutrientNorms.protein(for: member), let estimate = row("protein", target: norm, unit: "г") {
            rows.append(estimate)
        }
        if let energy = NutrientNorms.energy(for: member),
           let estimate = row("fiber", target: energy / 1000 * WeightGap.fiberGramsPerThousandKcal, unit: "г") {
            rows.append(estimate)
        }
        if let norms = NutrientNorms.daily(for: member) {
            rows += NutrientNorms.keys.compactMap { key in
                guard let norm = norms[key] else { return nil }
                return row(key, target: norm, unit: NutrientNorms.units[key] ?? "")
            }
        }
        return Snapshot(days: days, counted: counted, coverage: rows)
    }

    private struct Coverage: Identifiable {
        let key: String
        let amount: Double
        let norm: Double
        let unit: String
        let coverage: Double
        let upperLimit: Double?
        var id: String { key }
        var ratio: Double { norm > 0 ? amount / norm : 0 }
        var missing: Double { max(0, norm - amount) }
        var exceedsLimit: Bool { upperLimit.map { amount > $0 } ?? false }
        var isShort: Bool { coverage >= 0.75 && ratio < 0.8 }
    }


    private func sources(for key: String) -> [Recipe] {
        let disliked = store.state.dislikes ?? []
        return store.visibleRecipes.filter { recipe in
            !recipe.isBeverage && !recipe.isUnplanned && !recipe.isUnavailable && !recipe.isManualOnly &&
                store.isSelectedCourseRecipe(recipe.id) && !disliked.contains("\(member.id)|\(recipe.id)") &&
                recipe.restrictionMatches(for: member).isEmpty && !recipe.requiresCompositionCheck(for: member) &&
                (recipe.nutrients[key]?.amount ?? 0) > 0
        }
        .sorted { ($0.nutrients[key]?.amount ?? 0) > ($1.nutrients[key]?.amount ?? 0) }
        .prefix(3).map { $0 }
    }

    private func number(_ value: Double) -> String {
        value >= 10 ? String(Int(value.rounded())) : value.formatted(.number.precision(.fractionLength(0...1)))
    }

    var body: some View {
        let snapshot = makeSnapshot()
        let energyDays = snapshot.counted.filter(\.hasEnergy)
        ScrollViewReader { scroll in
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                peoplePicker
                if store.state.phoneOwner?.id == member.id {
                    PersonalProgressLink(ownerID: member.id)
                }
                Picker("Источник", selection: $source) {
                    ForEach(IntakeSource.allCases) { Text(L10n.text($0.title)).tag($0) }
                }.pickerStyle(.segmented)
                WeekSummaryCard(member: member, source: source, coverage: snapshot.coverage.map {
                    WeekSummaryCard.Row(key: $0.key, ratio: $0.ratio, hasCoverage: $0.coverage >= 0.75, exceedsLimit: $0.exceedsLimit)
                }, countedDays: snapshot.counted.count, meanKcal: energyDays.isEmpty ? nil
                    : energyDays.reduce(0) { $0 + $1.kcal } / Double(energyDays.count))
                    .id("summary-\(member.id)-\(source.rawValue)")
                if store.state.phoneOwner?.id == member.id {
                    NavigationLink {
                        BodyMeasurementsView(preferredMetric: .weight)
                    } label: {
                        HStack {
                            Label("Мои замеры", systemImage: "ruler")
                            Spacer(minLength: 8)
                            if let weight = member.weightKg { Text(BodyMetric.weight.text(weight)).monospacedDigit() }
                            Image(systemName: "chevron.right").font(.caption)
                        }.font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
                            .padding(14).background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 15))
                    }.buttonStyle(.plain)
                }
                if member.hidesEnergyNumbers {
                    Text("Калории этого человека не показываются: в профиле отмечено расстройство пищевого поведения.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    energyCard(snapshot)
                    macroCard(snapshot)
                }
                deficitCard(snapshot).id("deficits")
                micronutrientCard(snapshot)
                waterCard
                VStack(alignment: .leading, spacing: 6) {
                    Text("Нормы — рекомендуемое или достаточное суточное потребление по данным Национальных академий США для возраста и пола (NIH ODS). Расчёт идёт по известным ингредиентам рецептов, это ориентир, а не анализ и не назначение добавок.")
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Верхний предел указан для отдельных веществ. Оценка учитывает только еду с известным составом.")
                        .font(.caption2).foregroundStyle(Palette.muted)
                    Link(L10n.text("Источник норм"), destination: NutrientNorms.sourceURL)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.sage)
                }
            }.padding(.horizontal, 21).padding(.top, 12).padding(.bottom, 40)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(L10n.text("Статистика"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if memberID == nil { memberID = store.currentMember.id }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--screenshot-deficits") {
                DispatchQueue.main.async { scroll.scrollTo("deficits", anchor: .top) }
            }
            #endif
        }
        }
    }

    private var peoplePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.state.members) { person in
                    Button { memberID = person.id } label: {
                        Text(person.name).font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundStyle(person.id == member.id ? .white : Palette.ink)
                            .background(person.id == member.id ? Palette.sage : .white, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func card<Content: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text(title)).font(.system(size: 19, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                if let subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private func energyCard(_ snapshot: Snapshot) -> some View {
        let target = NutrientNorms.energy(for: member)
        let values = snapshot.days
        return card("Калории по дням", subtitle: target.map { L10n.format("Ориентир: ~%d ккал в день", Int($0.rounded())) }
                    ?? L10n.text("Укажите возраст в профиле, чтобы увидеть ориентир.")) {
            Chart {
                ForEach(values) { day in
                    BarMark(x: .value("День", store.dayLabels[day.day]), y: .value("ккал", day.kcal))
                        .foregroundStyle(day.day == store.currentDay ? Palette.terracotta : Palette.sage)
                        .cornerRadius(5)
                }
                if let target {
                    RuleMark(y: .value("Ориентир", target))
                        .foregroundStyle(Palette.ink.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 170)
            let counted = snapshot.counted
            if !counted.isEmpty {
                let mean = counted.reduce(0) { $0 + $1.kcal } / Double(counted.count)
                Text(target.map { L10n.format("В среднем ~%d ккал в день · %d%% ориентира", Int(mean.rounded()), Int((mean / $0 * 100).rounded())) }
                     ?? L10n.format("В среднем ~%d ккал в день", Int(mean.rounded())))
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
            } else {
                Text(source == .plan ? "В плане недели пока нет блюд для этого человека." : "В дневнике пока нет записей за эту неделю.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
        }
    }

    private var waterCard: some View {
        let goal = WaterBalance.goal(for: member)
        let days = (0..<7).map { (day: $0, ml: store.water(day: $0, memberID: member.id)) }
        let past = days.filter { $0.day <= store.currentDay }
        let mean = past.isEmpty ? 0 : past.reduce(0) { $0 + $1.ml } / past.count
        return card("Вода по дням", subtitle: L10n.format("Ориентир из напитков: %@ в день. Часть воды даёт еда.", litres(goal))) {
            Chart {
                ForEach(days, id: \.day) { item in
                    BarMark(x: .value("День", store.dayLabels[item.day]), y: .value("мл", item.ml))
                        .foregroundStyle(item.ml >= goal ? Palette.sage : Color(red: 0.36, green: 0.62, blue: 0.75))
                        .cornerRadius(5)
                }
                RuleMark(y: .value("Ориентир", goal))
                    .foregroundStyle(Palette.ink.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 150)
            Text(L10n.format("В среднем %@ в день · норма выполнена %d из %d дней", litres(mean),
                             past.filter { $0.ml >= goal }.count, past.count))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
            if member.conditions.contains(.lowSalt) {
                Text(L10n.text("При болезнях почек или сердца объём жидкости обсудите с врачом."))
                    .font(.system(size: 12)).foregroundStyle(Palette.terracotta)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func litres(_ millilitres: Int) -> String {
        L10n.format("%@ л", (Double(millilitres) / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: L10n.languageCode))))
    }

    private struct MacroPoint: Identifiable {
        let day: String
        let name: String
        let kcal: Double
        var id: String { day + name }
    }

    private func macroCard(_ snapshot: Snapshot) -> some View {
        let points: [MacroPoint] = snapshot.days.flatMap { day -> [MacroPoint] in
            let label = store.dayLabels[day.day]
            return [
                MacroPoint(day: label, name: NutrientGuide.name("protein"), kcal: (day.nutrients["protein"] ?? 0) * 4),
                MacroPoint(day: label, name: NutrientGuide.name("fat"), kcal: (day.nutrients["fat"] ?? 0) * 9),
                MacroPoint(day: label, name: NutrientGuide.name("carbohydrate"), kcal: (day.nutrients["carbohydrate"] ?? 0) * 4)
            ]
        }
        return card("Белки, жиры, углеводы", subtitle: L10n.text("Энергия из каждого источника по дням, ккал")) {
            Chart(points) { point in
                BarMark(x: .value("День", point.day), y: .value("ккал", point.kcal))
                    .foregroundStyle(by: .value("Нутриент", point.name))
            }
            .chartForegroundStyleScale([
                NutrientGuide.name("protein"): Palette.sage,
                NutrientGuide.name("fat"): Palette.terracotta,
                NutrientGuide.name("carbohydrate"): Palette.ink.opacity(0.45)
            ])
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 170)
        }
    }

    private func deficitCard(_ snapshot: Snapshot) -> some View {
        let short = snapshot.coverage.filter(\.isShort).sorted { $0.ratio < $1.ratio }
        return card("Ниже ориентира", subtitle: NutrientNorms.daily(for: member) == nil
                    ? L10n.text("Для норм нужен возраст в профиле. Для беременности и кормления нормы не показываем.")
                    : L10n.text("В среднем за день по сравнению с нормой для возраста и пола")) {
            if snapshot.counted.isEmpty {
                Text("Нет данных за неделю.").font(.system(size: 12)).foregroundStyle(Palette.muted)
            } else if !snapshot.coverage.contains(where: { $0.coverage >= 0.75 }) {
                Text("Нет данных для расчёта.").font(.caption).foregroundStyle(Palette.muted)
            } else if short.isEmpty {
                Label(L10n.text("Всё, что удаётся посчитать, покрыто хотя бы на 80%."), systemImage: "checkmark.seal")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
            } else {
                ForEach(short.prefix(6)) { row in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(NutrientGuide.name(row.key)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(L10n.format("%d%% нормы", Int((row.ratio * 100).rounded())))
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.terracotta)
                        }
                        Text(L10n.format("До ориентира около %@ в день", "\(number(row.missing)) \(L10n.text(row.unit))"))
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        let options = sources(for: row.key)
                        if !options.isEmpty {
                            Text(L10n.format("Больше всего в: %@", options.map { L10n.text($0.title) }.joined(separator: ", ")))
                                .font(.system(size: 12)).foregroundStyle(Palette.sage)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if row.id != short.prefix(6).last?.id { Rectangle().fill(Palette.line).frame(height: 1) }
                }
            }
        }
    }

    private func micronutrientCard(_ snapshot: Snapshot) -> some View {
        let rows = snapshot.coverage.sorted { $0.ratio < $1.ratio }
        let visible = showAllNutrients ? rows : Array(rows.prefix(8))
        return card("Витамины и минералы", subtitle: L10n.text("Доля суточной нормы в среднем за день")) {
            if rows.isEmpty {
                Text("Нет данных для расчёта.").font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            ForEach(visible) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(NutrientGuide.name(row.key)).font(.system(size: 13)).foregroundStyle(Palette.ink)
                        Spacer()
                        Text("\(number(row.amount)) / \(number(row.norm)) \(L10n.text(row.unit))")
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                    if row.exceedsLimit, let limit = row.upperLimit {
                        Label(L10n.format("Выше верхнего предела (%@)", "\(number(limit)) \(L10n.text(row.unit))"),
                              systemImage: "exclamationmark.triangle")
                            .font(.caption2.weight(.semibold)).foregroundStyle(Palette.terracotta)
                    } else if row.coverage < 0.75 {
                        Text("Неполные данные").font(.caption2).foregroundStyle(Palette.muted)
                    }
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.line)
                            Capsule().fill(row.exceedsLimit || row.isShort ? Palette.terracotta : row.coverage >= 0.75 ? Palette.sage : Palette.muted.opacity(0.65))
                                .frame(width: max(4, width * min(1, row.ratio)))
                        }
                    }.frame(height: 7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(NutrientGuide.name(row.key))
                .accessibilityValue(L10n.format("%d%% нормы", Int((row.ratio * 100).rounded())))
            }
            if rows.count > 8 {
                Button(showAllNutrients ? L10n.text("Свернуть") : L10n.format("Ещё нутриенты: %d", rows.count - 8)) {
                    withAnimation { showAllNutrients.toggle() }
                }.font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
            }
        }
    }
}


/// The week at a glance: how many norms are met, what is short, what is close,
/// energy and water. The ring and bars grow in when the card appears.
struct WeekSummaryCard: View {
    struct Row: Identifiable {
        let key: String
        let ratio: Double
        let hasCoverage: Bool
        let exceedsLimit: Bool
        var id: String { key }
    }

    enum Band: String, CaseIterable {
        case low, close, high, incomplete

        var title: String {
            switch self {
            case .low: "Ниже"
            case .close: "Около"
            case .high: "Выше"
            case .incomplete: "Мало данных"
            }
        }

        var tint: Color {
            switch self {
            case .low: Palette.terracotta
            case .close: Palette.sage
            case .high: Palette.ink
            case .incomplete: Palette.muted
            }
        }

        init(row: Row) {
            if row.exceedsLimit { self = .high }
            else if !row.hasCoverage { self = .incomplete }
            else if row.ratio < 0.8 { self = .low }
            else if row.ratio <= 1.2 { self = .close }
            else { self = .high }
        }
    }

    @EnvironmentObject var store: LadStore
    let member: FamilyMember
    let source: IntakeSource
    let coverage: [Row]
    let countedDays: Int
    let meanKcal: Double?
    @State private var activeBand: Band?
    @State private var expanded = false

    var body: some View {
        let groups = Dictionary(grouping: coverage, by: Band.init(row:))
        let bands = Band.allCases.filter { groups[$0]?.isEmpty == false }
        let current = activeBand.flatMap { bands.contains($0) ? $0 : nil } ?? bands.first
        let rows = (groups[current ?? .low] ?? []).sorted {
            if $0.exceedsLimit != $1.exceedsLimit { return $0.exceedsLimit }
            return current == .high ? $0.ratio > $1.ratio : $0.ratio < $1.ratio
        }
        let alerts = coverage.filter(\.exceedsLimit).map { NutrientGuide.name($0.key) }
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Итог недели").font(.system(.title2, design: .serif, weight: .semibold))
                Text(L10n.format("%@ · дней с едой: %d", L10n.text(source.title), countedDays))
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { energyAndWater }
                VStack(spacing: 8) { energyAndWater }
            }
            if bands.isEmpty {
                Text(NutrientNorms.daily(for: member) == nil
                     ? L10n.text("Суточные ориентиры недоступны для этого профиля.")
                     : L10n.text("Нет данных за неделю.")).font(.caption).foregroundStyle(Palette.muted)
            } else {
                Text("Питательные вещества").font(.subheadline.weight(.semibold))
                if !alerts.isEmpty {
                    Label(L10n.format("Выше верхнего предела: %@", alerts.joined(separator: ", ")),
                          systemImage: "exclamationmark.triangle")
                        .font(.caption.weight(.semibold)).foregroundStyle(Palette.terracotta)
                }
                GeometryReader { geometry in
                    let spacing = 3.0
                    let width = max(0, geometry.size.width - spacing * Double(bands.count - 1))
                    HStack(spacing: spacing) {
                        ForEach(bands, id: \.self) { band in
                            Capsule().fill(band.tint.opacity(band == .incomplete ? 0.35 : 0.85))
                                .frame(width: width * Double(groups[band]?.count ?? 0) / Double(coverage.count))
                        }
                    }
                }.frame(height: 6).accessibilityHidden(true)
                ChipFlow(spacing: 6) {
                    ForEach(bands, id: \.self) { band in
                        let selected = current == band
                        Button { activeBand = band; expanded = false } label: {
                            Text(L10n.format("%@ · %d", L10n.text(band.title), groups[band]?.count ?? 0))
                                .font(.caption.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(selected ? .white : band.tint)
                                .padding(.horizontal, 9).frame(minHeight: 36)
                                .background(selected ? band.tint : Palette.canvas, in: Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                ForEach(expanded ? rows : Array(rows.prefix(2))) { row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(NutrientGuide.name(row.key))
                        Spacer(minLength: 8)
                        if current == .incomplete {
                            Text("Частичная оценка").foregroundStyle(Palette.muted)
                        } else {
                            Text(row.ratio.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                                .foregroundStyle(current?.tint ?? Palette.ink)
                        }
                    }.font(.caption)
                }
                if rows.count > 2 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    } label: {
                        Label(expanded ? "Свернуть" : "Показать все в группе", systemImage: expanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                    }.tint(Palette.sage)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Palette.ink)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private var energyAndWater: some View {
        if !member.hidesEnergyNumbers {
            let energy = meanKcal.map { L10n.format("~%d ккал", Int($0.rounded())) } ?? L10n.text("Нет записей")
            let target = NutrientNorms.energy(for: member).map { L10n.format("Ориентир ~%d ккал", Int($0.rounded())) }
            gauge("Энергия", icon: "flame", value: energy, detail: target)
        }
        let waterDays = (0...max(0, min(6, store.currentDay))).map { store.water(day: $0, memberID: member.id) }.filter { $0 > 0 }
        let water = waterDays.isEmpty ? L10n.text("Нет записей") : L10n.format("%d мл", waterDays.reduce(0, +) / waterDays.count)
        let detail = waterDays.isEmpty ? nil : L10n.format("Дней с записями: %d", waterDays.count)
        gauge("Вода", icon: "drop", value: water, detail: detail)
    }

    private func gauge(_ title: String, icon: String, value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(L10n.text(title), systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
            if let detail { Text(detail).font(.caption2).foregroundStyle(Palette.muted) }
        }.fixedSize(horizontal: true, vertical: false).padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
    }
}
