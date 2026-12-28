import SwiftUI

struct ShoppingView: View {
    private enum ShoppingPeriod { case today, week, month }

    @EnvironmentObject var store: LadStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var section = 0
    @State private var search = ""
    @State private var editorItem: PantryItem?
    @State private var purchaseNeed: ShoppingNeed?
    @State private var manualName = ""
    @State private var showManual = false
    @State private var visibleSuggestionCount = 24
    @State private var shoppingPeriod = ShoppingPeriod.today
    @State private var weekDay: Int?
    @State private var shoppingQuery = ""
    @State private var showPurchased = false
    @State private var showShoppingBudget = false
    @State private var recalculateBudgetOnDismiss = false

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--screenshot-shopping") || arguments.contains("--screenshot-shopping-day") {
            _section = State(initialValue: 1)
        }
        if arguments.contains("--screenshot-shopping-week") {
            _section = State(initialValue: 1)
            _shoppingPeriod = State(initialValue: .week)
        }
        if arguments.contains("--screenshot-shopping-month") {
            _section = State(initialValue: 1)
            _shoppingPeriod = State(initialValue: .month)
        }
        if arguments.contains("--screenshot-ingredients") {
            _section = State(initialValue: 2)
        }
        #endif
    }

    private var filteredPantry: [PantryItem] {
        store.pantry.filter { ProductNames.matches($0.name, query: search) || ProductNames.matches(L10n.text($0.name), query: search) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var suggestions: [Ingredient] {
        PlanningCore.ingredientSuggestions(recipes: store.allRecipes, pantry: store.pantry, query: search)
            .sorted {
                if $0.category != $1.category { return $0.category.localizedStandardCompare($1.category) == .orderedAscending }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }
    private var visibleSuggestions: [Ingredient] { Array(suggestions.prefix(visibleSuggestionCount)) }
    private var shoppingMonth: ShoppingMonth? {
        shoppingPeriod == .month ? ShoppingMonth(containing: store.now) : nil
    }
    private var monthlyPlan: MonthlyShoppingPlan? {
        shoppingMonth.map(store.monthlyShoppingPlan)
    }
    private var monthLabel: String {
        L10n.monthTitle(store.now)
    }
    private var selectedShoppingDay: Int? {
        switch shoppingPeriod {
        case .today: store.currentDay
        case .week: weekDay.flatMap { $0 >= store.currentDay ? $0 : nil }
        case .month: nil
        }
    }

    private var shoppingSlots: [MealSlot] {
        if let monthlyPlan { return monthlyPlan.slots }
        return store.state.slots.filter { slot in
            selectedShoppingDay.map { slot.day == $0 } ?? (slot.day >= store.currentDay)
        }.sorted { ($0.day, $0.chronologicalOrder) < ($1.day, $1.chronologicalOrder) }
    }

    private var manualItems: [String] {
        let selectedDate = selectedShoppingDay.map(store.date(ofDay:))
        return store.state.extraShopping.filter { name in
            if let shoppingMonth {
                let due = store.state.manualShoppingDays?[name]
                if store.state.boughtNames.contains(name) {
                    return store.state.manualShoppingCompletedAt?[name].map(shoppingMonth.contains) ?? false
                }
                return shoppingMonth.includesPendingItem(due: due)
            }
            guard let selectedDate else { return true }
            guard let due = store.state.manualShoppingDays?[name] else { return false }
            return Calendar.current.compare(due, to: selectedDate, toGranularity: .day) != .orderedDescending
        }
    }

    private var purchases: [PurchaseReceipt] {
        if let shoppingMonth {
            return (store.state.purchaseReceipts ?? []).filter { shoppingMonth.contains($0.purchasedAt) }
                .sorted { $0.purchasedAt > $1.purchasedAt }
        }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: selectedShoppingDay.map(store.date(ofDay:)) ?? store.state.startDate)
        let until = calendar.date(byAdding: .day, value: selectedShoppingDay == nil ? 7 : 1, to: from) ?? from
        return (store.state.purchaseReceipts ?? []).filter { $0.purchasedAt >= from && $0.purchasedAt < until }
            .sorted { $0.purchasedAt > $1.purchasedAt }
    }

    private func matchesShoppingQuery(_ name: String) -> Bool {
        ProductNames.matches(name, query: shoppingQuery) || ProductNames.matches(L10n.text(name), query: shoppingQuery)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 18) {
                PageTitle(eyebrow: "ПРОДУКТЫ ДОМА И ДЛЯ МЕНЮ", title: "Продукты")
                Picker("Раздел", selection: $section) {
                    Text("Холодильник").tag(0)
                    Text("Покупки").tag(1)
                    Text("Ингредиенты").tag(2)
                }.pickerStyle(.segmented)
                if section == 0 { pantryContent }
                else if section == 1 { shoppingContent }
                else { IngredientCatalogueView() }
            }.padding(.horizontal, 21).padding(.top, 20).padding(.bottom, 35)
        }.background(Palette.canvas.ignoresSafeArea())
            .onChange(of: search) { _, _ in visibleSuggestionCount = 24 }
            .onChange(of: shoppingPeriod) { _, _ in shoppingQuery = ""; showPurchased = false }
            .onChange(of: weekDay) { _, _ in shoppingQuery = ""; showPurchased = false }
            .onChange(of: store.state.startDate) { _, _ in weekDay = nil; showPurchased = false }
            .onChange(of: store.allRecipes.count) { _, _ in visibleSuggestionCount = 24 }
            .onAppear { store.maintainsDayMenu = true; store.scheduleDayMenuFill() }
            .sheet(item: $editorItem) { item in PantryEditor(item: item) }
            .sheet(item: $purchaseNeed) { need in
                PurchaseEntrySheet(need: need, sources: store.shoppingSources(need, slots: shoppingSlots))
            }
            .sheet(item: $store.replanPreview) { preview in ReplanPreviewSheet(preview: preview) }
            .sheet(isPresented: $showShoppingBudget, onDismiss: {
                guard recalculateBudgetOnDismiss else { return }
                recalculateBudgetOnDismiss = false
                Task { await store.proposeBudgetReplan() }
            }) {
                ShoppingBudgetSheet { recalculateBudgetOnDismiss = true }
            }
            .alert("Добавить вручную", isPresented: $showManual) {
                TextField("Например, яблоки", text: $manualName)
                Button("Добавить") {
                    addManualItem()
                }
                Button("Отмена", role: .cancel) { manualName = "" }
            }
    }

    private var pantryContent: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField(L10n.text("Поиск продукта"), text: $search)
                    .textInputAutocapitalization(.sentences)
                Button {
                    editorItem = PantryItem(name: search, quantity: nil, unit: "г", category: "Другое")
                } label: { Image(systemName: "plus.circle.fill").font(.system(size: 24)).foregroundStyle(Palette.sage) }
                    .accessibilityLabel(L10n.text("Добавить новый продукт"))
            }.padding(13).background(.white, in: RoundedRectangle(cornerRadius: 15))
            if !filteredPantry.isEmpty {
                SectionHeading(title: "В запасе", trailing: L10n.format("%d ПОЗ.", filteredPantry.count))
                ForEach(filteredPantry) { item in
                    HStack(spacing: 11) {
                        NavigationLink { IngredientDetailView(name: item.name) } label: {
                            HStack(spacing: 11) {
                                IngredientPhoto(name: item.name).frame(width: 46, height: 46)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L10n.text(item.name)).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                                    Text(stockLabel(item)).font(.system(size: 12)).foregroundStyle(Palette.muted)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Palette.sage)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if item.quantity != 0 {
                            Button("Закончилось") { store.markOut(item) }
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.terracotta)
                        }
                        Button { editorItem = item } label: {
                            Image(systemName: "pencil").foregroundStyle(Palette.sage).frame(width: 28, height: 40)
                        }.accessibilityLabel(L10n.format("Изменить %@", L10n.text(item.name)))
                    }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 17))
                }
            }
            if !suggestions.isEmpty {
                SectionHeading(title: "Добавить из рецептов", trailing: L10n.format("%d ПОЗ.", suggestions.count))
                ForEach(Array(Set(visibleSuggestions.map(\.category))).sorted(), id: \.self) { category in
                    Text(L10n.text(category).uppercased())
                        .font(.system(size: 11, weight: .bold)).tracking(1.2).foregroundStyle(Palette.muted)
                    ForEach(visibleSuggestions.filter { $0.category == category }) { ingredient in
                        HStack(spacing: 12) {
                            NavigationLink { IngredientDetailView(name: ingredient.name) } label: {
                                HStack(spacing: 11) {
                                    IngredientPhoto(name: ingredient.name).frame(width: 52, height: 52)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(L10n.text(ingredient.name)).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                                        if let product = IngredientCatalog.product(ingredient.name) {
                                            Text(product.description.localized).font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(2)
                                        }
                                    }
                                    Spacer(minLength: 2)
                                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Palette.sage)
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button {
                                editorItem = PantryItem(name: ingredient.name, quantity: nil, unit: ingredient.unit, category: ingredient.category)
                            } label: {
                                Image(systemName: "plus.circle").font(.system(size: 23)).foregroundStyle(Palette.sage)
                                    .frame(width: 36, height: 44)
                            }.buttonStyle(.plain).accessibilityLabel(L10n.format("Добавить %@", L10n.text(ingredient.name)))
                        }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                if visibleSuggestionCount < suggestions.count {
                    HStack { Spacer(); ProgressView(); Text("Загружаем ещё продукты…"); Spacer() }
                        .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(12)
                        .onAppear {
                            visibleSuggestionCount = CatalogPaging.nextLimit(current: visibleSuggestionCount,
                                                                            total: suggestions.count, step: 24)
                        }
                }
            }
            if store.pantry.isEmpty { Text("Добавьте продукты — подбор блюд покажет, что уже можно приготовить и чего не хватает.")
                    .font(.system(size: 13)).foregroundStyle(Palette.muted) }
        }
    }

    private var shoppingContent: some View {
        let pendingManual = manualItems.filter { !store.state.boughtNames.contains($0) }
        let completedManual = manualItems.filter { store.state.boughtNames.contains($0) }
        let visibleManual = pendingManual.filter(matchesShoppingQuery)
        let receipts = purchases
        let completed = completedManual.count + receipts.count
        let plan = monthlyPlan
        let requirements = plan?.requirements ?? store.shoppingPlanRequirements
        let slots = plan?.slots ?? shoppingSlots
        let needs = requirements.shoppingNeeds(for: slots.map(\.id)).sorted {
            L10n.text($0.name).localizedStandardCompare(L10n.text($1.name)) == .orderedAscending
        }
        let count = needs.count + pendingManual.count
        let estimate = ShoppingEstimate(needs: needs, prices: store.ingredientPrices, manualCount: pendingManual.count)
        let groups = shoppingGroups(needs.filter { matchesShoppingQuery($0.name) })
        let heading = L10n.format(plan?.forecastStart == nil ? "Покупки — %@" : "Покупки — %@ (с прогнозом)",
                                  selectedShoppingDay.map(store.dateLabel)
                                  ?? (shoppingPeriod == .month ? monthLabel : L10n.text("Неделя")))
        let share = shoppingShareText(title: heading, needs: needs, estimate: estimate, manual: pendingManual)
        let incomplete = slots.contains {
            requirements.slots[$0.id]?.availability == .unavailable && !store.recipe($0).isUnplanned
        }
        return LazyVStack(alignment: .leading, spacing: 13) {
            Picker("Список покупок", selection: $shoppingPeriod) {
                Text("Сегодня").tag(ShoppingPeriod.today)
                Text("Неделя").tag(ShoppingPeriod.week)
                Text("Месяц").tag(ShoppingPeriod.month)
            }.pickerStyle(.segmented)
            shoppingHeader(count: count, share: share)
            if let shoppingMonth, let plan {
                monthBudget(shoppingMonth, plan: plan, needs: needs, receipts: receipts, manualCount: pendingManual.count)
            }
            if shoppingPeriod == .week && selectedShoppingDay == nil {
                ShoppingBudgetCard(projection: store.shoppingBudgetProjection) { showShoppingBudget = true }
                    .disabled(store.isReplanningBudget)
            } else {
                Button { showShoppingBudget = true } label: {
                    HStack {
                        Label("Бюджет недели", systemImage: "wallet.bifold")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }.font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
                        .frame(minHeight: 44).padding(.horizontal, 11).contentShape(Rectangle())
                }.buttonStyle(.plain).background(.white, in: RoundedRectangle(cornerRadius: 13))
                    .disabled(store.isReplanningBudget)
            }
            if store.isReplanningBudget { ProgressView("Пересчитываем меню…").font(.caption).tint(Palette.sage) }
            if count > 0 && (shoppingPeriod == .today || selectedShoppingDay != nil ||
                             estimate.totals.keys.contains(where: { $0 != store.shoppingBudget.currency })) {
                ShoppingPriceSummary(estimate: estimate)
            }
            if count > 10 || !shoppingQuery.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                    TextField("Найти в списке", text: $shoppingQuery).autocorrectionDisabled()
                    if !shoppingQuery.isEmpty {
                        Button { shoppingQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                        }.buttonStyle(.plain).accessibilityLabel(L10n.text("Очистить"))
                    }
                }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 13))
            }
            if incomplete {
                Label("Часть закрытых блюд не загружена. Расчёт покупок неполный.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Palette.terracotta)
            }
            if completed > 0 {
                DisclosureGroup(isExpanded: $showPurchased) {
                    ForEach(completedManual.filter(matchesShoppingQuery), id: \.self) { name in
                        manualRow(name)
                    }
                    ForEach(receipts.filter { matchesShoppingQuery($0.productName) }) { receipt in
                        receiptRow(receipt)
                    }
                } label: {
                    Label(L10n.format("Куплено · %d", completed), systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 15))
                    .tint(Palette.sage)
            }
            if !visibleManual.isEmpty {
                shoppingGroup("Добавлено вручную") {
                    ForEach(visibleManual, id: \.self) { name in
                        manualRow(name)
                        if name != visibleManual.last { Divider().padding(.leading, 16) }
                    }
                }
            }
            ForEach(groups, id: \.name) { group in
                shoppingGroup(L10n.text(group.name)) {
                    ForEach(group.items) { need in
                        ShoppingProductRow(need: need, cost: estimate.itemCosts[need.id]) { purchaseNeed = need }
                        if need.id != group.items.last?.id { Divider().padding(.leading, 16) }
                    }
                }
            }
            if groups.isEmpty && visibleManual.isEmpty {
                if !shoppingQuery.isEmpty {
                    emptyList("В списке ничего не найдено", icon: "magnifyingglass")
                } else if !store.hasVisibleMenu {
                    emptyList("Выберите курс, чтобы составить список по меню.", icon: "calendar")
                } else if !incomplete && (plan?.unplannedMealCount ?? 0) == 0 {
                    emptyList("Покупок по меню нет", icon: "checkmark.circle")
                }
            }
            if store.canUndoReplan {
                Button("Отменить последнее изменение меню") { store.undoReplan() }
                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
            }
        }
    }

    private func monthBudget(_ month: ShoppingMonth, plan: MonthlyShoppingPlan, needs: [ShoppingNeed], receipts: [PurchaseReceipt],
                             manualCount: Int) -> some View {
        let expenses = store.groceryExpenses
        let recorded = Set(expenses.flatMap(\.recordedReceiptIDs))
        let projection = ShoppingBudgetProjection(budget: ShoppingBudget(currency: store.shoppingBudget.currency),
                                                  expenses: expenses.filter { month.contains($0.date) },
                                                  unpaidReceipts: receipts.filter { !recorded.contains($0.id) }.count,
                                                  needs: needs, prices: store.ingredientPrices, manualCount: manualCount)
        return VStack(alignment: .leading, spacing: 9) {
            Label("Расходы за месяц", systemImage: "wallet.bifold").font(.subheadline.weight(.semibold))
            ShoppingBudgetBreakdown(projection: projection)
            if let start = plan.forecastStart {
                Label(L10n.format("С %@ — прогноз до конца месяца", start.formatted(.dateTime.day().month()
                    .locale(Locale(identifier: L10n.languageCode)))), systemImage: "calendar")
                    .font(.caption).foregroundStyle(Palette.sage)
            }
            if store.hasSelectedCourses && plan.unplannedMealCount > 0 {
                Label(L10n.format("Приёмов без блюда: %d", plan.unplannedMealCount), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Palette.terracotta)
            }
        }.foregroundStyle(Palette.ink)
            .padding(13).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.paleSage.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
    }

    private func shoppingHeader(count: Int, share: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.format("Докупить · %d", count))
                    .font(.system(.title3, design: .serif, weight: .semibold)).foregroundStyle(Palette.ink)
                if shoppingPeriod == .week {
                    Menu {
                        Button { weekDay = nil } label: {
                            if selectedShoppingDay == nil { Label("Вся неделя", systemImage: "checkmark") }
                            else { Text("Вся неделя") }
                        }
                        ForEach(store.currentDay..<7, id: \.self) { day in
                            Button { weekDay = day } label: {
                                if selectedShoppingDay == day { Label(store.dateLabel(day), systemImage: "checkmark") }
                                else { Text(store.dateLabel(day)) }
                            }
                        }
                    } label: {
                        Label(selectedShoppingDay.map(store.dateLabel) ?? L10n.text("Вся неделя"), systemImage: "calendar")
                            .font(.caption.weight(.medium)).foregroundStyle(Palette.sage)
                    }.accessibilityLabel(L10n.text("День покупок"))
                } else if shoppingPeriod == .month {
                    Label(monthLabel, systemImage: "calendar").font(.caption.weight(.medium)).foregroundStyle(Palette.sage)
                } else {
                    Text(store.dateLabel(store.currentDay)).font(.caption).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if count > 0 {
                    ShareLink(item: share) {
                        Image(systemName: "square.and.arrow.up").frame(width: 42, height: 44)
                    }.accessibilityLabel(L10n.text("Поделиться списком покупок"))
                }
                Button { showManual = true } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                        .foregroundStyle(.white).background(Palette.sage, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(L10n.text("Добавить покупку вручную"))
            }.foregroundStyle(Palette.sage)
        }.padding(12).background(Palette.paleSage.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
    }

    private func shoppingGroup<Content: View>(_ title: String, @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.text(title)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 0, content: rows)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func manualRow(_ name: String) -> some View {
        let purchased = store.state.boughtNames.contains(name)
        return Button {
            var next = store.state
            if purchased {
                next.boughtNames.remove(name)
                next.manualShoppingCompletedAt?.removeValue(forKey: name)
            } else {
                next.boughtNames.insert(name)
                var dates = next.manualShoppingCompletedAt ?? [:]
                dates[name] = store.now
                next.manualShoppingCompletedAt = dates
            }
            store.state = next
        } label: {
            HStack(spacing: 8) {
                Text(L10n.text(name)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(purchased ? Palette.muted : Palette.ink)
                    .strikethrough(purchased)
                Spacer()
                Image(systemName: purchased ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.medium)).foregroundStyle(Palette.sage)
                    .frame(width: 44, height: 44).accessibilityHidden(true)
            }.padding(.leading, 10).padding(.trailing, 4).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityAddTraits(purchased ? .isSelected : [])
            .contextMenu {
                Button("Удалить", systemImage: "trash", role: .destructive) {
                    var next = store.state
                    next.extraShopping.removeAll { $0 == name }
                    next.boughtNames.remove(name)
                    next.manualShoppingDays?.removeValue(forKey: name)
                    next.manualShoppingCompletedAt?.removeValue(forKey: name)
                    store.state = next
                }
            }
    }

    private func receiptRow(_ receipt: PurchaseReceipt) -> some View {
        HStack {
            Label(L10n.text(receipt.productName), systemImage: "checkmark.circle")
            Spacer(minLength: 6)
            Text("\(format(receipt.quantity)) \(L10n.text(receipt.unit))").monospacedDigit()
        }.font(.caption).foregroundStyle(Palette.muted).padding(.vertical, 7)
    }

    private func emptyList(_ title: String, icon: String) -> some View {
        Label(L10n.text(title), systemImage: icon)
            .font(.subheadline).foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(13)
    }

    private func addManualItem() {
        let name = manualName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        manualName = ""
        var next = store.state
        let key = ProductNames.canonical(name)
        let existing = next.extraShopping.first { ProductNames.canonical($0) == key }
        let item = existing ?? name
        if existing == nil { next.extraShopping.append(item) }
        next.boughtNames.remove(item)
        next.manualShoppingCompletedAt?.removeValue(forKey: item)
        if let selectedShoppingDay {
            next.manualShoppingDays = (next.manualShoppingDays ?? [:]).merging(
                [item: store.date(ofDay: selectedShoppingDay)], uniquingKeysWith: { _, due in due }
            )
        } else if shoppingPeriod == .month {
            next.manualShoppingDays = (next.manualShoppingDays ?? [:]).merging(
                [item: Calendar.current.startOfDay(for: store.now)], uniquingKeysWith: { _, due in due }
            )
        }
        store.state = next
    }

    private func stockLabel(_ item: PantryItem) -> String {
        let quantity = item.quantity.map { "\(item.quantityEstimated == true ? "≈" : "")\(format($0)) \(L10n.text(item.unit))" } ?? L10n.text("количество неизвестно")
        if let date = item.expiresOn { return L10n.format("%@ · до %@", quantity, date.formatted(date: .abbreviated, time: .omitted)) }
        return quantity
    }
    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...(value < 1 ? 3 : 1)))
            .locale(Locale(identifier: L10n.languageCode)))
    }
}

