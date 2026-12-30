import SwiftUI

struct PersonalCookbookView: View {
    @EnvironmentObject private var store: LadStore
    @State private var editingDish: PersonalDish?
    @State private var editingKitchen: PersonalKitchen?
    @State private var planningDish: PersonalDish?
    @State private var repeatingRecipe: Recipe?
    @State private var loggingRecipe: Recipe?
    @State private var removingDish: PersonalDish?
    @State private var removingKitchen: PersonalKitchen?
    @State private var failed = false

    private var quickBreakfasts: [(dish: PersonalDish, recipe: Recipe)] {
        store.personalCookbook.visibleDishes
            .filter { $0.mealKinds.contains(0) && ($0.usesLabelProducts || $0.isFixedPortion) }
            .compactMap { dish in store.recipesByID[dish.id].map { (dish, $0) } }
    }

    var body: some View {
        List {
            Section {
                NavigationLink { ReadyMixesHubView() } label: {
                    Label("Коктейли Herbalife и другие смеси", systemImage: "cup.and.straw")
                }
                if let primary = quickBreakfasts.first {
                    Button { repeatingRecipe = primary.recipe } label: {
                        Label(L10n.format("Повторить завтрак: %@", primary.recipe.displayTitle), systemImage: "calendar.badge.plus")
                    }
                }
            } header: {
                Text("Мой привычный завтрак")
            }
            Section {
                Button { editingDish = PersonalDish() } label: { Label("Создать блюдо", systemImage: "fork.knife") }
                Button { editingKitchen = PersonalKitchen() } label: { Label("Создать кухню", systemImage: "plus.rectangle.on.folder") }
                NavigationLink { RecipeFeedsView() } label: { Label("Рецепты с других сайтов", systemImage: "dot.radiowaves.up.forward") }
            } footer: {
                Text("Свои блюда и кухни хранятся на этом iPhone.")
            }
            ForEach(store.personalCookbook.groups) { kitchen in
                let dishes = store.personalCookbook.visibleDishes.filter { $0.kitchenID == kitchen.id }
                if !dishes.isEmpty || kitchen.id != PersonalCookbook.ungroupedID {
                    kitchenSection(kitchen, dishes: dishes)
                }
            }
        }
        .navigationTitle("Мои блюда и кухни")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingDish) { PersonalDishEditor(dish: $0) }
        .sheet(item: $editingKitchen) { PersonalKitchenEditor(kitchen: $0) }
        .sheet(item: $planningDish) { PersonalDishPlanSheet(dish: $0) }
        .sheet(item: $repeatingRecipe) { RepeatBreakfastSheet(recipe: $0) }
        .sheet(item: $loggingRecipe) { QuickShakeLogSheet(recipe: $0) }
        .confirmationDialog("Убрать блюдо из каталога?", isPresented: isRemovingDish) {
            Button("Убрать блюдо", role: .destructive) {
                if let dish = removingDish { failed = !store.archivePersonalDish(dish.id) }
                removingDish = nil
            }
        } message: {
            Text("Блюдо уйдёт из незавершённого меню. Сделанные записи останутся в дневнике.")
        }
        .confirmationDialog("Удалить кухню?", isPresented: isRemovingKitchen) {
            Button("Удалить кухню", role: .destructive) {
                if let kitchen = removingKitchen { failed = !store.removePersonalKitchen(kitchen.id) }
                removingKitchen = nil
            }
        } message: {
            Text("Её рецепты переместятся в «Мои блюда». Проверьте меню после изменения.")
        }
        .alert("Не удалось сохранить изменения", isPresented: $failed) {
            Button("Готово", role: .cancel) {}
        }
    }

    private var isRemovingDish: Binding<Bool> {
        Binding(get: { removingDish != nil }, set: { if !$0 { removingDish = nil } })
    }

    private var isRemovingKitchen: Binding<Bool> {
        Binding(get: { removingKitchen != nil }, set: { if !$0 { removingKitchen = nil } })
    }

    private func kitchenSection(_ kitchen: PersonalKitchen, dishes: [PersonalDish]) -> some View {
        let autoPoolDishes = dishes.filter { !$0.isManualOnly }
        return Section {
            if !autoPoolDishes.isEmpty {
                Toggle("Подбирать блюда этой кухни", isOn: Binding(
                    get: { store.activeCourseIDs.contains(kitchen.id) },
                    set: { _ in store.toggleCourse(kitchen.id) }
                ))
            }
            ForEach(dishes) { dish in
                HStack {
                    NavigationLink {
                        if let recipe = store.recipesByID[dish.id] { RecipeDetailView(recipe: recipe) }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(dish.name)
                            Text(dish.isFixedPortion
                                 ? L10n.format("%d мин · фикс. порция", dish.minutes)
                                 : L10n.format("%d мин · %d порц.", dish.minutes, dish.servings))
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                    Menu {
                        if dish.mealKinds.contains(0), let recipe = store.recipesByID[dish.id] {
                            Button("Повторить на дни", systemImage: "calendar.badge.plus") { repeatingRecipe = recipe }
                        }
                        if (dish.usesLabelProducts || dish.isFixedPortion), let recipe = store.recipesByID[dish.id] {
                            Button("Приготовил / выпил", systemImage: "checkmark.circle") { loggingRecipe = recipe }
                        }
                        Button("Добавить в меню", systemImage: "calendar.badge.plus") { planningDish = dish }
                        Button("Редактировать блюдо", systemImage: "pencil") { editingDish = dish }
                        Button("Убрать блюдо", systemImage: "trash", role: .destructive) { removingDish = dish }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 34, height: 44)
                            .accessibilityLabel(L10n.text("Действия с блюдом"))
                    }
                    .buttonStyle(.borderless)
                }
            }
            Button {
                var dish = PersonalDish()
                dish.kitchenID = kitchen.id
                editingDish = dish
            } label: { Label("Добавить блюдо", systemImage: "plus") }
        } header: {
            HStack {
                Text(kitchen.name)
                Spacer()
                if kitchen.id != PersonalCookbook.ungroupedID {
                    Menu {
                        Button("Переименовать кухню", systemImage: "pencil") { editingKitchen = kitchen }
                        Button("Удалить кухню", systemImage: "trash", role: .destructive) { removingKitchen = kitchen }
                    } label: { Image(systemName: "ellipsis").accessibilityLabel(L10n.text("Действия с кухней")) }
                }
            }
        }
    }
}

