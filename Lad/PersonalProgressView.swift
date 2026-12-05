import Charts
import SwiftUI

struct PersonalProgressView: View {
    @EnvironmentObject private var store: LadStore
    @EnvironmentObject private var progress: PersonalProgressStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ownerID: String
    @State private var editor: Editor?
    @State private var deletion: ProgressGoal?
    @State private var celebration: ProgressAward?

    private enum Editor: Identifiable {
        case checkIn(String)
        case goal(ProgressGoal, isNew: Bool)
        case award(ProgressAward)

        var id: String {
            switch self {
            case .checkIn(let day): "check-in-\(day)"
            case .goal(let goal, _): goal.id.uuidString
            case .award(let award): award.id
            }
        }
    }

    private var today: String { ProgressCalendar.key(store.now) }
    private var foodDays: Set<String> { store.progressFoodDays(for: ownerID) }
    private var journal: PersonalProgress { progress.journal(for: ownerID) }

    var body: some View {
        ScrollView {
            if let owner = store.state.phoneOwner, owner.id == ownerID {
                VStack(alignment: .leading, spacing: 17) {
                    hero(owner)
                    if progress.storageFailed {
                        Label("Не удалось открыть или сохранить личные отметки. Попробуйте открыть приложение снова.",
                              systemImage: "exclamationmark.triangle")
                            .font(.subheadline).foregroundStyle(Palette.terracotta)
                    }
                    checkInCard
                    goals
                    ProgressActivityCalendar(journal: journal, now: store.now) { editor = .checkIn($0) }
                    if journal.checkIns.values.contains(where: { $0.mood != nil || $0.wellbeing != nil }) {
                        WellbeingTrendCard(checkIns: journal.checkIns, now: store.now)
                    }
                    achievements
                    Label("Отметки и история входов хранятся на этом iPhone.", systemImage: "lock")
                        .font(.caption).foregroundStyle(Palette.muted)
                }.padding(18)
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Мой прогресс")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: foodDays) {
            guard store.state.phoneOwner?.id == ownerID else { return }
            progress.recognize(ownerID: ownerID, today: today, foodDays: foodDays)
        }
        .onChange(of: journal.awards) { old, new in
            guard store.state.phoneOwner?.id == ownerID else { return }
            if let fresh = ProgressAward.allCases.last(where: { old[$0] == nil && new[$0] != nil }) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.72)) { celebration = fresh }
            }
        }
        .overlay(alignment: .bottom) {
            if let celebration, store.state.phoneOwner?.id == ownerID {
                celebrationBanner(celebration)
                    .padding(.horizontal, 18).padding(.bottom, 8)
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.success, trigger: celebration) { _, new in new != nil }
        .sheet(item: $editor) { item in
            if store.state.phoneOwner?.id == ownerID {
                switch item {
                case .checkIn(let day):
                    CheckInEditor(day: day, draft: journal.checkIns[day] ?? DayCheckIn()) { entry in
                        guard store.state.phoneOwner?.id == ownerID else { return false }
                        return progress.saveCheckIn(entry, day: day, ownerID: ownerID, today: today, foodDays: foodDays)
                    }
                case .goal(let goal, let isNew):
                    ProgressGoalEditor(goal: goal, isNew: isNew) { draft in
                        guard store.state.phoneOwner?.id == ownerID else { return false }
                        return progress.saveGoal(draft, ownerID: ownerID, today: today, foodDays: foodDays)
                    }
                case .award(let award):
                    ProgressAwardDetail(award: award, earned: journal.awards[award])
                }
            }
        }
        .confirmationDialog("Удалить цель?", isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                guard let deletion, store.state.phoneOwner?.id == ownerID else { return }
                progress.removeGoal(deletion.id, ownerID: ownerID, today: today, foodDays: foodDays)
                self.deletion = nil
            }
            Button("Отмена", role: .cancel) { deletion = nil }
        }
    }

    private func hero(_ owner: FamilyMember) -> some View {
        let month = today.prefix(7)
        let count = journal.checkIns.keys.filter { $0.hasPrefix(month) }.count
        return VStack(alignment: .leading, spacing: 8) {
            Text(owner.name).font(.system(.largeTitle, design: .serif, weight: .semibold))
                .foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Label(L10n.format("Отметки за месяц · %d", count), systemImage: "calendar")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.paleSage)
            if let preference = owner.planningGoal {
                Label(L10n.text(preference.label), systemImage: "scope").font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.white.opacity(0.13), in: Capsule()).foregroundStyle(.white)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(19)
            .background {
                RoundedRectangle(cornerRadius: 23)
                    .fill(LinearGradient(colors: [Palette.ink, Palette.sage], startPoint: .bottomLeading, endPoint: .topTrailing))
                    .overlay(alignment: .trailing) {
                        Image(systemName: "leaf")
                            .font(.system(size: 110, weight: .ultraLight))
                            .rotationEffect(.degrees(-26)).offset(x: 15, y: 12)
                            .foregroundStyle(.white.opacity(0.15))
                            .accessibilityHidden(true)
                    }.clipShape(RoundedRectangle(cornerRadius: 23))
            }
    }

    private var checkInCard: some View {
        let entry = journal.checkIns[today]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Как вы сегодня?").font(.system(.title2, design: .serif, weight: .semibold)).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { ratingSummary(entry?.mood, "Настроение"); ratingSummary(entry?.wellbeing, "Самочувствие") }
                VStack(spacing: 8) { ratingSummary(entry?.mood, "Настроение"); ratingSummary(entry?.wellbeing, "Самочувствие") }
            }
            Button { editor = .checkIn(today) } label: {
                Label(L10n.text(entry == nil ? "Отметить день" : "Изменить отметку"), systemImage: entry == nil ? "plus" : "pencil")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(.white).background(Palette.sage, in: RoundedRectangle(cornerRadius: 13))
            }.buttonStyle(.plain).disabled(progress.storageFailed)
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 19))
    }

    private func ratingSummary(_ rating: CheckInRating?, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.text(title)).font(.caption).foregroundStyle(Palette.muted)
            Label(L10n.text(rating?.title ?? "Без отметки"), systemImage: rating?.symbol ?? "circle.dashed")
                .font(.subheadline.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityElement(children: .combine)
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Мои цели").font(.system(.title2, design: .serif, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 5)
                Button {
                    editor = .goal(ProgressGoal(startedOn: today), isNew: true)
                } label: {
                    Label("Добавить цель", systemImage: "plus").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 11).frame(minHeight: 44)
                        .background(Palette.paleSage, in: Capsule())
                }.buttonStyle(.plain).disabled(progress.storageFailed)
            }
            if journal.goals.isEmpty {
                Label("Выберите привычку или задайте свою цель.", systemImage: "flag")
                    .font(.subheadline).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(journal.goals.sorted { $0.completedOn == nil && $1.completedOn != nil }) { goal in
                    goalCard(goal)
                }
            }
        }
    }

    private func goalCard(_ goal: ProgressGoal) -> some View {
        let done = goal.completedOn != nil
        let count = done ? goal.target : min(goal.target, journal.count(for: goal, foodDays: foodDays, today: today))
        let countText = L10n.format(goal.kind == .custom ? "%d из %d шагов" : "%d из %d дней", count, goal.target)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.seal.fill" : goal.kind.symbol)
                    .font(.headline).foregroundStyle(Palette.sage).frame(width: 36, height: 36)
                    .background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(goal.label).font(.subheadline.weight(.semibold))
                    if let completed = goal.completedOn, let date = ProgressCalendar.date(completed) {
                        Text(L10n.format("Достигнута %@",
                                         date.formatted(.dateTime.day().month(.abbreviated).locale(ProgressCalendar.calendar.locale ?? .current))))
                            .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                    } else {
                        Text(countText).font(.caption).foregroundStyle(Palette.muted).monospacedDigit()
                    }
                }
                Spacer(minLength: 4)
                Menu {
                    Button("Изменить", systemImage: "pencil") { editor = .goal(goal, isNew: false) }
                    Button("Удалить", systemImage: "trash", role: .destructive) { deletion = goal }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(L10n.format("Действия для цели %@", goal.label))
                    .disabled(progress.storageFailed)
            }
            ProgressView(value: Double(count), total: Double(goal.target)).tint(Palette.sage)
                .accessibilityLabel(goal.label).accessibilityValue(countText)
            if !done && goal.kind == .custom {
                HStack(spacing: 9) {
                    Button {
                        progress.stepGoal(goal.id, by: 1, ownerID: ownerID, today: today, foodDays: foodDays)
                    } label: {
                        Label("Отметить шаг", systemImage: "plus").font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).frame(minHeight: 44).background(Palette.paleSage, in: Capsule())
                    }.buttonStyle(.plain)
                    if count > 0 {
                        Button {
                            progress.stepGoal(goal.id, by: -1, ownerID: ownerID, today: today, foodDays: foodDays)
                        } label: {
                            Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
                        }.buttonStyle(.plain).accessibilityLabel(L10n.text("Шаг назад"))
                    }
                }.disabled(progress.storageFailed)
            }
        }.padding(12).background(done ? Palette.paleSage.opacity(0.47) : .white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Достижения").font(.system(.title2, design: .serif, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text(L10n.format("%d из %d", journal.awards.count, ProgressAward.allCases.count))
                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage).monospacedDigit()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 126), spacing: 8)], spacing: 8) {
                ForEach(ProgressAward.allCases) { award in
                    let earned = journal.awards[award] != nil
                    Button { editor = .award(award) } label: {
                        VStack(spacing: 6) {
                            AwardSeal(award: award, earned: earned, size: 51)
                            Text(L10n.text(award.title)).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                        }.padding(8).frame(maxWidth: .infinity, minHeight: 92)
                            .background(earned ? Palette.paleSage.opacity(0.45) : Palette.canvas,
                                        in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain)
                        .accessibilityLabel(L10n.text(award.title))
                        .accessibilityValue(L10n.text(earned ? "Получено" : "Ещё не получено"))
                }
            }
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 19))
    }

    private func celebrationBanner(_ award: ProgressAward) -> some View {
        HStack(spacing: 6) {
            Button {
                celebration = nil
                editor = .award(award)
            } label: {
                HStack(spacing: 10) {
                    AwardSeal(award: award, earned: true, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Новое достижение").font(.caption).foregroundStyle(Palette.paleSage)
                        Text(L10n.text(award.title)).font(.subheadline.weight(.semibold))
                    }
                    Spacer(minLength: 0)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { celebration = nil } label: {
                Image(systemName: "xmark").font(.caption.weight(.semibold)).frame(width: 44, height: 44)
            }.buttonStyle(.plain).accessibilityLabel(L10n.text("Закрыть"))
        }
        .foregroundStyle(.white).padding(8)
        .background(Palette.ink, in: RoundedRectangle(cornerRadius: 17))
        .shadow(color: Palette.ink.opacity(0.22), radius: 8, y: 3)
        .task(id: award) {
            do { try await Task.sleep(for: .seconds(6)) }
            catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { celebration = nil }
        }
    }
}

private struct WellbeingTrendCard: View {
    private enum Metric: CaseIterable {
        case mood, wellbeing
        var title: String { self == .mood ? "Настроение" : "Самочувствие" }
        var color: Color { self == .mood ? Palette.terracotta : Palette.sage }
    }

    private struct Point: Identifiable {
        var id: Date { day }
        let day: Date
        let rating: CheckInRating
    }

    let checkIns: [String: DayCheckIn]
    let now: Date
    @State private var metric = Metric.mood

    var body: some View {
        let calendar = ProgressCalendar.calendar
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let points = checkIns.compactMap { key, entry -> Point? in
            guard let rating = metric == .mood ? entry.mood : entry.wellbeing,
                  let day = ProgressCalendar.date(key), day >= start, day <= today else { return nil }
            return Point(day: day, rating: rating)
        }.sorted { $0.day < $1.day }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Динамика").font(.system(.title2, design: .serif, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                Text("30 дней").font(.caption).foregroundStyle(Palette.muted)
            }
            Picker("Показатель", selection: $metric) {
                ForEach(Metric.allCases, id: \.self) { Text(L10n.text($0.title)).tag($0) }
            }.pickerStyle(.segmented)
            if points.isEmpty {
                Text("За этот период нет отметок.").font(.subheadline).foregroundStyle(Palette.muted).padding(.vertical, 12)
            } else {
                Chart(points) { point in
                    if points.count > 1 {
                        LineMark(x: .value("Дата", point.day), y: .value("Оценка", point.rating.rawValue))
                            .foregroundStyle(metric.color)
                    }
                    PointMark(x: .value("Дата", point.day), y: .value("Оценка", point.rating.rawValue))
                        .foregroundStyle(metric.color).symbolSize(40)
                        .accessibilityLabel(point.day.formatted(.dateTime.day().month(.abbreviated).locale(calendar.locale ?? .current)))
                        .accessibilityValue(L10n.text(point.rating.title))
                }.chartYScale(domain: 0.7...5.3)
                    .chartXScale(domain: start...today)
                    .chartYAxis { AxisMarks(values: [1, 2, 3, 4, 5]) }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) {
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .frame(height: 130)
            }
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 19))
    }
}