private extension LadStore {
    func shoppingSources(_ need: ShoppingNeed, slots: [MealSlot]? = nil) -> String? {
        let sources = need.sourceSlots.prefix(2).compactMap { id -> String? in
            guard let slot = (slots ?? state.slots).first(where: { $0.id == id }) else { return nil }
            return "\(dateLabel(slot.day)), \(kinds[slot.kind].lowercased())"
        }
        guard !sources.isEmpty else { return nil }
        return L10n.format("Для: %@%@", sources.joined(separator: "; "),
                           need.sourceSlots.count > 2 ? L10n.format(" и ещё %d", need.sourceSlots.count - 2) : "")
    }
}

private extension ShoppingNeed {
    var listedAmount: String {
        guard missing > 0.001 else { return L10n.text("Уточнить") }
        let digits = missing < 1 ? 3 : 1
        let amount = missing.formatted(.number.precision(.fractionLength(0...digits))
            .locale(Locale(identifier: L10n.languageCode)))
        return "\(aiEstimated ? "≈" : "")\(amount) \(L10n.text(unit))"
    }
}

private func shoppingGroups(_ needs: [ShoppingNeed]) -> [(name: String, items: [ShoppingNeed])] {
    Dictionary(grouping: needs, by: \.category).map { (name: $0.key, items: $0.value) }.sorted {
        L10n.text($0.name).localizedStandardCompare(L10n.text($1.name)) == .orderedAscending
    }
}