private struct PersonalKitchenEditor: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @State var kitchen: PersonalKitchen
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Название кухни", text: $kitchen.name)
                if failed {
                    Text("Укажите уникальное название кухни и попробуйте снова.")
                        .font(.footnote).foregroundStyle(Palette.terracotta)
                }
            }
            .navigationTitle("Своя кухня")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        kitchen.name = kitchen.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if store.savePersonalKitchen(kitchen) { dismiss() }
                        else { failed = true }
                    }
                    .disabled(kitchen.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct PersonalDishEditor: View {
    private struct IngredientDraft: Identifiable {
        let id = UUID()
        var name = ""
        var quantity = ""
        var unit = "г"
        var category: String? = nil
        var productRef: String? = nil
        var productRevision: String? = nil
        /// The line as published, for a dish saved from a recipe feed.
        var original: String? = nil
    }

    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @State private var dish: PersonalDish
    @State private var ingredients: [IngredientDraft]
    @State private var steps: String
    @State private var error: String?
    @State private var showLabelPicker = false

    init(dish: PersonalDish, originalLines: [String] = []) {
        _dish = State(initialValue: dish)
        _steps = State(initialValue: dish.steps.joined(separator: "\n"))
        _ingredients = State(initialValue: dish.ingredients.isEmpty ? [IngredientDraft()] : dish.ingredients.enumerated().map { index, item in
            IngredientDraft(name: item.productRef != nil ? item.name : L10n.text(item.name),
                            quantity: item.amount.map { $0.formatted(.number.grouping(.never)) } ?? "",
                            unit: item.unit,
                            category: item.category,
                            productRef: item.productRef,
                            productRevision: item.productRevision,
                            original: originalLines.indices.contains(index) ? originalLines[index] : nil)
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название блюда", text: $dish.name)
                    Picker("Кухня", selection: $dish.kitchenID) {
                        ForEach(store.personalCookbook.groups) { Text($0.name).tag($0.id) }
                    }
                    Stepper(L10n.format("Порций · %d", dish.servings), value: $dish.servings, in: 1...100)
                    TextField("Время, мин", value: $dish.minutes, format: .number.grouping(.never))
                        .keyboardType(.numberPad)
                }
                Section("Приём пищи") {
                    ForEach(0..<3, id: \.self) { kind in
                        Toggle(store.kinds[kind], isOn: Binding(
                            get: { dish.mealKinds.contains(kind) },
                            set: { included in
                                if included { dish.mealKinds.append(kind) }
                                else { dish.mealKinds.removeAll { $0 == kind } }
                            }
                        ))
                    }
                }
                Section {
                    ForEach($ingredients) { $ingredient in
                        VStack(alignment: .leading, spacing: 8) {
                            if let original = ingredient.original {
                                Text(original).font(.caption).foregroundStyle(Palette.muted)
                            }
                            TextField("Название продукта", text: $ingredient.name)
                            HStack {
                                TextField("Количество", text: $ingredient.quantity)
                                    .keyboardType(.decimalPad)
                                Picker("Единица", selection: $ingredient.unit) {
                                    ForEach(["г", "кг", "мл", "л", "шт.", "ст. л.", "ч. л."], id: \.self) {
                                        Text(L10n.text($0)).tag($0)
                                    }
                                }.labelsHidden()
                            }
                        }
                    }
                    .onDelete { ingredients.remove(atOffsets: $0) }
                    Button("Добавить ингредиент", systemImage: "plus") { ingredients.append(IngredientDraft()) }
                    Button("Добавить продукт с этикетки", systemImage: "cup.and.straw") { showLabelPicker = true }
                } header: { Text("Ингредиенты") } footer: {
                    if ingredients.contains(where: { $0.original != nil }) {
                        Text(L10n.text("Чашки, ложки и унции переведены приблизительно. Впишите вес там, где он пустой: без него стоимость и покупки не посчитать."))
                    }
                }
                Section {
                    TextField("Способ приготовления", text: $steps, axis: .vertical).lineLimit(4...12)
                } header: { Text("Приготовление") }
                footer: { Text("Пишите каждый шаг с новой строки.") }
                if let error { Text(L10n.text(error)).foregroundStyle(Palette.terracotta).font(.footnote) }
            }
            .navigationTitle("Своё блюдо")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save) }
            }
            .sheet(isPresented: $showLabelPicker) {
                NavigationStack {
                    List(store.allLabelProducts.filter(\.isUsableAsEditableIngredient)) { product in
                        Button {
                            let qty = (product.servingQuantity ?? (product.role == "liquid" ? 250 : 26))
                                .formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
                            let unit = LabelProduct.canonicalUnit(product.servingUnit ?? product.basisUnit) == "мл" ? "мл" : "г"
                            ingredients.append(IngredientDraft(
                                name: product.displayTitle(includeMarket: !product.isReferenceLiquid),
                                quantity: qty,
                                unit: unit,
                                category: product.category,
                                productRef: product.id,
                                productRevision: product.labelRevision
                            ))
                            showLabelPicker = false
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(product.displayTitle(includeMarket: !product.isReferenceLiquid))
                                    .foregroundStyle(Palette.ink)
                                Text("\(product.brand) · \(product.labelRevision)")
                                    .font(.caption).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    .navigationTitle("Продукты по этикетке")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showLabelPicker = false } }
                    }
                }
            }
        }
    }

    private func save() {
        let clean: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        dish.name = clean(dish.name)
        dish.steps = steps.components(separatedBy: .newlines).map(clean).filter { !$0.isEmpty }
        var items: [Ingredient] = []
        for row in ingredients {
            let name = clean(row.name)
            let raw = clean(row.quantity)
            if name.isEmpty && raw.isEmpty { continue }
            guard !name.isEmpty, raw.isEmpty || QuantityInput.parse(raw).map({ $0 > 0 }) == true else {
                error = "Проверьте названия и количества ингредиентов."
                return
            }
            if let ref = row.productRef {
                items.append(Ingredient(name: name, amount: QuantityInput.parse(raw), unit: row.unit,
                                        category: row.category ?? "Коктейли и смеси",
                                        productRef: ref, productRevision: row.productRevision))
            } else {
                items.append(PersonalDish.ingredient(named: name, amount: QuantityInput.parse(raw), unit: row.unit))
            }
        }
        dish.ingredients = items
        guard dish.isValid else {
            error = "Проверьте название, время, приёмы, ингредиенты и шаги."
            return
        }
        if store.savePersonalDish(dish) { dismiss() }
        else { error = "Не удалось сохранить изменения" }
    }
}

