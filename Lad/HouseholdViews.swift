import SwiftUI

struct FamilyView: View {
    @EnvironmentObject var store: LadStore
    let openInvitation: (URL) -> Void
    @State private var supplementName = ""
    @State private var showSupplement = false
    @State private var showMealTimes = false
    @State private var showSettings = false
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                PageTitle(eyebrow: "КАЖДОМУ СВОЁ", title: "Семья")
                NavigationLink { FamilyProfilesView(openInvitation: openInvitation) } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "person.2").font(.title3).frame(width: 43, height: 43)
                            .foregroundStyle(Palette.sage).background(.white.opacity(0.72), in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Состав семьи").font(.system(.title3, design: .serif, weight: .semibold))
                            Text(L10n.format("Профили · %d", store.state.members.count))
                                .font(.caption).foregroundStyle(Palette.sage)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
                    }.foregroundStyle(Palette.ink).padding(15)
                        .background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 19))
                }.buttonStyle(.plain)
                Button { showSettings = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "gearshape").font(.system(size: 21)).foregroundStyle(Palette.sage)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Мои настройки").font(.system(size: 15, weight: .semibold))
                            Text("Язык, напоминания и цены").font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Palette.sage)
                    }.foregroundStyle(Palette.ink).padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain)
                NavigationLink { FoodDiaryReport() } label: {
                    Label("Дневник, отчёты и CSV", systemImage: "chart.bar.doc.horizontal")
                        .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain).foregroundStyle(Palette.sage)
                NavigationLink { BodyMeasurementsView() } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "ruler").font(.title3).frame(width: 43, height: 43)
                            .foregroundStyle(Palette.ink).background(Palette.paleSage, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Мои замеры").font(.system(.title3, design: .serif, weight: .semibold))
                            Text("Вес, обхваты и динамика").font(.caption).foregroundStyle(Palette.paleSage)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }.foregroundStyle(.white).padding(15).background(Palette.ink.gradient, in: RoundedRectangle(cornerRadius: 19))
                }.buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Image(systemName: "iphone.gen3").foregroundStyle(Palette.sage)
                        Text("Ваши данные").font(.system(size: 16, weight: .semibold))
                    }
                    Text(L10n.text(ReleasePolicy.isStoreRelease ? "Меню и дневник сохраняются на этом iPhone." : "Данные на iPhone. Синхронизацию можно включить в настройках."))
                        .font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    Text(L10n.format("Локально сохранено прошлых недель: %d", store.archivedWeekCount))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                    if let warning = store.storageWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11)).foregroundStyle(Palette.terracotta)
                    }
                    if !ReleasePolicy.isStoreRelease {
                        Text(L10n.text(store.familyCloudStatus)).font(.system(size: 11)).foregroundStyle(Palette.sage)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 19))
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading(title: "Время приёмов в меню")
                    Text(L10n.format("Завтрак до %@ · обед до %@ · ужин до %@",
                                     store.mealCutoffText(for: 0), store.mealCutoffText(for: 1),
                                     store.mealCutoffText(for: 2)))
                        .font(.system(size: 12)).foregroundStyle(Palette.ink)
                    Button("Изменить время") { showMealTimes = true }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
                }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 19))
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeading(title: L10n.format("Сегодня у %@", store.currentMember.name))
                    let dayKinds = store.mealKinds(on: store.currentDay, forMember: store.currentMember.id)
                    let eaten = dayKinds.filter { store.isEaten(store.slot(store.currentDay, $0)) }.count
                    let planned = dayKinds.filter {
                        let slot = store.slot(store.currentDay, $0)
                        return slot.memberIDs.contains(store.currentMember.id) && !store.isSkipped(slot)
                    }.count
                    Text(L10n.format("Отмечено приёмов пищи: %d из %d", eaten, planned))
                        .font(.system(size: 14)).foregroundStyle(Palette.ink)
                    ProgressView(value: Double(eaten), total: Double(max(1, planned))).tint(Palette.sage)
                }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 19))
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeading(title: "Мои добавки")
                    Text("Личный журнал приёма добавок.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    ForEach(store.state.supplementsByMember[store.currentMember.id] ?? [], id: \.self) { name in
                        Button {
                            let key = "\(store.currentMember.id)-\(name)-\(store.supplementStamp)"
                            if store.state.takenSupplements.contains(key) { store.state.takenSupplements.remove(key) }
                            else { store.state.takenSupplements.insert(key) }
                        } label: {
                            HStack {
                                Image(systemName: store.state.takenSupplements.contains("\(store.currentMember.id)-\(name)-\(store.supplementStamp)") ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 22)).foregroundStyle(Palette.sage)
                                Text(name).foregroundStyle(Palette.ink)
                                Spacer()
                                Text("Сегодня").font(.system(size: 11)).foregroundStyle(Palette.muted)
                            }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 15))
                        }
                    }
                    Button { showSupplement = true } label: {
                        Label("Записать добавку", systemImage: "plus.circle.fill").font(.system(size: 14, weight: .semibold))
                    }
                }
            }.padding(.horizontal, 21).padding(.top, 20).padding(.bottom, 35)
        }.background(Palette.canvas.ignoresSafeArea())
            .sheet(isPresented: $showMealTimes) { MealTimesSheet() }
            .sheet(isPresented: $showSettings) { LanguageSettingsSheet() }
            .alert("Добавка", isPresented: $showSupplement) {
                TextField("Название и дозировка", text: $supplementName)
                Button("Записать") {
                    let trimmed = supplementName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && !(store.state.supplementsByMember[store.currentMember.id] ?? []).contains(trimmed) {
                        store.state.supplementsByMember[store.currentMember.id, default: []].append(trimmed)
                    }
                    supplementName = ""
                }
                Button("Отмена", role: .cancel) { supplementName = "" }
            } message: { Text("Прототип не проверяет состав, дозы и взаимодействия.") }
    }
}

