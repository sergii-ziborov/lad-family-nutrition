import SwiftUI

struct ShoppingBudgetCard: View {
    let projection: ShoppingBudgetProjection
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Label("Бюджет недели", systemImage: "wallet.bifold")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
                }
                ShoppingBudgetBreakdown(projection: projection, compact: true)
                if projection.budget.weeklyLimit == nil {
                    Text("Задать лимит").font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(13)
            .background(Palette.paleSage.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
}

struct ShoppingBudgetBreakdown: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let projection: ShoppingBudgetProjection
    var compact = false

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        VStack(alignment: .leading, spacing: 9) {
            layout {
                amount("Потрачено", projection.spent)
                amount("Ещё докупить", projection.remainingEstimate, estimate: true)
                if let limit = projection.budget.weeklyLimit { amount("Лимит", limit) }
            }
            if let limit = projection.budget.weeklyLimit, limit > 0 {
                ProgressView(value: min(projection.projected / limit, 1))
                    .tint(projection.projected > limit ? Palette.terracotta : Palette.sage)
                    .accessibilityLabel(L10n.text("Прогноз расходов"))
                    .accessibilityValue(FoodCost.money(projection.projected, currency: projection.budget.currency))
                if let difference = projection.difference {
                    if difference < 0 {
                        Text(L10n.format("Прогноз выше лимита на %@", money(-difference)))
                            .font(.caption.weight(.semibold)).foregroundStyle(Palette.terracotta)
                    } else if !compact || !projection.isIncomplete {
                        Text(L10n.format("Запас по смете · %@", money(difference)))
                            .font(.caption).foregroundStyle(Palette.sage)
                    }
                }
            }
            if projection.isIncomplete {
                if compact {
                    Label("Смета неполная", systemImage: "info.circle").font(.caption).foregroundStyle(Palette.muted)
                } else {
                    if projection.missingPrices > 0 {
                        Text(L10n.format("Позиций без оценки в %@ · %d", projection.budget.currency, projection.missingPrices))
                    }
                    if projection.expensesToComplete > 0 {
                        Text(L10n.format("Покупок без суммы · %d", projection.expensesToComplete))
                    }
                    if !projection.otherSpending.isEmpty {
                        let totals = projection.otherSpending.sorted { $0.key < $1.key }
                            .map { FoodCost.money($0.value, currency: $0.key) }.joined(separator: " · ")
                        Text(L10n.format("Расходы в других валютах · %@", totals))
                    }
                }
            }
        }.font(.caption)
    }

    private func money(_ amount: Double) -> String {
        FoodCost.money(amount, currency: projection.budget.currency)
    }

    private func amount(_ title: String, _ value: Double, estimate: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text(title)).font(.caption).foregroundStyle(Palette.muted)
            Text(estimate ? "≈ " + money(value) : money(value))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ShoppingBudgetSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let replan: () -> Void
    @State private var limit = ""
    @State private var currency = "USD"
    @State private var level = ShoppingSavingsLevel.balanced
    @State private var initialized = false
    @State private var showAllExpenses = false
    @State private var expenseEditor: ExpenseDraft?
    @State private var error = false

    private var expenses: [GroceryExpense] { showAllExpenses ? store.groceryExpenses : store.weeklyGroceryExpenses }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ShoppingBudgetBreakdown(projection: store.shoppingBudgetProjection)
                        .padding(.vertical, 6)
                } header: {
                    Text(L10n.format("%@ — %@", store.dateLabel(0), store.dateLabel(6)))
                } footer: {
                    Text("Смета учитывает известные цены и нужное количество. Сумма на кассе зависит от фасовки.")
                }

                Section {
                    LabeledContent("Лимит на неделю") {
                        TextField("Без лимита", text: $limit).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    ShoppingCurrencyPicker(currency: $currency)
                    Picker("Уровень экономии", selection: $level) {
                        ForEach(ShoppingSavingsLevel.allCases) { level in Text(level.title).tag(level) }
                    }
                    Button("Сохранить и пересчитать меню", systemImage: "arrow.clockwise") {
                        save(thenReplan: true)
                    }.fontWeight(.semibold)
                } footer: {
                    switch level {
                    case .balanced: Text("Подбирает замены, если смета выше лимита.")
                    case .economy: Text("Ищет более дешёвые блюда, даже когда смета укладывается в лимит.")
                    case .maximum: Text("Ищет экономию во всех оставшихся приёмах, где есть подходящая замена.")
                    }
                }

                Section {
                    Button("Записать расход", systemImage: "plus.circle") {
                        expenseEditor = ExpenseDraft(expense: GroceryExpense(title: "", amount: 0, currency: store.shoppingBudget.currency,
                                                                             date: store.now))
                    }
                    if !store.weeklyUnpricedReceipts.isEmpty {
                        DisclosureGroup("Покупки без суммы") {
                            ForEach(store.weeklyUnpricedReceipts) { receipt in
                                Button {
                                    expenseEditor = ExpenseDraft(expense: GroceryExpense(id: receipt.id, title: receipt.productName,
                                                                                         amount: 0, currency: store.shoppingBudget.currency,
                                                                                         date: receipt.purchasedAt), linked: true)
                                } label: {
                                    expenseRow(receipt.productName, date: receipt.purchasedAt, amount: L10n.text("Указать сумму"))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    ForEach(expenses) { expense in
                        Button {
                            let linked = (store.state.purchaseReceipts ?? []).contains { $0.id == expense.id }
                            expenseEditor = ExpenseDraft(expense: expense, linked: linked, existing: true)
                        } label: {
                            expenseRow(expense.title, date: expense.date, amount: FoodCost.money(expense.amount, currency: expense.currency))
                        }.buttonStyle(.plain)
                    }
                    if store.groceryExpenses.count > store.weeklyGroceryExpenses.count {
                        Button(showAllExpenses ? "Расходы за эту неделю" : "Все расходы") { showAllExpenses.toggle() }
                    }
                } header: {
                    Text("Расходы на продукты")
                } footer: {
                    Text("Лимит и суммы расходов хранятся на этом iPhone.")
                }
            }
            .scrollContentBackground(.hidden).background(Palette.canvas)
            .navigationTitle("Бюджет").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить") { save(thenReplan: false) } }
            }
            .tint(Palette.sage)
            .alert("Укажите положительный лимит или оставьте поле пустым.", isPresented: $error) {
                Button("ОК", role: .cancel) {}
            }
            .sheet(item: $expenseEditor) { draft in GroceryExpenseEditor(draft: draft) }
        }
        .onAppear {
            guard !initialized else { return }
            initialized = true
            let budget = store.shoppingBudget
            currency = budget.currency
            level = budget.level
            limit = budget.weeklyLimit.map(ShoppingBudget.input) ?? ""
        }
    }

    private func expenseRow(_ title: String, date: Date, amount: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text(title)).foregroundStyle(Palette.ink)
                Text(date.formatted(.dateTime.day().month().year().locale(Locale(identifier: L10n.languageCode))))
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            Text(amount).font(.subheadline.weight(.medium)).foregroundStyle(Palette.sage)
        }.padding(.vertical, 3).contentShape(Rectangle())
    }

    private func save(thenReplan: Bool) {
        let raw = limit.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = ShoppingBudget.amount(from: raw)
        guard raw.isEmpty || (amount ?? 0) > 0 else { error = true; return }
        let budget = ShoppingBudget(currency: currency, weeklyLimit: amount, level: level)
        let changed = budget != store.shoppingBudget
        store.saveShoppingBudget(budget)
        if thenReplan || changed { replan() }
        dismiss()
    }
}