private func shoppingShareText(title: String, needs: [ShoppingNeed], estimate: ShoppingEstimate, manual: [String] = []) -> String {
    var lines = [title]
    if !estimate.totals.isEmpty {
        lines.append(L10n.format("Оценка по количеству · %@", estimate.displayTotal))
        lines.append(L10n.text("Итог в магазине зависит от фасовки."))
    }
    if estimate.unpricedCount > 0 { lines.append(L10n.format("Без оценки · %d", estimate.unpricedCount)) }
    if !manual.isEmpty { lines += ["", L10n.text("Добавлено вручную")] + manual.map { "• " + L10n.text($0) } }
    for category in shoppingGroups(needs) {
        lines += ["", L10n.text(category.name)]
        lines += category.items.map { need in
            var detail = need.listedAmount
            if need.amountUnknown && need.missing > 0.001 { detail += " · " + L10n.text("Уточнить") }
            if let cost = estimate.itemCosts[need.id] { detail += " · ≈ " + FoodCost.money(cost.amount, currency: cost.currency) }
            return "• \(L10n.text(need.name)) — \(detail)"
        }
    }
    return lines.joined(separator: "\n")
}

private struct ShoppingPriceSummary: View {
    let estimate: ShoppingEstimate

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "tag").foregroundStyle(Palette.sage).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if estimate.totals.isEmpty {
                    Text("Нет цен для оценки").font(.subheadline.weight(.medium))
                } else {
                    Text(L10n.format("Оценка по количеству · %@", estimate.displayTotal))
                        .font(.subheadline.weight(.semibold))
                    if !estimate.wholePackTotals.isEmpty && estimate.displayWholePackTotal != estimate.displayTotal {
                        Text(L10n.format("Покупка упаковок · %@", estimate.displayWholePackTotal))
                            .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                    }
                    Text("Итог в магазине зависит от фасовки.").font(.caption).foregroundStyle(Palette.muted)
                }
                if estimate.unpricedCount > 0 && !estimate.totals.isEmpty {
                    Text(L10n.format("Без оценки · %d", estimate.unpricedCount))
                        .font(.caption).foregroundStyle(Palette.muted)
                }
            }
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.padding(10).background(.white, in: RoundedRectangle(cornerRadius: 13))
    }
}

