import Charts
import SwiftUI

struct BodyMeasurementsView: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var preferredMetric: BodyMetric? = nil
    @State private var metric: BodyMetric?
    private var selectedMetric: BodyMetric { metric ?? preferredMetric ?? .waist }
    @State private var days = 30
    @State private var chartDate: Date?
    @State private var ownerChoice: String?
    @State private var editing: BodyMeasurement?
    @State private var deletion: BodyMeasurement?
    @State private var export: DiaryExport?
    @State private var exportFailed = false
    private var locale: Locale { Locale(identifier: L10n.languageCode) }
    private var selectedGroup: MeasurementGroup {
        MeasurementGroup.allCases.first { $0.metrics.contains(selectedMetric) } ?? .torso
    }

    var body: some View {
        ScrollView {
            if let owner = store.state.phoneOwner {
                dashboard(owner).padding(20)
            } else {
                ownerSetup.padding(20)
            }
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(L10n.text("Мои замеры"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { BodyMeasurementEditor(entry: $0) }
        .sheet(item: $export) { DiaryShareSheet(export: $0) }
        .onChange(of: metric) { chartDate = nil }
        .onChange(of: days) { chartDate = nil }
        .alert("Не удалось экспортировать данные", isPresented: $exportFailed) { Button("Готово", role: .cancel) {} }
        .confirmationDialog("Удалить измерение?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { if let deletion { store.removeBodyMeasurement(deletion) }; deletion = nil }
            Button("Отмена", role: .cancel) { deletion = nil }
        } message: { Text("Запись исчезнет из истории. Текущий вес в профиле не изменится.") }
    }

    private var ownerSetup: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "iphone.gen3").font(.title2).foregroundStyle(Palette.sage)
                .frame(width: 54, height: 54).background(Palette.paleSage, in: Circle())
            Text("Кто пользуется этим iPhone?")
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
            Text("Выберите свой профиль. Журнал замеров будет доступен только ему на этом iPhone.")
                .foregroundStyle(Palette.muted)
            ForEach(store.state.members) { member in
                Button { ownerChoice = member.id } label: {
                    HStack(spacing: 12) {
                        Text(member.initials).font(.system(.headline, design: .serif))
                            .frame(width: 38, height: 38).background(Palette.paleSage, in: Circle())
                        Text(member.name).font(.headline)
                        Spacer()
                        Image(systemName: ownerChoice == member.id ? "checkmark.circle.fill" : "circle").foregroundStyle(Palette.sage)
                    }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain).accessibilityAddTraits(ownerChoice == member.id ? .isSelected : [])
            }
            Button {
                if let ownerChoice { _ = store.identifyPhoneOwner(ownerChoice) }
            } label: { Text("Это мой телефон").frame(maxWidth: .infinity).padding(6).foregroundStyle(.white) }
                .buttonStyle(.borderedProminent).disabled(ownerChoice == nil || store.protectedStateReadFailed)
        }.foregroundStyle(Palette.ink)
    }

    private func dashboard(_ owner: FamilyMember) -> some View {
        let entries = BodyJournal.entries(store.state, memberID: owner.id)
        let calendar = Calendar.current
        let cutoff = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: store.now)) ?? store.now
        let period = days == 0 ? entries : entries.filter { $0.measuredAt >= cutoff }
        let trend = BodyMetricTrend(metric: selectedMetric, entries: period)
        return LazyVStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { ownerLabel(owner); Spacer(minLength: 0); recordButton(owner) }
                VStack(alignment: .leading, spacing: 9) { ownerLabel(owner); recordButton(owner) }
            }.foregroundStyle(.white).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.ink.gradient, in: RoundedRectangle(cornerRadius: 25))

            NavigationLink { PersonalProgressView(ownerID: owner.id) } label: {
                HStack {
                    Label("Самочувствие и настроение", systemImage: "heart.text.square")
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                .padding(16).background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(.plain)

            NavigationLink {
                ProgressGalleryView(ownerID: owner.id)
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "camera").font(.title3).frame(width: 40, height: 40)
                        .background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 12))
                    Text("Фотографии прогресса").font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 7) {
                Text("Период сравнения").font(.subheadline.weight(.medium)).foregroundStyle(Palette.muted)
                Picker("Период сравнения", selection: $days) {
                    Text("7 дней").tag(7)
                    Text("30 дней").tag(30)
                    Text("90 дней").tag(90)
                    Text("Всё время").tag(0)
                }.pickerStyle(.segmented)
            }
            movementSummary(period, owner: owner)
            metricOverview(entries: entries, period: period)
            metricChart(trend, latest: entries.last { $0[selectedMetric] != nil }, profileWeight: owner.weightKg)
                .padding(15).background(.white, in: RoundedRectangle(cornerRadius: 22))

            HStack(alignment: .firstTextBaseline) {
                Text("История замеров").font(.system(.title2, design: .serif, weight: .semibold))
                Spacer(minLength: 8)
                if !entries.isEmpty {
                    Button { exportMeasurements(entries, owner: owner) } label: {
                        Label("CSV", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold))
                    }.accessibilityLabel(L10n.text("Экспорт замеров в CSV"))
                }
            }
            if period.isEmpty { Text("За этот период нет измерений.").font(.subheadline).foregroundStyle(Palette.muted) }
            ForEach(period.reversed()) { entry in historyRow(entry) }
            Label("Замеры хранятся на этом iPhone.", systemImage: "lock").font(.caption).foregroundStyle(Palette.muted)
        }.foregroundStyle(Palette.ink)
    }

    private func ownerLabel(_ owner: FamilyMember) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(owner.name, systemImage: "lock.shield").font(.system(.title3, design: .serif, weight: .semibold))
            if let weight = owner.weightKg {
                Button { metric = .weight } label: {
                    Text(BodyMetric.weight.text(weight)).font(.caption.weight(.medium)).monospacedDigit()
                }.buttonStyle(.plain).accessibilityLabel(L10n.format("Текущий вес: %@", BodyMetric.weight.text(weight)))
            }
        }
    }

    private func recordButton(_ owner: FamilyMember) -> some View {
        Button {
            editing = BodyMeasurement(memberID: owner.id, measuredAt: .now)
        } label: {
            Label("Добавить замер", systemImage: "plus").font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13).padding(.vertical, 10)
                .foregroundStyle(Palette.ink).background(Palette.paleSage, in: Capsule())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private func movementSummary(_ period: [BodyMeasurement], owner: FamilyMember) -> some View {
        let changes = BodyMetric.allCases.compactMap { item in
            BodyMetricTrend(metric: item, entries: period).change.map { (metric: item, value: $0) }
        }
        if !changes.isEmpty {
            let changed = changes.filter { BodyChange($0.value) != .stable }
            let increasing = changed.filter { BodyChange($0.value) == .increased }
            let decreasing = changed.filter { BodyChange($0.value) == .decreased }
            VStack(alignment: .leading, spacing: 10) {
                Text("За выбранный период").font(.system(.headline, design: .serif))
                if changed.isEmpty {
                    Label("Без заметных изменений", systemImage: "equal").font(.subheadline)
                } else {
                    ChipFlow(spacing: 7) {
                        if !increasing.isEmpty {
                            Label(L10n.format("Выросло: %d", increasing.count), systemImage: "arrow.up.right")
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background(Palette.peach, in: Capsule())
                        }
                        if !decreasing.isEmpty {
                            Label(L10n.format("Снизилось: %d", decreasing.count), systemImage: "arrow.down.right")
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background(Palette.paleSage, in: Capsule())
                        }
                    }.font(.caption.weight(.semibold))
                    if let weight = changes.first(where: { $0.metric == .weight }),
                       let onTrack = BodyChange(weight.value).matchesWeightGoal(owner) {
                        Button {
                            metric = .weight
                        } label: {
                            Label(L10n.format(onTrack ? "Вес %@ · по направлению к цели" : "Вес %@ · в обратную сторону",
                                              BodyMetric.weight.text(weight.value, signed: true)),
                                  systemImage: onTrack ? "scope" : "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(onTrack ? Palette.sage : Palette.terracotta)
                                .multilineTextAlignment(.leading)
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func metricOverview(entries: [BodyMeasurement], period: [BodyMeasurement]) -> some View {
        let group = selectedGroup
        let items = group.metrics.filter { $0 != .thigh || entries.contains { $0[.thigh] != nil } }
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Зона замеров", selection: Binding(get: { group }, set: { selected in
                if let first = selected.metrics.first { metric = selected == .torso ? .waist : first }
            })) {
                ForEach(MeasurementGroup.allCases) { section in Text(L10n.text(section.title)).tag(section) }
            }.pickerStyle(.segmented)
            if group != .weight {
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 13))
                layout {
                    let directions = Dictionary(uniqueKeysWithValues: items.compactMap { item in
                        BodyMetricTrend(metric: item, entries: period).change.map { (item, BodyChange($0)) }
                    })
                    MeasurementDiagram(selected: selectedMetric, metrics: items, directions: directions)
                        .frame(width: 106).frame(minHeight: 200)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(items) { item in metricRow(item, entries: entries, period: period) }
                    }.frame(maxWidth: .infinity).layoutPriority(1)
                }
                if let tapePlacement = selectedMetric.tapePlacement {
                    Label(L10n.text(tapePlacement), systemImage: "ruler")
                        .font(.caption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                } else if selectedMetric == .thigh {
                    Text("В прежних записях сторона не указана.").font(.caption).foregroundStyle(Palette.muted)
                }
            } else {
                metricRow(.weight, entries: entries, period: period)
            }
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 23))
    }

    private func metricRow(_ item: BodyMetric, entries: [BodyMeasurement], period: [BodyMeasurement]) -> some View {
        let recent = entries.last { $0[item] != nil }?[item]
        let change = BodyMetricTrend(metric: item, entries: period).change
        let isSelected = item == selectedMetric
        return Button { metric = item } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(L10n.text(item.title)).font(.subheadline.weight(.medium))
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark").font(.caption2.weight(.bold)).accessibilityHidden(true)
                    }
                }
                if let recent {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { rowNumbers(item, latest: recent, change: change) }
                        VStack(alignment: .leading, spacing: 3) { rowNumbers(item, latest: recent, change: change) }
                    }
                } else {
                    Text("Нет замеров").font(.caption).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(isSelected ? Palette.paleSage : Palette.canvas, in: RoundedRectangle(cornerRadius: 11))
        }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private func rowNumbers(_ item: BodyMetric, latest: Double, change: Double?) -> some View {
        Text(item.text(latest)).font(.caption.weight(.semibold)).monospacedDigit()
            .accessibilityLabel(L10n.format("Последний замер: %@", item.text(latest)))
        if let change {
            let direction = BodyChange(change)
            Label(item.text(change, signed: true), systemImage: direction.symbol)
                .font(.caption2.weight(.semibold)).monospacedDigit()
                .foregroundStyle(direction == .increased ? Palette.terracotta : direction == .decreased ? Palette.sage : Palette.muted)
                .accessibilityLabel(L10n.format("%@ за период", item.text(change, signed: true)))
        }
    }

    private func metricChart(_ trend: BodyMetricTrend, latest: BodyMeasurement?, profileWeight: Double?) -> some View {
        let points = trend.points
        let minimum = points.map(\.value).min() ?? 0
        let maximum = points.map(\.value).max() ?? 1
        let padding = max(1, (maximum - minimum) * 0.18)
        let bottom = max(0, minimum - padding)
        let highlighted = chartDate.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        return VStack(alignment: .leading, spacing: 11) {
            Text(L10n.text(selectedMetric.title)).font(.system(.title3, design: .serif, weight: .semibold)).foregroundStyle(Palette.ink)
            if let first = points.first, let last = points.last {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) { chartValue(last, change: trend.change) }
                    VStack(alignment: .leading, spacing: 6) { chartValue(last, change: trend.change) }
                }
                if trend.change != nil {
                    Text(L10n.format("Первый и последний замер за период: %@ → %@", selectedMetric.text(first.value), selectedMetric.text(last.value)))
                        .font(.caption).foregroundStyle(Palette.muted)
                }
                let datePadding: TimeInterval = first.date == last.date ? 43_200 : 0
                Chart {
                    ForEach(points) { point in
                        AreaMark(x: .value(L10n.text("Дата"), point.date), yStart: .value("", bottom),
                                 yEnd: .value(L10n.text(selectedMetric.title), point.value))
                            .foregroundStyle(.linearGradient(colors: [Palette.sage.opacity(0.30), .clear], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value(L10n.text("Дата"), point.date), y: .value(L10n.text(selectedMetric.title), point.value))
                            .foregroundStyle(Palette.sage).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        PointMark(x: .value(L10n.text("Дата"), point.date), y: .value(L10n.text(selectedMetric.title), point.value))
                            .foregroundStyle(point.id == highlighted?.id ? Palette.terracotta : Palette.sage)
                            .symbolSize(point.id == highlighted?.id ? 72 : 28)
                    }
                    if let highlighted {
                        RuleMark(x: .value(L10n.text("Дата"), highlighted.date)).foregroundStyle(Palette.terracotta.opacity(0.55))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3])).accessibilityHidden(true)
                    }
                }
                .chartXSelection(value: $chartDate)
                .chartXScale(domain: first.date.addingTimeInterval(-datePadding)...last.date.addingTimeInterval(datePadding))
                .chartYScale(domain: bottom...(maximum + padding))
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(locale))
                    }
                }
                .frame(height: 159)
                if let highlighted {
                    let day = highlighted.date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
                    Text("\(day) · \(selectedMetric.text(highlighted.value))").font(.caption.weight(.semibold)).foregroundStyle(Palette.ink)
                } else {
                    Text(L10n.format("Замеров за период: %d", points.count)).font(.caption).foregroundStyle(Palette.muted)
                }
            } else {
                Label("За этот период нет измерений.", systemImage: "chart.xyaxis.line").font(.subheadline).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                if let latest, let value = latest[selectedMetric] {
                    Text(L10n.format("Последний замер: %@", selectedMetric.text(value))).font(.caption).foregroundStyle(Palette.muted)
                } else if selectedMetric == .weight, let profileWeight {
                    Text(L10n.format("В профиле: %@ · без даты измерения", selectedMetric.text(profileWeight)))
                        .font(.caption).foregroundStyle(Palette.muted)
                }
            }
        }
    }

    @ViewBuilder private func chartValue(_ last: BodyMetricTrend.Point, change: Double?) -> some View {
        Text(selectedMetric.text(last.value)).font(.system(.largeTitle, design: .serif, weight: .semibold)).monospacedDigit()
        if let change {
            Text(L10n.format("%@ за период", selectedMetric.text(change, signed: true)))
                .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                .padding(.horizontal, 8).padding(.vertical, 5).background(Palette.paleSage, in: Capsule())
        }
    }

    private func historyRow(_ entry: BodyMeasurement) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { editing = entry } label: {
                VStack(alignment: .leading, spacing: 7) {
                    Text(entry.measuredAt.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(locale)))
                        .font(.subheadline.weight(.semibold))
                    ForEach(BodyMetric.allCases) { item in
                        if let measured = entry[item] {
                            HStack(alignment: .firstTextBaseline) {
                                Text(L10n.text(item.title))
                                Spacer(minLength: 6)
                                Text(item.text(measured)).monospacedDigit()
                            }.font(.subheadline)
                        }
                    }
                    if !entry.note.isEmpty { Text(entry.note).font(.caption).foregroundStyle(Palette.muted) }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { deletion = entry } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                .foregroundStyle(Palette.terracotta).accessibilityLabel(L10n.text("Удалить измерение"))
        }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 17))
    }

    private func exportMeasurements(_ entries: [BodyMeasurement], owner: FamilyMember) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lad-export-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            let url = folder.appendingPathComponent("lad-measurements.csv")
            try Data(BodyJournal.csv(entries, name: owner.name).utf8).write(to: url, options: [.atomic, .completeFileProtection])
            export = DiaryExport(url: url)
        } catch { exportFailed = true }
    }
}