struct FamilyProfilesView: View {
    @EnvironmentObject private var store: LadStore
    @ObservedObject private var purchases = AppPurchases.shared
    let openInvitation: (URL) -> Void
    @State private var newName = ""
    @State private var selectedPerson: FamilyMember?
    @State private var showAdd = false
    @State private var showFullFamily = false
    @State private var showInviteImporter = false
    @State private var restoreResult: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        if purchases.unlocked || store.state.members.count < AppPurchases.freeFamilySize { showAdd = true }
                        else { showFullFamily = true }
                    } label: {
                        profileAction("Добавить человека", icon: "plus.circle.fill")
                    }
                    Divider().padding(.leading, 54)
                    Button { showInviteImporter = true } label: {
                        profileAction("Открыть приглашение", icon: "envelope.open")
                    }
                }.buttonStyle(.plain).background(.white, in: RoundedRectangle(cornerRadius: 18))

                SectionHeading(title: "Люди", trailing: L10n.format("Профили · %d", store.state.members.count))
                    .padding(.top, 8)
                ForEach(Array(store.state.members.enumerated()), id: \.element.id) { index, member in
                    Button { selectedPerson = member } label: { profileRow(member, index: index) }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 21).padding(.vertical, 18)
        }.background(Palette.canvas.ignoresSafeArea())
            .navigationTitle("Состав семьи")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Восстановить покупки", systemImage: "arrow.clockwise") {
                            Task {
                                await purchases.restore()
                                restoreResult = purchases.message ?? L10n.text("Покупки восстановлены.")
                            }
                        }.disabled(purchases.isBusy)
                    } label: {
                        Image(systemName: "ellipsis.circle").accessibilityLabel(L10n.text("Покупки"))
                    }
                }
            }
            .fileImporter(isPresented: $showInviteImporter, allowedContentTypes: [FamilyPhoneInvite.fileType]) { result in
                if case .success(let url) = result { openInvitation(url) }
            }
            .sheet(item: $selectedPerson) { member in MemberEditor(member: member) }
            .sheet(isPresented: $showFullFamily) { FullFamilySheet() }
            .alert("Новый профиль", isPresented: $showAdd) {
                TextField("Имя", text: $newName)
                Button("Добавить") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { store.addMember(name) }
                    newName = ""
                }
                Button("Отмена", role: .cancel) { newName = "" }
            } message: { Text("Его участие в меню можно отметить отдельно для каждого приёма пищи.") }
            .alert("Восстановить покупки", isPresented: Binding(
                get: { restoreResult != nil },
                set: { if !$0 { restoreResult = nil } }
            )) {
                Button("Готово", role: .cancel) { restoreResult = nil }
            } message: { Text(restoreResult ?? "") }
    }

    private func profileAction(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.body.weight(.medium)).frame(width: 28).accessibilityHidden(true)
            Text(L10n.text(title)).font(.subheadline.weight(.semibold))
            Spacer(minLength: 5)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
        }.foregroundStyle(Palette.sage).padding(.horizontal, 13).frame(minHeight: 50).contentShape(Rectangle())
    }

    private func profileRow(_ member: FamilyMember, index: Int) -> some View {
        let colors = [Palette.paleSage, Palette.peach, Color(red: 0.87, green: 0.84, blue: 0.73)]
        let isOwner = store.state.phoneOwner?.id == member.id
        return HStack(spacing: 13) {
            Text(member.initials).font(.system(.title2, design: .serif, weight: .semibold))
                .frame(width: 46, height: 46).background(colors[index % colors.count], in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(member.name).font(.system(.headline, design: .serif, weight: .semibold))
                    if isOwner {
                        Image(systemName: "iphone.gen3").font(.caption).foregroundStyle(Palette.sage)
                            .accessibilityLabel(L10n.text("Владелец телефона"))
                    }
                }
                Text([member.ageLabel, L10n.text(member.goal)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Palette.muted)
                if isOwner, let height = member.heightCm, let weight = member.weightKg {
                    Text(L10n.format("Рост %.0f см · вес %.1f кг", height, weight))
                        .font(.caption).foregroundStyle(Palette.muted)
                }
                Text(portionCaption(member)).font(.caption).foregroundStyle(Palette.muted)
                if !member.allergies.isEmpty {
                    Text(L10n.format("Исключить: %@", member.allergies.map(L10n.text).joined(separator: ", ")))
                        .font(.caption).foregroundStyle(Palette.terracotta)
                }
            }
            Spacer(minLength: 5)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
        }.padding(12).foregroundStyle(Palette.ink).background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private func portionCaption(_ member: FamilyMember) -> String {
        if member.hidesEnergyNumbers {
            return PersonalPortions.isExplicitManual(member)
                ? L10n.format("Ручная порция: %d%% базовой", PersonalPortions.percent(member.portion))
                : L10n.text("Порция по возрасту")
        }
        if PersonalPortions.isExplicitManual(member) || PersonalPortions.isSpecialContext(member) {
            return L10n.format("Ручная порция: %d%% базовой", PersonalPortions.percent(member.portion))
        }
        if let energy = PersonalPortions.profileDailyEnergy(member) {
            return L10n.format("Ориентир · ~%d ккал/день", Int(energy.rounded()))
        }
        if PersonalPortions.usesCalculatedShare(member) {
            return L10n.format("Порция по профилю: %d%% базовой", PersonalPortions.percent(PersonalPortions.profileShare(member)))
        }
        return L10n.format("Ручная порция: %d%% базовой", PersonalPortions.percent(member.portion))
    }
}

