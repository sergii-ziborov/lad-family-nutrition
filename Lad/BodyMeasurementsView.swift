import Charts
import SwiftUI

struct BodyMeasurementsView: View {
    @EnvironmentObject private var store: LadStore
    @State private var metric = BodyMetric.weight
    @State private var days = 30
    @State private var ownerChoice: String?
    @State private var editing: BodyMeasurement?
    @State private var deletion: BodyMeasurement?
    @State private var export: DiaryExport?
    @State private var exportFailed = false
    private var locale: Locale { Locale(identifier: L10n.languageCode) }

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
        let points = period.compactMap { entry in entry[metric].map { MeasurementPoint(id: entry.id, date: entry.measuredAt, value: $0) } }
        return LazyVStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Label(owner.name, systemImage: "lock.shield").font(.subheadline.weight(.medium)).foregroundStyle(Palette.paleSage)
                Text("Динамика тела").font(.system(.largeTitle, design: .serif, weight: .semibold))
                Button {
                    editing = BodyMeasurement(memberID: owner.id, measuredAt: .now)
                } label: {
                    Label("Добавить замер", systemImage: "plus").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 15).padding(.vertical, 11)
                        .foregroundStyle(Palette.ink).background(Palette.paleSage, in: Capsule())
                }.buttonStyle(.plain)
            }.foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.ink.gradient, in: RoundedRectangle(cornerRadius: 25))

            metricPicker(entries)
            VStack(alignment: .leading, spacing: 13) {
                Picker("Период", selection: $days) {
                    Text("7 дней").tag(7)
                    Text("30 дней").tag(30)
                    Text("90 дней").tag(90)
                    Text("Всё время").tag(0)
                }.pickerStyle(.segmented)
                metricChart(points, profileWeight: entries.contains(where: { $0.kilograms != nil }) ? nil : owner.weightKg)
            }.padding(15).background(.white, in: RoundedRectangle(cornerRadius: 22))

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

    private func metricPicker(_ entries: [BodyMeasurement]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BodyMetric.allCases) { item in
                    let recent = entries.last { $0[item] != nil }?[item]
                    Button { metric = item } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text(L10n.text(item.title)).font(.subheadline.weight(.semibold))
                                if metric == item {
                                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).accessibilityHidden(true)
                                }
                            }
                            Text(recent.map { item.text($0) } ?? L10n.text("Не указано"))
                                .font(.caption).foregroundStyle(Palette.muted)
                        }.fixedSize(horizontal: true, vertical: false).padding(.horizontal, 12).padding(.vertical, 10)
                            .background(metric == item ? Palette.paleSage : .white, in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain).accessibilityAddTraits(metric == item ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden)
    }

    private struct MeasurementPoint: Identifiable {
        let id: String
        let date: Date
        let value: Double
    }

    private func metricChart(_ points: [MeasurementPoint], profileWeight: Double?) -> some View {
        let minimum = points.map(\.value).min() ?? 0
        let maximum = points.map(\.value).max() ?? 1
        let padding = max(1, (maximum - minimum) * 0.18)
        let bottom = max(0, minimum - padding)
        return VStack(alignment: .leading, spacing: 11) {
            Text(L10n.text(metric.title)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
            if let first = points.first, let last = points.last {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) { chartValue(last, since: first, count: points.count) }
                    VStack(alignment: .leading, spacing: 6) { chartValue(last, since: first, count: points.count) }
                }
                let datePadding: TimeInterval = first.date == last.date ? 43_200 : 0
                Chart(points) { point in
                    AreaMark(x: .value(L10n.text("Дата"), point.date), yStart: .value("", bottom),
                             yEnd: .value(L10n.text(metric.title), point.value))
                        .foregroundStyle(.linearGradient(colors: [Palette.sage.opacity(0.30), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value(L10n.text("Дата"), point.date), y: .value(L10n.text(metric.title), point.value))
                        .foregroundStyle(Palette.sage).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(x: .value(L10n.text("Дата"), point.date), y: .value(L10n.text(metric.title), point.value))
                        .foregroundStyle(Palette.sage).symbolSize(28)
                }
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
                Text(L10n.format("Замеров за период: %d", points.count)).font(.caption).foregroundStyle(Palette.muted)
            } else {
                Label("За этот период нет измерений.", systemImage: "chart.xyaxis.line").font(.subheadline).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
                if metric == .weight, let profileWeight {
                    Text(L10n.format("В профиле: %@ · без даты измерения", metric.text(profileWeight)))
                        .font(.caption).foregroundStyle(Palette.muted)
                }
            }
        }
    }

    @ViewBuilder private func chartValue(_ last: MeasurementPoint, since first: MeasurementPoint, count: Int) -> some View {
        Text(metric.text(last.value)).font(.system(.largeTitle, design: .serif, weight: .semibold)).monospacedDigit()
        if count > 1 {
            Text(L10n.format("%@ за период", metric.text(last.value - first.value, signed: true)))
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
                    ForEach(BodyMetric.allCases) { item in
                        LabeledContent {
                            TextField(item.unit, text: Binding(get: { values[item] ?? "" }, set: { values[item] = $0 }))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(minWidth: 64, idealWidth: 86, maxWidth: 105)
                                .accessibilityLabel(L10n.text(item.title) + ", " + item.unit)
                        } label: { Text(L10n.text(item.title)) }
                    }
                } header: { Text("Что измерили") } footer: { Text("Заполните хотя бы один показатель. Обхваты записываются в сантиметрах.") }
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
            let normalized = value.replacingOccurrences(of: ",", with: ".")
            guard let amount = Double(normalized), item.range.contains(amount) else {
                error = L10n.format("Проверьте «%@»: от %@ до %@.", L10n.text(item.title),
                                    item.text(item.range.lowerBound), item.text(item.range.upperBound))
                return
            }
            draft[item] = amount
        }
        guard BodyMetric.allCases.contains(where: { draft[$0] != nil }) else { error = L10n.text("Запишите хотя бы один замер."); return }
        if store.saveBodyMeasurement(draft) { dismiss() }
        else { error = L10n.text("Проверьте дату и заметку (до 1000 символов).") }
    }
}