struct PersonalDishPlanSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let dish: PersonalDish
    @State private var target: String?
    @State private var replaceMain = false
    @State private var issue: String?

    private var targets: [MealSlot] {
        store.state.slots.filter { slot in
            slot.day >= store.currentDay && dish.mealKinds.contains(slot.kind) && !store.isSkipped(slot)
                && !slot.memberIDs.isEmpty && !store.state.eatenIDs.contains(where: { $0.hasPrefix("\(slot.id)-") })
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(dish.name).font(.headline)
                if !dish.isManualOnly && !store.activeCourseIDs.contains(dish.kitchenID) {
                    Button("Включить кухню в подбор") { store.toggleCourse(dish.kitchenID) }
                }
                Picker("Приём пищи", selection: $target) {
                    Text("Выберите приём").tag(nil as String?)
                    ForEach(targets) { slot in
                        Text("\(store.dateLabel(slot.day)) · \(store.kinds[slot.kind])").tag(Optional(slot.id))
                    }
                }
                if let slot = targets.first(where: { $0.id == target }), !store.recipe(slot).isUnplanned {
                    Toggle("Заменить основное блюдо", isOn: $replaceMain)
                }
                if !dish.recipe.isPlanEligible {
                    Text("Для расчёта покупок укажите недостающие количества ингредиентов.")
                        .font(.caption).foregroundStyle(Palette.terracotta)
                }
                if let issue { Text(issue).font(.caption).foregroundStyle(Palette.terracotta) }
            }
            .navigationTitle("Добавить в меню")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить", action: add)
                        .disabled(target == nil || (!dish.isManualOnly && !store.activeCourseIDs.contains(dish.kitchenID)))
                }
            }
        }
    }

    private func add() {
        guard let slot = targets.first(where: { $0.id == target }), let recipe = store.recipesByID[dish.id] else { return }
        if replaceMain || store.recipe(slot).isUnplanned {
            issue = store.assign(recipe, to: slot, allowUnverifiedCourseDraft: true)
        } else {
            issue = store.addDish(recipe, to: slot, allowUnverifiedCourseDraft: true)
        }
        if issue == nil { dismiss() }
    }
}