struct LanguageSettingsSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(L10n.languageKey) private var language = "system"
    @AppStorage(PersonalSettings.notifications) private var notifications = false
    @AppStorage(PersonalSettings.iCloud) private var cloud = false
    @State private var notificationBusy = false
    @ObservedObject private var advertising = AdvertisingService.shared
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Цены продуктов", selection: Binding(
                        get: { store.referencePriceCountrySource },
                        set: { store.setReferencePriceCountry($0); Task { await store.refreshReferencePrices(announce: false) } }
                    )) {
                        ForEach(["system", "IL", "UA", "US", "personal"], id: \.self) { source in
                            Text(LadStore.priceCountrySourceTitle(source)).tag(source)
                        }
                    }
                    if store.referencePricesInDevelopment {
                        Text("Справочные цены для вашей страны в разработке. Сейчас есть Израиль, Украина и США; свои цены можно указать для любого продукта.")
                            .font(.caption).foregroundStyle(Palette.terracotta)
                    } else if store.referencePriceCountrySource == "system",
                       let country = ReferencePriceCountry(rawValue: store.referencePriceCountry) {
                        Text(country.title).font(.caption).foregroundStyle(Palette.muted)
                    }
                    if !store.referencePriceCountry.isEmpty {
                        Button("Обновить цены") { Task { await store.refreshReferencePrices() } }
                            .disabled(store.isUpdatingReferencePrices)
                        if store.isUpdatingReferencePrices { ProgressView() }
                        if let status = store.referencePriceStatus { Text(status).font(.caption).foregroundStyle(Palette.muted) }
                        if let period = countryPricePeriod {
                            Text(L10n.format("Данные за %@", period)).font(.caption).foregroundStyle(Palette.muted)
                        }
                        ForEach(countryPriceRecords, id: \.reference.seriesID) { record in
                            countryPriceRow(record)
                        }
                        if !shelfPriceRows.isEmpty {
                            Text("Средние цены сетей").font(.caption).foregroundStyle(Palette.muted)
                            ForEach(shelfPriceRows, id: \.reference!.seriesID) { price in
                                shelfPriceRow(price)
                            }
                        }
                    }
                } footer: {
                    Text("Средние по стране из официальной статистики, остальное — медиана цен крупных сетей. Ваши цены имеют приоритет; марка и сорт могут отличаться.")
                }
                Section {
                    Picker("Язык приложения", selection: $language) {
                        Text("Как на телефоне").tag("system")
                        Text("English").tag("en")
                        Text("Русский").tag("ru")
                        Text("Українська").tag("uk")
                    }.pickerStyle(.inline)
                }
                Section {
                    Toggle("Напоминания о дневнике", isOn: Binding(get: { notifications }, set: { enabled in
                        notificationBusy = true
                        Task { await store.setNotifications(enabled); notificationBusy = false }
                    })).disabled(notificationBusy)
                    Text(L10n.text(store.notificationStatus)).font(.caption).foregroundStyle(Palette.muted)
                    if notifications || store.notificationStatus == "Разрешите уведомления в настройках iPhone" {
                        Button("Открыть настройки iPhone") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                } header: { Text("Уведомления") } footer: {
                    Text("Напомним заполнить дневник. Блюда и калории скрыты на экране блокировки.")
                }
                Section {
                    if ReleasePolicy.isStoreRelease {
                        Label("Данные на этом iPhone", systemImage: "iphone")
                            .foregroundStyle(Palette.ink)
                    } else {
                    Toggle("Синхронизация iCloud", isOn: Binding(get: { cloud }, set: { enabled in
                        cloud = enabled
                        Task { await store.setPersonalCloud(enabled) }
                    })).disabled(!PersonalSettings.cloudAvailable)
                    Text(L10n.text(store.cloudSyncStatus)).font(.caption).foregroundStyle(Palette.muted)
                    if let date = store.cloudLastSync {
                        Text(L10n.format("Последняя синхронизация: %@", date.formatted(date: .abbreviated, time: .shortened))).font(.caption)
                    }
                    if cloud && PersonalSettings.cloudAvailable {
                        Button("Синхронизировать сейчас") { Task { await store.syncPersonalCloud() } }.disabled(store.isCloudSyncing)
                    }
                    }
                } footer: {
                    Text(L10n.text(ReleasePolicy.isStoreRelease
                         ? "Экспортируйте записи через «Поделиться»."
                         : "Меню, продукты и дневник — в вашем iCloud. Замеры остаются на этом iPhone."))
                }
                Section {
                    NavigationLink { FoodDiaryReport() } label: { Label("Дневник, отчёты и CSV", systemImage: "square.and.arrow.up") }
                    NavigationLink { BodyMeasurementsView() } label: { Label("Мои замеры", systemImage: "ruler") }
                }
                Section("О приложении") {
                    ForEach(LegalPage.allCases) { page in
                        NavigationLink { LegalDocumentView(page: page) } label: { Text(page.title) }
                    }
                }
                if advertising.privacyOptionsRequired {
                    Section {
                        Button("Настройки рекламной конфиденциальности") { Task { await advertising.privacyOptions() } }
                    }
                }
            }
            .navigationTitle("Мои настройки")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }.task {
            await store.refreshMealNotifications()
            if !PersonalSettings.cloudAvailable { store.cloudSyncStatus = "iCloud недоступен в этой сборке" }
        }
        .onChange(of: language) { _, _ in store.personalPreferenceChanged() }
    }

    private var countryPriceRecords: [ReferencePriceRecord] {
        store.referencePriceCatalog.records(country: store.referencePriceCountry)
            .sorted { L10n.text($0.productName).localizedStandardCompare(L10n.text($1.productName)) == .orderedAscending }
    }

    private var countryPricePeriod: String? {
        Set(countryPriceRecords.map(\.reference.period)).sorted().last
    }

    private var shelfPriceRows: [IngredientPrice] {
        store.shelfPrices
            .sorted { L10n.text($0.productName).localizedStandardCompare(L10n.text($1.productName)) == .orderedAscending }
    }

    @ViewBuilder private func countryPriceRow(_ record: ReferencePriceRecord) -> some View {
        let shown = FoodCost.price(for: record.productName, prices: store.ingredientPrices) ?? record.price
        let line = (shown.reference == nil ? "" : "≈ ")
            + FoodCost.money(shown.packagePrice, currency: shown.currency)
            + " · \(shown.packageQuantity.formatted()) \(L10n.text(shown.packageUnit))"
        let label = VStack(alignment: .leading, spacing: 2) {
            Text(L10n.text(record.productName)).foregroundStyle(Palette.ink)
            Text(line).font(.caption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        if IngredientCatalog.product(record.productName) != nil {
            NavigationLink { IngredientDetailView(name: record.productName) } label: { label }
        } else {
            label
        }
    }

    @ViewBuilder private func shelfPriceRow(_ price: IngredientPrice) -> some View {
        let shown = FoodCost.price(for: price.productName, prices: store.ingredientPrices) ?? price
        let line = (shown.reference == nil ? "" : "≈ ")
            + FoodCost.money(shown.packagePrice, currency: shown.currency)
            + " · \(shown.packageQuantity.formatted()) \(L10n.text(shown.packageUnit))"
        let label = VStack(alignment: .leading, spacing: 2) {
            Text(L10n.text(price.productName)).foregroundStyle(Palette.ink)
            Text(line).font(.caption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            if let pack = shown.reference?.sourceLabel, !pack.isEmpty {
                Text(pack).font(.caption2).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        if IngredientCatalog.product(price.productName) != nil {
            NavigationLink { IngredientDetailView(name: price.productName) } label: { label }
        } else {
            label
        }
    }
}

struct LegalDocumentView: View {
    let page: LegalPage
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(page.text(language: L10n.languageCode).components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, paragraph in
                    if paragraph.hasPrefix("#") {
                        Text(paragraph.trimmingCharacters(in: CharacterSet(charactersIn: "# \n")))
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                    } else {
                        Text(.init(paragraph)).font(.system(size: 14)).textSelection(.enabled)
                    }
                }
                if page == .terms { Link("Apple Standard EULA", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) }
            }.foregroundStyle(Palette.ink).padding(21)
        }.background(Palette.canvas).navigationTitle(page.title).navigationBarTitleDisplayMode(.inline)
    }
}

struct MealTimesSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @State private var draftSchedule: MealSchedule?
    @State private var warning = ""
    private var schedule: MealSchedule { draftSchedule ?? store.mealSchedule }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Завтрак до", selection: timeBinding(for: 0), displayedComponents: .hourAndMinute)
                    DatePicker("Обед до", selection: timeBinding(for: 1), displayedComponents: .hourAndMinute)
                    DatePicker("Ужин до", selection: timeBinding(for: 2), displayedComponents: .hourAndMinute)
                } header: {
                    Text("Ваши часы для меню")
                } footer: {
                    Text("Местное время. Отметить съеденное можно и позднее.")
                    Text("Плановые перекусы указаны в меню дня.")
                }
                if !warning.isEmpty { Text(warning).foregroundStyle(Palette.terracotta) }
            }
            .navigationTitle("Время приёмов пищи")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Сохранить") {
                        guard schedule.isValid else {
                            warning = "Время должно идти по порядку: завтрак, обед, ужин."
                            return
                        }
                        store.updateMealSchedule(schedule)
                        dismiss()
                    }.bold()
                }
            }
        }
    }
    private func timeBinding(for kind: Int) -> Binding<Date> {
        Binding(get: { date(schedule.endMinute(for: kind)) }, set: { value in
            var updated = schedule
            switch kind {
            case 0: updated.breakfastEnds = MealTiming.minuteOfDay(value)
            case 1: updated.lunchEnds = MealTiming.minuteOfDay(value)
            default: updated.dinnerEnds = MealTiming.minuteOfDay(value)
            }
            draftSchedule = updated
            warning = ""
        })
    }
    private func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60,
                              second: 0, of: store.now) ??
            Calendar.current.startOfDay(for: store.now).addingTimeInterval(TimeInterval(minute * 60))
    }
}