private struct ShoppingProductRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let need: ShoppingNeed
    let cost: IngredientCost?
    let purchase: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            NavigationLink { IngredientDetailView(name: need.name) } label: {
                HStack(spacing: 9) {
                    IngredientPhoto(name: need.name).frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 7)).accessibilityHidden(true)
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
                    layout {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(need.productRef != nil ? need.name : L10n.text(need.name)).font(.subheadline.weight(.semibold))
                            if need.productRef != nil,
                               let cost,
                               let packs = cost.wholePacksNeeded,
                               let packQty = cost.packageQuantity,
                               let packUnit = cost.packageUnit,
                               let packCost = cost.wholePacksCost {
                                Text(L10n.format("Покупка: %d уп. (%@ %@) · %@",
                                                 packs,
                                                 packQty.formatted(.number.precision(.fractionLength(0...1))),
                                                 L10n.text(packUnit),
                                                 FoodCost.money(packCost, currency: cost.currency)))
                                    .font(.caption2).foregroundStyle(Palette.sage)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                            if need.amountUnknown {
                                Label(need.listedAmount, systemImage: "questionmark.circle")
                                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.terracotta)
                            } else {
                                Text(need.listedAmount).font(.subheadline.weight(.medium)).monospacedDigit()
                                    .foregroundStyle(Palette.sage)
                            }
                            Text(cost.map { "≈ " + FoodCost.money($0.amount, currency: $0.currency) } ?? L10n.text("нет цены"))
                                .font(.caption).foregroundStyle(Palette.muted)
                        }.fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
                    }.foregroundStyle(Palette.ink)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button(action: purchase) {
                Image(systemName: "circle").font(.title3.weight(.medium))
                    .foregroundStyle(Palette.sage).frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(L10n.format("Отметить покупку: %@", L10n.text(need.name)))
        }.padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 4)
    }
}