private struct BodyMeasurementEditor: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State var entry: BodyMeasurement
    @State private var values: [BodyMetric: String] = [:]
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Дата измерения", selection: $entry.measuredAt, in: ...Date.now)
                Section {
                    BodyMetricField(metric: .weight, values: $values)
                } footer: { Text("Заполните хотя бы один показатель. Обхваты записываются в сантиметрах.") }
                ForEach([MeasurementGroup.torso, .arms, .legs]) { group in
                    Section(L10n.text(group.title)) {
                        ForEach(group.metrics.filter { $0 != .thigh || entry[.thigh] != nil }) { item in
                            BodyMetricField(metric: item, values: $values)
                        }
                    }
                }
                Section {
                    TextField(L10n.text("Заметка"), text: $entry.note, axis: .vertical).lineLimit(2...5)
                    if let error { Text(error).font(.caption).foregroundStyle(Palette.terracotta) }
                }
            }.scrollContentBackground(.hidden).background(Palette.canvas)
                .navigationTitle(L10n.text("Записать замер")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).bold() }
                }
                .onAppear {
                    for item in BodyMetric.allCases {
                        values[item] = entry[item]?.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0...3)))
                    }
                }
        }
    }

    private func save() {
        var draft = entry
        for item in BodyMetric.allCases {
            let value = (values[item] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty { draft[item] = nil; continue }
            guard let amount = item.parse(value) else {
                error = item.invalidAmountMessage
                return
            }
            draft[item] = amount
        }
        guard BodyMetric.allCases.contains(where: { draft[$0] != nil }) else { error = L10n.text("Запишите хотя бы один замер."); return }
        if store.saveBodyMeasurement(draft) { dismiss() }
        else { error = L10n.text("Проверьте дату и заметку (до 1000 символов).") }
    }
}

struct BodyMetricField: View {
    let metric: BodyMetric
    @Binding var values: [BodyMetric: String]

    var body: some View {
        LabeledContent {
            TextField(metric.unit, text: Binding(get: { values[metric] ?? "" }, set: { values[metric] = $0 }))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(minWidth: 64, idealWidth: 86, maxWidth: 105)
                .accessibilityLabel(L10n.text(metric.title) + ", " + metric.unit)
        } label: { Text(L10n.text(metric.title)) }
    }
}