struct MemberEditor: View {
    struct Setup {
        let draft: ProfileSetupDraft
        let openInvitation: (URL) -> Void
        var goBack: (() -> Void)? = nil
    }

    @EnvironmentObject var store: LadStore
    @EnvironmentObject private var setupSession: ProfileSetupSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State var member: FamilyMember
    @State private var ageText = ""
    @State private var energyText = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var allergenQuery = ""
    @State private var excludedIngredientsText = ""
    @State private var showAllergens = false
    @State private var showVitamins = false
    @State private var showCalculation = false
    @State private var showEnergyGoal = false
    @State private var showHealth = false
    @State private var invitation: DiaryExport?
    @State private var invitationFailed = false
    @State private var showInvitationImporter = false
    @State private var showMeasurements = false
    @State private var initialMeasurements: [BodyMetric: String] = [:]
    @State private var setupFailed = false
    @State private var formOffset = 0
    @State private var hasRestoredScroll = false
    @State private var setupSection: ProfileSetupDraft.Section?
    let setup: Setup?
    private var isOwner: Bool { setup != nil || store.state.phoneOwner?.id == member.id }
    private var liveWeight: Double? { store.state.members.first { $0.id == member.id }?.weightKg }
    private var editsWeightHere: Bool { setup != nil || !isOwner }
    private let goals = ["Баланс", "Поддержание", "Снижение", "Набор", "Без цели по весу"]
    private let vitaminOptions: [(String, String)] = [
        ("vitamin_a", "Витамин A"), ("vitamin_c", "Витамин C"),
        ("vitamin_d", "Витамин D"), ("vitamin_e", "Витамин E"),
        ("vitamin_k", "Витамин K"), ("vitamin_b1", "Витамин B1"),
        ("vitamin_b2", "Витамин B2"), ("vitamin_b3", "Витамин B3"),
        ("vitamin_b6", "Витамин B6"), ("vitamin_b12", "Витамин B12")
    ]
    private let allergens = ["Молоко", "Яйцо", "Рыба", "Злаки с глютеном", "Пшеница", "Рожь", "Ячмень", "Овёс",
                             "Ракообразные", "Арахис", "Соя", "Орехи", "Сельдерей", "Горчица",
                             "Кунжут", "Диоксид серы и сульфиты", "Люпин", "Моллюски"]