struct DishShoppingSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    let servings: Double
    let slot: MealSlot?
    @State private var purchaseNeed: ShoppingNeed?

    var body: some View {
        let needs = store.shoppingNeeds(for: recipe, servings: servings, slot: slot).sorted {
            L10n.text($0.name).localizedStandardCompare(L10n.text($1.name)) == .orderedAscending
        }
        let estimate = ShoppingEstimate(needs: needs, prices: store.ingredientPrices)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text(recipe.displayTitle)
                        .font(.system(.title2, design: .serif, weight: .semibold)).foregroundStyle(Palette.ink)
                    if needs.isEmpty {
                        Label("Докупить нечего", systemImage: "checkmark.circle")
                            .foregroundStyle(Palette.sage).padding(.vertical, 12)
                    } else {
                        ShoppingPriceSummary(estimate: estimate)
                        LazyVStack(spacing: 0) {
                            ForEach(needs) { need in
                                ShoppingProductRow(need: need, cost: estimate.itemCosts[need.id]) { purchaseNeed = need }
                                if need.id != needs.last?.id { Divider().padding(.leading, 16) }
                            }
                        }.background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                }.padding(18)
            }.background(Palette.canvas.ignoresSafeArea())
                .navigationTitle("Покупки для блюда").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
                    if !needs.isEmpty {
                        ToolbarItem(placement: .primaryAction) {
                            ShareLink(item: shoppingShareText(title: L10n.format("Покупки — %@", recipe.displayTitle),
                                                            needs: needs, estimate: estimate))
                                .accessibilityLabel(L10n.text("Поделиться списком покупок"))
                        }
                    }
                }
                .sheet(item: $purchaseNeed) { need in
                    PurchaseEntrySheet(need: need, sources: store.shoppingSources(need))
                }
        }
    }
}