struct PersonalProgressLink: View {
    let ownerID: String

    var body: some View {
        NavigationLink {
            PersonalProgressView(ownerID: ownerID)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .frame(width: 40, height: 40).background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Мой прогресс").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                    Text("Самочувствие, цели и активность").font(.caption).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 3)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }.foregroundStyle(Palette.sage).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }
}

private struct ProgressActivityCalendar: View {
    private enum Mode { case routine, visits }
    let journal: PersonalProgress
    let now: Date
    let edit: (String) -> Void
    @State private var mode = Mode.routine
    @State private var monthOffset = 0
    @State private var selection: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
    private var calendar: Calendar { ProgressCalendar.calendar }
    private var month: Date { calendar.date(byAdding: .month, value: monthOffset, to: now) ?? now }
    private var dateStyle: Date.FormatStyle { .dateTime.weekday(.wide).day().month(.wide).locale(calendar.locale ?? .current) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Карта активности").font(.system(.title2, design: .serif, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Picker("Вид активности", selection: $mode) {
                Text("Как прошёл день").tag(Mode.routine)
                Text("Входы").tag(Mode.visits)
            }.pickerStyle(.segmented)
            monthNavigation
            calendarGrid
            legend
            if let selection {
                dayDetails(selection)
            }
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 19))
    }

    private var monthNavigation: some View {
        HStack {
            monthButton("chevron.left", name: "Предыдущий месяц", offset: -1)
            Text(L10n.monthTitle(month))
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            monthButton("chevron.right", name: "Следующий месяц", offset: 1).disabled(monthOffset == 0)
        }.foregroundStyle(Palette.sage)
    }

    private func monthButton(_ image: String, name: String, offset: Int) -> some View {
        Button {
            monthOffset += offset
            selection = nil
        } label: {
            Image(systemName: image).font(.caption.weight(.semibold)).frame(width: 39, height: 44)
                .contentShape(Rectangle())
        }.accessibilityLabel(L10n.text(name))
    }

    private var calendarGrid: some View {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let days = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let first = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        return LazyVGrid(columns: columns, spacing: 3) {
            ForEach(0..<7, id: \.self) { index in
                let weekday = (calendar.firstWeekday - 1 + index) % 7
                Text(calendar.shortStandaloneWeekdaySymbols[weekday].capitalized)
                    .font(.caption2.weight(.semibold)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            ForEach(0..<(first + days), id: \.self) { index in
                if index < first {
                    Color.clear.frame(height: 44).accessibilityHidden(true)
                } else if let date = calendar.date(byAdding: .day, value: index - first, to: start) {
                    dayCell(date)
                }
            }
        }
    }

    private func dayCell(_ date: Date) -> some View {
        let day = ProgressCalendar.key(date)
        let entry = journal.checkIns[day]
        let visits = journal.visits[day] ?? 0
        let future = day > ProgressCalendar.key(now)
        let selected = selection.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let fill = mode == .routine ? (entry?.outcome?.color ?? (entry == nil ? Palette.canvas : Palette.line))
            : (visits == 0 ? Palette.canvas : visitColor(visits))
        let dark = mode == .visits ? visits >= 3 : entry?.outcome == .successful
        return Button {
            selection = date
        } label: {
            VStack(spacing: 2) {
                Text(calendar.component(.day, from: date).formatted()).font(.caption.weight(.semibold))
                if mode == .routine, let entry {
                    Image(systemName: entry.outcome?.symbol ?? "circle.fill").font(.system(size: 7, weight: .bold))
                } else if mode == .visits && visits > 0 {
                    Text(visits > 9 ? "9+" : visits.formatted()).font(.system(size: 9, weight: .semibold))
                }
            }.foregroundStyle(dark ? .white : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.sage, lineWidth: selected ? 2 : 0) }
                .opacity(future ? 0.38 : 1)
        }.buttonStyle(.plain).disabled(future)
            .accessibilityLabel(date.formatted(dateStyle))
            .accessibilityValue(mode == .visits ? L10n.format("Входы · %d", visits)
                                : L10n.text(entry?.outcome?.title ?? (entry == nil ? "Без отметки" : "Есть отметка")))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var legend: some View {
        ChipFlow(spacing: 8) {
            if mode == .routine {
                ForEach(DayOutcome.allCases) { outcome in
                    Label(L10n.text(outcome.title), systemImage: outcome.symbol)
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .foregroundStyle(outcome == .successful ? .white : Palette.ink)
                        .background(outcome.color, in: Capsule())
                }
                Text("Без отметки").foregroundStyle(Palette.muted)
            } else {
                Text("Меньше входов").foregroundStyle(Palette.muted)
                ForEach(1...4, id: \.self) { visits in
                    RoundedRectangle(cornerRadius: 3).fill(visitColor(visits)).frame(width: 13, height: 13)
                        .accessibilityHidden(true)
                }
                Text("Больше входов").foregroundStyle(Palette.muted)
            }
        }.font(.caption2.weight(.medium))
    }

    private func visitColor(_ visits: Int) -> Color {
        Palette.sage.opacity([0.02, 0.19, 0.37, 0.82, 1][min(4, max(0, visits))])
    }

    private func dayDetails(_ date: Date) -> some View {
        let key = ProgressCalendar.key(date)
        let entry = journal.checkIns[key]
        return VStack(alignment: .leading, spacing: 6) {
            Text(date.formatted(dateStyle)).font(.subheadline.weight(.semibold))
            if mode == .visits {
                Text(L10n.format("Входы · %d", journal.visits[key] ?? 0)).font(.caption).foregroundStyle(Palette.muted)
            } else {
                Text(L10n.text(entry?.outcome?.title ?? (entry == nil ? "Без отметки" : "Есть отметка")))
                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                if let mood = entry?.mood {
                    Text(L10n.format("Настроение · %@", L10n.text(mood.title))).font(.caption)
                }
                if let wellbeing = entry?.wellbeing {
                    Text(L10n.format("Самочувствие · %@", L10n.text(wellbeing.title))).font(.caption)
                }
                if let note = entry?.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(Palette.muted)
                }
                Button(entry == nil ? "Отметить день" : "Изменить отметку") { edit(key) }
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
    }
}

private extension DayOutcome {
    var color: Color {
        switch self {
        case .successful: Palette.sage
        case .mixed: Palette.paleSage
        case .difficult: Palette.peach
        }
    }
}

private struct CheckInEditor: View {
    @Environment(\.dismiss) private var dismiss
    let day: String
    @State var draft: DayCheckIn
    let save: (DayCheckIn) -> Bool
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                if let date = ProgressCalendar.date(day) {
                    Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide)
                        .locale(ProgressCalendar.calendar.locale ?? .current))).font(.headline)
                }
                Section("Настроение") {
                    ratingRow($draft.mood, title: "Настроение")
                }
                Section("Самочувствие") {
                    ratingRow($draft.wellbeing, title: "Самочувствие")
                }
                Section("Как прошёл день") {
                    Picker("Итог дня", selection: $draft.outcome) {
                        Text("Без отметки").tag(DayOutcome?.none)
                        ForEach(DayOutcome.allCases) { outcome in
                            Label(L10n.text(outcome.title), systemImage: outcome.symbol).tag(Optional(outcome))
                        }
                    }
                }
                Section("Заметка") {
                    TextField("Что повлияло на день?", text: $draft.note, axis: .vertical).lineLimit(2...5)
                        .onChange(of: draft.note) { _, value in if value.count > 600 { draft.note = String(value.prefix(600)) } }
                }
            }.scrollContentBackground(.hidden).background(Palette.canvas)
                .navigationTitle("Отметка дня").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") { if save(draft) { dismiss() } else { failed = true } }.fontWeight(.semibold)
                    }
                }
                .alert("Не удалось сохранить", isPresented: $failed) { Button("Готово", role: .cancel) {} }
        }
    }

    private func ratingRow(_ rating: Binding<CheckInRating?>, title: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) { ratingButtons(rating, title: title) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))]) { ratingButtons(rating, title: title) }
            }
            Text(L10n.text(rating.wrappedValue?.title ?? "Без отметки")).font(.caption).foregroundStyle(Palette.muted)
        }
    }

    private func ratingButtons(_ rating: Binding<CheckInRating?>, title: String) -> some View {
        ForEach(CheckInRating.allCases) { value in
            let selected = rating.wrappedValue == value
            Button {
                rating.wrappedValue = selected ? nil : value
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: value.symbol).font(.body)
                    Text(value.rawValue.formatted()).font(.caption2.weight(.semibold))
                }.frame(minWidth: 44, maxWidth: .infinity, minHeight: 47)
                    .foregroundStyle(selected ? .white : Palette.sage)
                    .background(selected ? Palette.sage : Palette.canvas, in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
                .accessibilityLabel(L10n.format("%@ · %@", L10n.text(title), L10n.text(value.title)))
                .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

private struct ProgressGoalEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var goal: ProgressGoal
    let isNew: Bool
    let save: (ProgressGoal) -> Bool
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                if isNew {
                    Picker("Тип цели", selection: $goal.kind) {
                        ForEach(ProgressGoalKind.allCases) { kind in Text(L10n.text(kind.title)).tag(kind) }
                    }
                }
                TextField("Название цели", text: $goal.title)
                    .onChange(of: goal.title) { _, value in if value.count > 80 { goal.title = String(value.prefix(80)) } }
                Stepper(value: $goal.target, in: 1...365) {
                    Text(L10n.format(goal.kind == .custom ? "Шаги · %d" : "Дни · %d", goal.target))
                }
                if goal.kind == .custom {
                    Text("Отмечайте каждый шаг вручную.").foregroundStyle(Palette.muted).font(.caption)
                } else {
                    Text("Дни засчитываются автоматически с даты создания цели.")
                        .foregroundStyle(Palette.muted).font(.caption)
                }
            }.scrollContentBackground(.hidden).background(Palette.canvas)
                .navigationTitle(L10n.text(isNew ? "Новая цель" : "Изменить цель")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") { if save(goal) { dismiss() } else { failed = true } }.fontWeight(.semibold)
                            .disabled(goal.kind == .custom && goal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .alert("Не удалось сохранить", isPresented: $failed) { Button("Готово", role: .cancel) {} }
        }
    }
}