    init(member: FamilyMember, setup: Setup? = nil) {
        let draft = setup?.draft ?? ProfileSetupDraft(member: member)
        self.setup = setup
        _member = State(initialValue: draft.member)
        _ageText = State(initialValue: draft.age)
        _energyText = State(initialValue: draft.energy)
        _heightText = State(initialValue: draft.height)
        _weightText = State(initialValue: draft.weight)
        _allergenQuery = State(initialValue: draft.allergenQuery)
        _excludedIngredientsText = State(initialValue: draft.excludedIngredientsText ?? (draft.member.excludedIngredients ?? []).joined(separator: ", "))
        _initialMeasurements = State(initialValue: draft.measurements)
        _showMeasurements = State(initialValue: draft.expanded.contains(.measurements))
        _showAllergens = State(initialValue: draft.expanded.contains(.allergens))
        _showHealth = State(initialValue: draft.expanded.contains(.health))
        _showCalculation = State(initialValue: draft.expanded.contains(.calculation))
        _showEnergyGoal = State(initialValue: draft.expanded.contains(.goal))
        _showVitamins = State(initialValue: draft.expanded.contains(.vitamins))
        _setupSection = State(initialValue: draft.section)
        _formOffset = State(initialValue: draft.scrollOffset)
    }
    private var visibleAllergens: [String] {
        guard !allergenQuery.isEmpty else { return allergens }
        return allergens.filter { $0.localizedStandardContains(allergenQuery) ||
            L10n.text($0).localizedStandardContains(allergenQuery) }
    }
    private func quantity(_ text: String, range: ClosedRange<Double>) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")),
              range.contains(value) else { return nil }
        return value
    }
    private var age: Int? { Int(ageText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var measurementIssue: String? {
        if !ageText.isEmpty && (age.map { (0...120).contains($0) } != true) {
            return L10n.text("Проверьте возраст: от 0 до 120 полных лет.")
        }
        if !heightText.isEmpty && quantity(heightText, range: 50...250) == nil {
            return L10n.text("Проверьте рост: от 50 до 250 см.")
        }
        if editsWeightHere && !weightText.isEmpty && BodyMetric.weight.parse(weightText) == nil {
            return L10n.text("Проверьте вес: от 10 до 500 кг.")
        }
        if (age ?? 0) >= 18, !energyText.isEmpty, !member.hidesEnergyNumbers,
           quantity(energyText, range: 1000...5000).flatMap({ Int(exactly: $0) }) == nil {
            return L10n.text("Проверьте ориентир: от 1000 до 5000 ккал/день.")
        }
        for metric in BodyMetric.circumferenceMetrics {
            if let value = initialMeasurements[metric], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               metric.parse(value) == nil { return metric.invalidAmountMessage }
        }
        return nil
    }
    private var previewMember: FamilyMember {
        var value = member
        value.ageYears = age
        value.heightCm = quantity(heightText, range: 50...250)
        value.weightKg = editsWeightHere ? BodyMetric.weight.parse(weightText) : liveWeight
        var seen = Set<String>()
        let exclusions = excludedIngredientsText.split { $0 == "," || $0.isNewline }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { item in item.contains(where: \.isLetter) && seen.insert(ProductNames.canonical(item)).inserted }
        value.excludedIngredients = exclusions.isEmpty ? nil : exclusions
        value.dailyEnergyTarget = quantity(energyText, range: 1000...5000).flatMap { Int(exactly: $0) }
        return value
    }
    private func labeledInput(_ label: String, text: Binding<String>, decimal: Bool = false) -> some View {
        HStack {
            Text(L10n.text(label)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            TextField(L10n.text("Не указано"), text: text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing).frame(width: 125)
                .accessibilityLabel(L10n.text(label))
        }
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    Section {
                        Group {
                            if let setup { ProfileSetupHeader(invitedName: setup.draft.invitation?.memberName) }
                            else { profileHeader }
                        }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    Section("Профиль и порции") {
                        TextField(L10n.text("Имя или псевдоним"), text: $member.name)
                            .textContentType(.givenName).textInputAutocapitalization(.words).id(ProfileSetupDraft.Section.details)
                        labeledInput("Возраст, полных лет", text: $ageText)
                        labeledInput("Рост, см", text: $heightText, decimal: true)
                        Picker("Пол для расчёта", selection: $member.energySex) {
                            Text("Не указано").tag(nil as EnergySex?)
                            ForEach(EnergySex.allCases, id: \.self) { Text(L10n.text($0.label)).tag(Optional($0)) }
                        }
                        if !isOwner { labeledInput("Вес для порций, кг", text: $weightText, decimal: true) }
                    }
                    if setup != nil { firstMeasurements }
                    Section {
                        DisclosureGroup(isExpanded: $showAllergens) {
                            TextField(L10n.text("Поиск аллергена"), text: $allergenQuery)
                                .textInputAutocapitalization(.never)
                            ForEach(visibleAllergens, id: \.self) { allergen in
                                Toggle(L10n.text(allergen), isOn: Binding(
                                    get: { member.allergies.contains(allergen) },
                                    set: { enabled in
                                        if enabled && !member.allergies.contains(allergen) { member.allergies.append(allergen) }
                                        else if !enabled { member.allergies.removeAll { $0 == allergen } }
                                    }
                                )).tint(Palette.sage)
                            }
                            Text("Ограничения учитываются по составу блюда. Для конкретной марки продукта учитывайте аллергены на упаковке.")
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        } label: { Label("Исключить аллергены", systemImage: "leaf") }
                            .id(ProfileSetupDraft.Section.allergens)
                        if !member.allergies.isEmpty {
                            Text(member.allergies.map(L10n.text).joined(separator: ", "))
                                .font(.caption).foregroundStyle(Palette.terracotta)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Label("Исключить продукты", systemImage: "list.bullet")
                                .font(.subheadline.weight(.medium))
                            TextField(L10n.text("Не указано"), text: $excludedIngredientsText, axis: .vertical)
                                .accessibilityLabel(L10n.text("Исключить продукты"))
                                .textInputAutocapitalization(.never)
                        }
                    } footer: {
                        Text("Перечислите продукты через запятую. Проверяйте состав и следы аллергенов на упаковке.")
                    }
                    healthSettings
                    Section {
                        Picker("Приоритет меню", selection: $member.planningGoal) {
                            Text("Баланс").tag(nil as MealPlanningGoal?)
                            ForEach(MealPlanningGoal.allCases, id: \.self) { Text(L10n.text($0.label)).tag(Optional($0)) }
                        }
                    } footer: {
                        if member.planningGoal == .recovery {
                            Text("Подбор обычных блюд по составу. Лечебный рацион согласуйте со специалистом.")
                        } else if member.planningGoal == .economy {
                            Text("Учитываются запасы и стоимость блюд с известными ценами.")
                        }
                    }
                    portionSettings
                    if (age ?? 0) >= 18 && !member.hidesEnergyNumbers {
                        Section {
                            DisclosureGroup("Ориентир питания", isExpanded: $showEnergyGoal) {
                                Picker("Ориентир", selection: $member.goal) {
                                    ForEach(goals, id: \.self) { Text(L10n.text($0)) }
                                }
                                labeledInput("Ручной ориентир, ккал/день", text: $energyText)
                                Text("Ручной ориентир заменяет расчёт. Снижение — 85% тарелки, набор — 115%. Это размер порции в семье, не назначение диеты.")
                                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                            }.id(ProfileSetupDraft.Section.goal)
                        }
                        Section {
                            DisclosureGroup("Учитывать витамины при подборе", isExpanded: $showVitamins) {
                            ForEach(vitaminOptions.indices, id: \.self) { index in
                                let (key, label) = vitaminOptions[index]
                                Toggle(L10n.text(label), isOn: Binding(
                                    get: { member.preferredVitaminKeys?.contains(key) == true },
                                    set: { enabled in
                                        var selected = member.preferredVitaminKeys ?? []
                                        if enabled { selected.insert(key) } else { selected.remove(key) }
                                        member.preferredVitaminKeys = selected
                                    }
                                )).tint(Palette.sage)
                                NutrientRoleLine(key: key)
                            }
                            Text("Приоритет при выборе блюд.")
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                            }.id(ProfileSetupDraft.Section.vitamins)
                            let selected = vitaminOptions.filter { member.preferredVitaminKeys?.contains($0.0) == true }
                            Text(selected.isEmpty ? L10n.text("Не выбраны") : selected.map { L10n.text($0.1) }.joined(separator: ", "))
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                    }
                    if let measurementIssue {
                        Text(measurementIssue).font(.system(size: 12)).foregroundStyle(Palette.terracotta)
                    }
                    if setup != nil { setupActions }
                }.scrollContentBackground(.hidden)
                    .background {
                        if let setup {
                            ProfileSetupScroll(savedOffset: setup.draft.scrollOffset) {
                                hasRestoredScroll = true
                            } onScroll: { offset in
                                if scenePhase == .active { formOffset = offset }
                            }.accessibilityHidden(true)
                        }
                    }
                    .background(Palette.canvas)
                    .task {
                        guard let section = setup?.draft.section else { return }
                        try? await Task.sleep(for: .milliseconds(180))
                        guard !Task.isCancelled, !hasRestoredScroll else { return }
                        proxy.scrollTo(section == .calculation ? .portions : section, anchor: .top)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .navigationTitle(L10n.text("Профиль")).navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if let goBack = setup?.goBack {
                            ToolbarItem(placement: .topBarLeading) { Button("Назад") { persistDraft(); goBack() } }
                        } else if setup == nil {
                            ToolbarItem(placement: .topBarLeading) { Button("Отмена") { dismiss() } }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(L10n.text(setup == nil ? "Сохранить" : "Готово"), action: save).bold().disabled(!canSave)
                        }
                    }
                    .sheet(item: $invitation) { DiaryShareSheet(export: $0) }
                    .alert("Не удалось создать приглашение", isPresented: $invitationFailed) { Button("Готово", role: .cancel) {} }
                    .alert("Не удалось сохранить профиль", isPresented: $setupFailed) { Button("Готово", role: .cancel) {} }
                    .fileImporter(isPresented: $showInvitationImporter, allowedContentTypes: [FamilyPhoneInvite.fileType]) { result in
                        if case .success(let url) = result { setup?.openInvitation(url) }
                    }
            }
        }.onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--screenshot-health") { showHealth = true }
            #endif
        }.onChange(of: age) { _, value in
            if let value, value < 18 { member.goal = "Без цели по весу" }
        }.onChange(of: expandedSections) { old, new in
            if let changed = old.symmetricDifference(new).first { setupSection = changed }
        }.onChange(of: draftProgress) { previous, progress in
            guard let progress, store.state.requiresProfileSetup else { return }
            var samePosition = previous
            samePosition?.scrollOffset = progress.scrollOffset
            setupSession.save(progress, scrolling: samePosition == progress && scenePhase == .active)
        }.onChange(of: scenePhase) { _, phase in
            if phase != .active { persistDraft() }
        }
    }

    private var expandedSections: Set<ProfileSetupDraft.Section> {
        let sections: [(ProfileSetupDraft.Section, Bool)] = [
            (.measurements, showMeasurements), (.allergens, showAllergens), (.health, showHealth),
            (.calculation, showCalculation), (.goal, showEnergyGoal), (.vitamins, showVitamins),
        ]
        return Set(sections.compactMap { $0.1 ? $0.0 : nil })
    }

    private var draftProgress: ProfileSetupDraft? {
        guard var draft = setup?.draft else { return nil }
        draft.member = member
        draft.age = ageText
        draft.height = heightText
        draft.weight = weightText
        draft.energy = energyText
        draft.allergenQuery = allergenQuery
        draft.excludedIngredientsText = excludedIngredientsText
        draft.measurements = initialMeasurements
        draft.expanded = expandedSections
        draft.section = setupSection
        draft.scrollOffset = formOffset
        return draft
    }

    private func persistDraft() {
        if let draftProgress, store.state.requiresProfileSetup { setupSession.save(draftProgress) }
    }

    private var firstMeasurements: some View {
        Section {
            DisclosureGroup(isExpanded: $showMeasurements) {
                labeledInput("Вес, кг", text: $weightText, decimal: true)
                ForEach(BodyMetric.newCircumferenceMetrics) { metric in
                    BodyMetricField(metric: metric, values: $initialMeasurements)
                }
            } label: { Label("Первые замеры", systemImage: "ruler") }
                .id(ProfileSetupDraft.Section.measurements)
        } footer: { Text("Укажите те замеры, которые хотите записать сегодня.") }
    }

    private var setupActions: some View {
        Section {
            Button(action: save) { Label("Открыть мой дневник", systemImage: "arrow.right").font(.headline) }
                .disabled(!canSave).id(ProfileSetupDraft.Section.finish)
            Button { showInvitationImporter = true } label: { Label("Открыть приглашение", systemImage: "envelope.open") }
            if let warning = setupSession.warning { Text(warning).font(.caption).foregroundStyle(Palette.terracotta) }
            if let warning = store.storageWarning { Text(warning).font(.caption).foregroundStyle(Palette.terracotta) }
        } footer: { Text("Черновик сохраняется на этом iPhone. Можно продолжить позже.") }
    }

    private var canSave: Bool {
        !store.protectedStateReadFailed && (setup == nil || !setupSession.cannotRead)
            && measurementIssue == nil && FamilyMember.validProfileName(member.name) != nil
    }

    private func save() {
        guard canSave, let name = FamilyMember.validProfileName(member.name) else { return }
        var profile = previewMember.normalizedProfile
        profile.name = name
        if let setup {
            let values = Dictionary(uniqueKeysWithValues: initialMeasurements.compactMap { metric, value in
                metric.parse(value).map { (metric, $0) }
            })
            persistDraft()
            guard store.completeProfileSetup(profile, circumferences: values, invitation: setup.draft.invitation) else {
                setupFailed = true
                return
            }
            setupSession.clear()
        } else {
            store.updateMember(profile)
            dismiss()
        }
    }

    private var profileHeader: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 13) {
                Text(member.initials).font(.system(.title2, design: .serif, weight: .semibold))
                    .frame(width: 50, height: 50).background(isOwner ? Palette.paleSage : Palette.peach, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(member.name).font(.system(.title, design: .serif, weight: .semibold))
                    Text(L10n.text(isOwner ? "Владелец телефона" : "Семейный профиль"))
                        .font(.subheadline).foregroundStyle(Palette.muted)
                }
            }
            if isOwner {
                NavigationLink { BodyMeasurementsView() } label: {
                    HStack {
                        Label("Мои замеры", systemImage: "ruler")
                        Spacer(minLength: 6)
                        if let liveWeight { Text(BodyMetric.weight.text(liveWeight)).monospacedDigit() }
                    }.font(.subheadline.weight(.semibold))
                }
            } else if store.state.phoneOwner != nil {
                Button {
                    do {
                        guard let invite = store.phoneInvitation(for: member.id) else { invitationFailed = true; return }
                        invitation = try invite.makeExport()
                    } catch { invitationFailed = true }
                } label: {
                    HStack(spacing: 9) {
                        Label("Подключить свой телефон", systemImage: "iphone.gen3")
                        Spacer(minLength: 0)
                        Image(systemName: "square.and.arrow.up").accessibilityHidden(true)
                    }.font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(11)
                        .background(Palette.sage, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
                Text("Приглашение откроет личный журнал замеров на другом iPhone.")
                    .font(.caption).foregroundStyle(Palette.muted)
            } else {
                NavigationLink { BodyMeasurementsView() } label: {
                    Label("Указать владельца телефона", systemImage: "iphone.gen3").font(.subheadline.weight(.semibold))
                }
            }
        }.foregroundStyle(Palette.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background((isOwner ? Palette.paleSage.opacity(0.65) : Palette.peach.opacity(0.55)), in: RoundedRectangle(cornerRadius: 20))
    }
    /// Conditions that change the diet for a long time. Each one only adds
    /// warnings to the menu; celiac disease and lactose go to the allergens.
    private var healthSettings: some View {
        let age = self.age
        let marked = DietCondition.allCases.filter { member.conditions.contains($0) }
        return Section {
            DisclosureGroup(isExpanded: $showHealth) {
                ForEach(DietCondition.allCases) { condition in
                    if condition != .pregnancy || (age ?? 18) >= 12 {
                        VStack(alignment: .leading, spacing: 3) {
                            Toggle(L10n.text(condition.label), isOn: Binding(
                                get: { member.conditions.contains(condition) },
                                set: { enabled in
                                    var selected = member.dietConditions ?? []
                                    if enabled { selected.insert(condition) } else { selected.remove(condition) }
                                    member.dietConditions = selected
                                    if condition == .pregnancy, !enabled, member.energyContext == .pregnancyOrLactation {
                                        member.energyContext = nil
                                    }
                                }
                            )).tint(Palette.sage)
                            Text(L10n.text(condition.hint)).font(.system(size: 12)).foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Text("Отметки добавляют предупреждения к блюдам и ничего не запрещают. Целиакию и непереносимость лактозы отметьте в аллергенах. Питание при болезни согласуйте с врачом.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } label: { Label("Здоровье и особенности питания", systemImage: "heart.text.square") }
                .id(ProfileSetupDraft.Section.health)
            Text(marked.isEmpty ? L10n.text("Не отмечено") : marked.map { L10n.text($0.label) }.joined(separator: ", "))
                .font(.system(size: 12)).foregroundStyle(marked.isEmpty ? Palette.muted : Palette.terracotta)
        }
    }
    private var portionSettings: some View {
        let preview = previewMember
        let manual = PersonalPortions.isExplicitManual(preview)
        let age = self.age ?? 0
        return Section {
            Toggle("Задать вручную", isOn: Binding(
                get: { member.automaticPortions == false },
                set: { member.automaticPortions = $0 ? false : nil }
            )).tint(Palette.sage).id(ProfileSetupDraft.Section.portions)
            if manual {
                HStack {
                    Text("Размер порции")
                    Spacer()
                    Text(L10n.format("%d%% базовой", PersonalPortions.percent(member.portion))).foregroundStyle(Palette.sage)
                }
                Slider(value: $member.portion, in: 0.5...1.6, step: 0.05)
            } else {
                if preview.hidesEnergyNumbers {
                    Text("Порция по возрасту. Калории для этого человека не показываются.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                } else if NutrientNorms.energy(for: preview) == nil && PersonalPortions.usesCalculatedShare(preview) {
                    Text(L10n.format("Порция по профилю: %d%% базовой", PersonalPortions.percent(PersonalPortions.profileShare(preview))))
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
                } else if age == 0 && preview.ageYears == nil {
                    Text("Укажите возраст — порция посчитается по нему.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Text("Порция по возрасту и цели. Рост, вес, пол и активность уточняют её, когда заполнены.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                if age > 0 && age < 2 {
                    Text("До 2 лет размер остаётся заданным.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                if age >= 3 {
                    Picker("Активность", selection: $member.energyActivity) {
                        Text("Не указано").tag(nil as EnergyActivity?)
                        ForEach(EnergyActivity.allCases, id: \.self) { Text(L10n.text($0.label)).tag(Optional($0)) }
                    }
                }
                if age >= 19 && !preview.hidesEnergyNumbers {
                    Picker("Тип расчёта", selection: $member.energyContext) {
                        Text("Не указано").tag(nil as EnergyContext?)
                        ForEach(EnergyContext.allCases, id: \.self) { Text(L10n.text($0.label)).tag(Optional($0)) }
                    }
                    Text("Для взрослых 19+. При беременности, кормлении и особом рационе расчёт недоступен.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    Toggle("Подогнать день под расчёт", isOn: Binding(
                        get: { member.automaticPortions == true },
                        set: { member.automaticPortions = $0 ? true : nil; if $0 { showCalculation = true } }
                    )).tint(Palette.sage)
                    if member.automaticPortions == true {
                        DisclosureGroup("Данные для расчёта", isExpanded: $showCalculation) {
                            Link(L10n.text("Источник расчёта энергии"), destination: PersonalPortions.sourceURL)
                                .font(.system(size: 12)).foregroundStyle(Palette.sage)
                        }
                        if NutrientNorms.energy(for: preview) != nil && !PersonalPortions.isSpecialContext(preview) {
                            Text("Порции учитывают перекус. Размер перекуса и напитков остаётся заданным.")
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
            if !preview.hidesEnergyNumbers {
                if let target = NutrientNorms.energy(for: preview) {
                    Text(L10n.format("Ориентир · ~%d ккал/день", Int(target.rounded())))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
                } else if !manual && age >= 19 && !PersonalPortions.isSpecialContext(preview) {
                    Text("Для расчёта калорий укажите рост, вес, пол и активность.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                if setup == nil, let planned = store.plannedDayEnergy(for: preview, day: store.currentDay) {
                    Text(L10n.format("В меню сегодня · ~%d ккал", Int(planned.rounded())))
                        .font(.subheadline).foregroundStyle(Palette.muted)
                }
            }
        } header: { Text("Порции") }
    }
}