struct PantryEditor: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @State var item: PantryItem
    @State private var quantityText = ""
    @State private var hasExpiry = false
    @State private var expiryDate = Date()
    @State private var validation = ""
    @State private var initialQuantityText = ""
    @State private var initialUnit = ""
    private var units: [String] { Array(Set(["г", "кг", "мл", "л", item.unit])).sorted() }

    var body: some View {
        NavigationStack {
            Form {
                if let product = IngredientCatalog.product(item.name) {
                    Section {
                        NavigationLink { IngredientDetailView(name: item.name) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                IngredientPhoto(name: item.name).frame(height: 170).frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                Text(product.description.localized).font(.system(size: 13)).foregroundStyle(Palette.muted)
                                Text("Фото, хранение, состав и ваша цена упаковки")
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.sage)
                            }
                        }
                    }
                }
                Section {
                    TextField("Название", text: $item.name)
                    TextField("Количество", text: $quantityText).keyboardType(.decimalPad)
                    Picker("Единица", selection: $item.unit) {
                        ForEach(units, id: \.self) { Text(L10n.text($0)).tag($0) }
                    }
                    TextField("Категория", text: $item.category)
                } header: { Text("Продукт") } footer: { Text("Оставьте количество пустым, если знаете только, что продукт есть дома.") }
                Section("Срок годности") {
                    Toggle("Указать дату", isOn: $hasExpiry).tint(Palette.sage)
                    if hasExpiry { DatePicker("Годен до", selection: $expiryDate, displayedComponents: .date) }
                }
                if !validation.isEmpty { Text(validation).foregroundStyle(Palette.terracotta) }
                if store.pantry.contains(where: { $0.id == item.id }) {
                    Button("Удалить продукт", role: .destructive) { store.removePantryItem(item.id); dismiss() }
                }
            }.scrollContentBackground(.hidden).background(Palette.canvas)
                .navigationTitle("Продукт дома")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Сохранить") { save() }.bold() }
                }
        }.onAppear {
            item = IngredientMeasures.normalized(item)
            quantityText = item.quantity.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? ""
            initialQuantityText = quantityText
            initialUnit = item.unit
            hasExpiry = item.expiresOn != nil
            expiryDate = item.expiresOn ?? .now
        }
    }
    private func save() {
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.unit = item.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !item.name.isEmpty, !item.unit.isEmpty else { validation = "Укажите название и единицу."; return }
        let amount = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !amount.isEmpty {
            guard let value = QuantityInput.parse(amount) else { validation = "Введите неотрицательное количество."; return }
            item.quantity = value
        } else { item.quantity = nil }
        if amount != initialQuantityText || item.unit != initialUnit { item.quantityEstimated = nil }
        item.expiresOn = hasExpiry ? expiryDate : nil
        store.savePantryItem(item)
        dismiss()
    }
}