struct ShoppingCurrencyPicker: View {
    @Binding var currency: String

    var body: some View {
        Picker("Валюта", selection: $currency) {
            ForEach(Set(["ILS", "UAH", "USD", "EUR", "GBP", "PLN", "CAD", "AUD", currency]).sorted(), id: \.self) { code in
                Text(code).tag(code)
            }
        }
    }
}

private struct ExpenseDraft: Identifiable {
    var expense: GroceryExpense
    var linked = false
    var existing = false
    var id: String { expense.id }
}

private struct GroceryExpenseEditor: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let draft: ExpenseDraft
    @State private var expense: GroceryExpense
    @State private var amount: String
    @State private var error = false
    @State private var confirmDelete = false

    init(draft: ExpenseDraft) {
        self.draft = draft
        _expense = State(initialValue: draft.expense)
        _amount = State(initialValue: draft.existing ? ShoppingBudget.input(draft.expense.amount) : "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.linked { Text(L10n.text(expense.title)) }
                else { TextField("Магазин или покупка", text: $expense.title) }
                LabeledContent("Сумма покупки") {
                    TextField("0", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                ShoppingCurrencyPicker(currency: $expense.currency)
                if !draft.linked {
                    DatePicker("Дата покупки", selection: $expense.date, in: ...store.now, displayedComponents: .date)
                    let receipts = store.receiptsForGroceryExpense(expense)
                    if !receipts.isEmpty {
                        Section("Покупки из этого чека") {
                            ForEach(receipts) { receipt in
                                Toggle(L10n.text(receipt.productName), isOn: Binding(
                                    get: { expense.includedReceiptIDs?.contains(receipt.id) == true },
                                    set: { included in
                                        var ids = expense.includedReceiptIDs ?? []
                                        if included { ids.insert(receipt.id) }
                                        else { ids.remove(receipt.id) }
                                        expense.includedReceiptIDs = ids
                                    }))
                            }
                        }
                    }
                }
                if draft.existing { Button("Удалить расход", role: .destructive) { confirmDelete = true } }
            }
            .navigationTitle("Расход на продукты").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        expense.title = expense.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !expense.title.isEmpty, let total = ShoppingBudget.amount(from: amount) else { error = true; return }
                        expense.amount = total
                        store.saveGroceryExpense(expense)
                        dismiss()
                    }
                }
            }
            .alert("Укажите название покупки и сумму.", isPresented: $error) { Button("ОК", role: .cancel) {} }
            .confirmationDialog("Удалить расход", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) { store.removeGroceryExpense(expense.id); dismiss() }
            }
        }
    }
}