private struct AwardSeal: View {
    let award: ProgressAward
    let earned: Bool
    let size: CGFloat

    private var color: Color {
        switch award {
        case .firstCheckIn: Palette.sage
        case .sevenCheckIns: Palette.terracotta
        case .visitStreak: Color(red: 0.67, green: 0.44, blue: 0.18)
        case .firstGoal: Color(red: 0.33, green: 0.38, blue: 0.60)
        }
    }

    var body: some View {
        ZStack {
            Image(systemName: "seal.fill")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(earned ? color.gradient : Palette.line.gradient)
            Circle().strokeBorder(earned ? .white.opacity(0.65) : Palette.muted.opacity(0.36), lineWidth: 1)
                .frame(width: size * 0.67, height: size * 0.67)
            Image(systemName: earned ? award.symbol : "lock.fill")
                .font(.system(size: size * 0.29, weight: .semibold))
                .foregroundStyle(earned ? .white : Palette.muted)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct ProgressAwardDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let award: ProgressAward
    let earned: String?
    @State private var animated = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 13) {
                    ZStack {
                        if earned != nil {
                            Image(systemName: "sparkles").font(.system(size: 155, weight: .ultraLight))
                                .foregroundStyle(Palette.terracotta.opacity(0.42))
                                .scaleEffect(animated ? 1 : 0.6).rotationEffect(.degrees(animated ? 0 : -32))
                                .accessibilityHidden(true)
                        }
                        AwardSeal(award: award, earned: earned != nil, size: 112)
                            .scaleEffect(animated || earned == nil ? 1 : 0.7)
                            .rotationEffect(.degrees(animated || earned == nil ? 0 : -16))
                    }.frame(height: 170)
                    Text(L10n.text(award.title)).font(.system(.title, design: .serif, weight: .semibold))
                    Text(L10n.text(award.requirement)).font(.subheadline).foregroundStyle(Palette.muted)
                    if let earned, let date = ProgressCalendar.date(earned) {
                        Label(L10n.format("Получено %@", date.formatted(.dateTime.day().month(.wide).year()
                            .locale(ProgressCalendar.calendar.locale ?? .current))), systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
                    }
                }.frame(maxWidth: .infinity).padding(22).multilineTextAlignment(.center)
            }.foregroundStyle(Palette.ink).background(Palette.canvas.ignoresSafeArea())
                .navigationTitle("Достижение").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
                }
        }.onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.54)) { animated = true }
        }.presentationDetents([.medium, .large])
    }
}