private struct PurchaseEntrySheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let need: ShoppingNeed
    let sources: String?
    @State private var quantityText = ""
    @State private var paidText = ""
    @State private var currency = "USD"
    @State private var validation = ""
    @State private var commandID = UUID().uuidString

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(L10n.text(need.name))
                    LabeledContent {
                        TextField(L10n.text("Количество"), text: $quantityText)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    } label: {
                        Text(L10n.format("Купили, %@", L10n.text(need.unit)))
                    }
                    if need.amountUnknown {
                        Label("Уточните количество перед покупкой", systemImage: "questionmark.circle")
                            .font(.caption).foregroundStyle(Palette.terracotta)
                    }
                } header: {
                    Text("Что купили")
                } footer: {
                    Text("Фактическое количество добавится в холодильник.")
                }
                Section {
                    LabeledContent("Сумма за продукт") {
                        TextField("Необязательно", text: $paidText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    if !paidText.isEmpty { ShoppingCurrencyPicker(currency: $currency) }
                } footer: {
                    Text("Указанная сумма попадёт в расходы на продукты.")
                }
                Section {
                    DisclosureGroup("Как посчитано") {
                        if need.required > 0 {
                            Text(L10n.format("Расчётная потребность %@ · выделено из запасов %@ %@",
                                             need.required.formatted(.number.precision(.fractionLength(0...1))),
                                             need.available.formatted(.number.precision(.fractionLength(0...1))),
                                             L10n.text(need.unit)))
                        }
                        if let sources { Text(sources) }
                    }.font(.subheadline)
                }
                if !validation.isEmpty { Text(validation).foregroundStyle(Palette.terracotta) }
            }
            .navigationTitle("Покупка")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("В холодильник") {
                        guard let amount = QuantityInput.parse(quantityText), amount > 0 else {
                            validation = L10n.text("Укажите положительное количество.")
                            return
                        }
                        let raw = paidText.trimmingCharacters(in: .whitespacesAndNewlines)
                        let paid = ShoppingBudget.amount(from: raw)
                        guard raw.isEmpty || paid != nil else {
                            validation = L10n.text("Проверьте сумму покупки.")
                            return
                        }
                        store.addPurchasedToPantry(need, quantity: amount, commandID: commandID, paid: paid, currency: currency)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            currency = store.shoppingBudget.currency
            if let ref = need.productRef,
               let product = store.labelProductsByID[ref],
               let packQty = product.packageQuantity, packQty > 0,
               let packUnit = product.packageUnit,
               LabelProduct.canonicalUnit(packUnit) == LabelProduct.canonicalUnit(need.unit),
               need.missing > 0.001 {
                let packs = max(1, Int(ceil(need.missing / packQty - 1e-9)))
                let totalPack = Double(packs) * packQty
                quantityText = totalPack.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
                if let price = FoodCost.price(forProductRef: ref, prices: store.ingredientPrices) {
                    currency = price.currency
                    paidText = (Double(packs) * price.packagePrice).formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
                }
            } else {
                quantityText = need.missing > 0.001
                    ? need.missing.formatted(.number.grouping(.never).precision(.fractionLength(0...3))) : ""
            }
        }
    }
}

struct ReplanPreviewSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let preview: ReplanPreview

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(preview.explanation).font(.system(size: 14)).foregroundStyle(Palette.muted)
                    if let impact = preview.budgetImpact { budgetComparison(impact) }
                    if !preview.reviewRecipeIDs.isEmpty {
                        Label("Для расчёта покупок укажите недостающие количества ингредиентов.",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.terracotta)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                            .background(Palette.peach.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                    }
                    if preview.changes.isEmpty {
                        Text(preview.emptyMessage)
                            .font(.system(size: 15)).foregroundStyle(Palette.ink)
                            .padding(17).background(.white, in: RoundedRectangle(cornerRadius: 17))
                        if let slotID = preview.outsideCourseSlotID,
                           let slot = store.state.slots.first(where: { $0.id == slotID }) {
                            Button(L10n.text("Показать блюда вне курса")) {
                                store.proposeNotToday(slot, includeOutsideCourses: true)
                            }
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(17)
                            .foregroundStyle(Palette.sage)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    ForEach(preview.changes) { change in
                        if let slot = store.state.slots.first(where: { $0.id == change.slotID }) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("\(store.dateLabel(slot.day)) · \(store.kinds[slot.kind])")
                                    .font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.terracotta)
                                if let detail = change.summaryDetail, !detail.isEmpty {
                                    Text(detail)
                                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                } else {
                                    Text(change.previousID == change.nextID
                                         ? L10n.format("Блюдо остаётся: %@", L10n.text(store.allRecipes.first { $0.id == change.nextID }?.title ?? Recipe.unplanned.title))
                                         : "\(L10n.text(store.allRecipes.first { $0.id == change.previousID }?.title ?? Recipe.unplanned.title)) → \(L10n.text(store.allRecipes.first { $0.id == change.nextID }?.title ?? Recipe.unplanned.title))")
                                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if change.extrasChanged {
                                    if let extras = change.nextExtraRecipeIDs, !extras.isEmpty {
                                        Text(L10n.format("Дополнение: %@", extras.compactMap { id in
                                            store.allRecipes.first(where: { $0.id == id }).map { L10n.text($0.title) }
                                        }.joined(separator: ", ")))
                                            .font(.system(size: 12)).foregroundStyle(Palette.sage)
                                    } else {
                                        Text(L10n.text("Дополнение убрано"))
                                            .font(.system(size: 12)).foregroundStyle(Palette.sage)
                                    }
                                }
                                if change.beverageChanged {
                                    let titles = (change.nextBeverageIDs ?? []).compactMap { id in
                                        CourseBeverages.all.first(where: { $0.id == id }).map { L10n.text($0.title) }
                                    }
                                    Text(L10n.format("Напитки: %@", titles.isEmpty ? L10n.text("не выбраны") : titles.joined(separator: ", ")))
                                        .font(.system(size: 12)).foregroundStyle(Palette.sage)
                                }
                                if preview.reviewRecipeIDs.contains(change.nextID) ||
                                   (change.nextExtraRecipeIDs ?? []).contains(where: { preview.reviewRecipeIDs.contains($0) }) {
                                    Text(L10n.text("Уточните количества ингредиентов"))
                                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.terracotta)
                                }
                            }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
                                .background(.white, in: RoundedRectangle(cornerRadius: 17))
                        }
                    }
                    if !preview.shoppingDelta.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.text("Как изменятся покупки")).font(.system(size: 19, weight: .semibold, design: .serif))
                            ForEach(Array(preview.shoppingDelta.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.system(size: 12)).foregroundStyle(Palette.ink)
                            }
                        }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Palette.paleSage.opacity(0.7), in: RoundedRectangle(cornerRadius: 17))
                    }
                    if preview.budgetImpact == nil && !preview.changes.isEmpty {
                        applyButton
                    }
                    Button("Оставить меню") { store.replanPreview = nil; dismiss() }
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.sage)
                }.padding(21)
            }.safeAreaInset(edge: .bottom, spacing: 0) {
                if preview.budgetImpact != nil && !preview.changes.isEmpty {
                    applyButton.padding(.horizontal, 21).padding(.vertical, 9)
                        .background(Palette.canvas).overlay(alignment: .top) { Divider() }
                }
            }.background(Palette.canvas.ignoresSafeArea())
                .navigationTitle(preview.title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if preview.budgetImpact != nil {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Оставить меню", systemImage: "xmark") { store.replanPreview = nil; dismiss() }
                                .labelStyle(.iconOnly).tint(Palette.sage)
                        }
                    }
                }
        }
    }

    private var applyButton: some View {
        let single = preview.changes.count == 1 && preview.changes[0].previousID != preview.changes[0].nextID &&
            !preview.changes[0].extrasChanged && !preview.changes[0].beverageChanged
        return Button {
            store.applyReplan(preview)
        } label: {
            Text(single ? L10n.text("Применить замену") : L10n.format("Применить изменения: %d", preview.changes.count))
                .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity)
                .padding(17).foregroundStyle(.white).background(Palette.sage, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }

    private func budgetComparison(_ impact: ShoppingBudgetImpact) -> some View {
        let currency = impact.after.budget.currency
        let old = FoodCost.money(impact.before.remainingEstimate, currency: currency)
        let new = FoodCost.money(impact.after.remainingEstimate, currency: currency)
        let saved = ((impact.before.remainingEstimate * 100).rounded() - (impact.after.remainingEstimate * 100).rounded()) / 100
        return VStack(alignment: .leading, spacing: 10) {
            Text(L10n.format("Смета покупок · %@ → %@", old, new)).font(.headline)
            if saved >= 0.01 {
                Text(L10n.format("Примерная экономия · %@", FoodCost.money(saved, currency: currency)))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sage)
            }
            ShoppingBudgetBreakdown(projection: impact.after)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Palette.ink).background(.white, in: RoundedRectangle(cornerRadius: 15))
    }
}
