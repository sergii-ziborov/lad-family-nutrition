import SwiftUI
import UniformTypeIdentifiers

struct SupplementLogSheet: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let memberID: String
    @State private var showAdd = false
    @State private var name = ""

    var body: some View {
        NavigationStack {
            List {
                if let member = store.state.members.first(where: { $0.id == memberID }) {
                    Section {
                        ForEach(store.state.supplementsByMember[memberID] ?? [], id: \.self) { item in
                            supplementRow(item)
                        }
                        Button { showAdd = true } label: {
                            Label("Записать добавку", systemImage: "plus.circle.fill")
                        }
                    } header: {
                        Text(member.name)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle("Мои добавки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .alert("Добавка", isPresented: $showAdd) {
                TextField("Название и дозировка", text: $name)
                Button("Записать") {
                    let item = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    name = ""
                    guard !item.isEmpty, store.state.members.contains(where: { $0.id == memberID }),
                          !(store.state.supplementsByMember[memberID] ?? []).contains(item) else { return }
                    store.state.supplementsByMember[memberID, default: []].append(item)
                }
                Button("Отмена", role: .cancel) { name = "" }
            }
        }
    }

    private func supplementRow(_ item: String) -> some View {
        let key = "\(memberID)-\(item)-\(store.supplementStamp)"
        let taken = store.state.takenSupplements.contains(key)
        return Button {
            if taken { store.state.takenSupplements.remove(key) }
            else { store.state.takenSupplements.insert(key) }
        } label: {
            Label(item, systemImage: taken ? "checkmark.circle.fill" : "circle")
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Palette.ink)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(taken ? .isSelected : [])
    }
}

struct TodayDiaryCard: View {
    @EnvironmentObject var store: LadStore
    @State private var draft: DiaryEntry?
    private var date: Date { Calendar.current.date(byAdding: .day, value: store.selectedDay, to: store.state.startDate) ?? store.now }
    private var entries: [DiaryEntry] { store.diary.filter { $0.memberID == store.currentMember.id && Calendar.current.isDate($0.eatenAt, inSameDayAs: date) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeading(title: "Дневник питания")
                NavigationLink { FoodDiaryReport(initialDate: date) } label: {
                    Image(systemName: "chart.bar.xaxis").font(.system(size: 21))
                }.accessibilityLabel(L10n.text("Дневник и отчёты"))
            }
            if entries.isEmpty {
                Text("Запишите фактически съеденное — даже если этого не было в меню.")
                    .font(.system(size: 13)).foregroundStyle(Palette.muted)
            } else {
                Text(store.currentMember.hidesEnergyNumbers ? L10n.format("Записей: %d", entries.count) :
                     L10n.format("Записей: %d · известно %.0f ккал", entries.count, entries.flatMap(\.foods).compactMap(\.kcal).reduce(0, +)))
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
                if entries.flatMap(\.foods).contains(where: { $0.kcal == nil }) {
                    Text("Неизвестные значения не включены в сумму.").font(.caption).foregroundStyle(Palette.muted)
                }
            }
            Button {
                draft = DiaryEntry(memberID: store.currentMember.id, memberName: store.currentMember.name,
                                   eatenAt: Calendar.current.isDate(date, inSameDayAs: store.now) ? store.now : min(date, store.now), mealKind: 3, foods: [])
            } label: {
                Label("Съел что-то другое", systemImage: "plus.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
            }.disabled(Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: store.now))
            NavigationLink { PreparedFoodView() } label: {
                Label(L10n.format("Готовая еда и остатки: %d", store.preparedDishes.count), systemImage: "takeoutbag.and.cup.and.straw")
                    .font(.system(size: 13))
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.paleSage.opacity(0.65), in: RoundedRectangle(cornerRadius: 20))
            .sheet(item: $draft) { DiaryEntryEditor(entry: $0) }
    }
}

struct DiaryEntryEditor: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .subheadline) private var eaterColumnWidth: CGFloat = 124
    @State var entry: DiaryEntry
    @State private var showFoods = false
    @State private var showManual = false
    @State private var warning = false
    @State private var searchQuery = ""
    @State private var plannedSlot: MealSlot?
    @State private var drafts: [String: DiaryEntry] = [:]
    @State private var eaters: Set<String> = []
    @State private var originalEaters: Set<String> = []
    @State private var initialized = false

    private var isFamilyMeal: Bool { plannedSlot != nil && store.state.members.count > 1 }

    var body: some View {
        NavigationStack {
            Form {
                if isFamilyMeal { peopleSection }
                if !isFamilyMeal || !eaters.isEmpty {
                    Section {
                        if !isFamilyMeal { Text(entry.memberName).font(.headline) }
                        DatePicker("Когда съел", selection: $entry.eatenAt, in: ...Date.now)
                        Picker("Приём пищи", selection: $entry.mealKind) {
                            ForEach(0..<4) { Text(DiaryCore.preparationLabel($0)).tag($0) }
                        }
                        if entry.timeEstimated { Text("Время перенесено из старой отметки; его можно уточнить.").font(.caption).foregroundStyle(Palette.muted) }
                    }
                    DiaryQuickSearch(query: $searchQuery, addRecipe: addRecipe, addFood: { entry.foods.append($0) },
                                     enrichFood: enrichFood)
                    ForEach($entry.foods) { $food in
                        Section {
                            HStack {
                                Text(food.displayTitle).font(.headline)
                                Spacer()
                                Button(role: .destructive) { entry.foods.removeAll { $0.id == food.id } } label: { Image(systemName: "minus.circle") }
                                    .accessibilityLabel(L10n.text("Убрать из записи"))
                            }
                            if food.referenceWeightGrams != nil {
                                let grams = Binding(get: { food.actualWeightGrams ?? 0 },
                                                    set: { food.setPackageWeight($0) })
                                foodQuantity("Вес съеденного, г", value: grams)
                            } else {
                                foodQuantity("Порций", value: $food.servings)
                                HStack {
                                    Text("Фактический вес, г")
                                    Spacer()
                                    TextField(L10n.text("Вес, г"), value: $food.actualWeightGrams, format: .number.precision(.fractionLength(0...1)))
                                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 95)
                                        .accessibilityLabel(L10n.text("Фактический вес, г"))
                                }
                            }
                            if !food.isBeverage && food.recipeID != nil {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Приготовление")
                                    Picker("Приготовление", selection: $food.preparation) {
                                        ForEach(FoodPreparation.allCases, id: \.self) { Text(L10n.text($0.label)).tag($0) }
                                    }.labelsHidden().pickerStyle(.menu)
                                }
                                let matching = store.preparedDishes.filter { $0.food.recipeID == food.recipeID && food.recipeID != nil }
                                if !matching.isEmpty {
                                    Menu {
                                        Button("Без привязки к остаткам") { food.preparedDishID = nil }
                                        ForEach(matching) { batch in
                                            Button(L10n.format("Готово %@ · осталось %.2f порции", batch.preparedAt.formatted(date: .abbreviated, time: .omitted), batch.remaining(in: store.diary))) {
                                                let amount = food.servings
                                                food = batch.food
                                                food.id = UUID().uuidString
                                                food.servings = amount
                                                food.preparedDishID = batch.id
                                                food.preparation = .readyCold
                                            }
                                        }
                                    } label: { Label("Взять из готовых остатков", systemImage: "takeoutbag.and.cup.and.straw") }
                                }
                                if food.preparedDishID != nil { Text("Порция будет списана из готовой еды.").font(.caption).foregroundStyle(Palette.sage) }
                            }
                            if store.state.members.first(where: { $0.id == entry.memberID })?.hidesEnergyNumbers != true {
                                Text(food.kcal.map { L10n.format("На эту порцию: %.0f ккал", $0) } ?? L10n.text("Калорийность не указана"))
                                    .font(.caption).foregroundStyle(Palette.sage)
                            }
                            if let ml = food.liquidMillilitresPerServing, ml > 0 {
                                Text(L10n.format("Учтено жидкости: %d мл", Int((ml * food.servings).rounded())))
                                    .font(.caption).foregroundStyle(Palette.muted)
                            }
                            if food.preparation.reheated {
                                Text("Потери витаминов при повторном разогреве учтены там, где есть коэффициенты USDA. Для разных приборов используется одна модель.")
                                    .font(.caption).foregroundStyle(Palette.muted)
                            }
                        } footer: {
                            Text("Нутриенты пересчитываются по доле базовой порции. Вес сохраняется как ваша отметка, без выдуманного веса готового блюда.")
                        }
                    }
                    Section {
                        Button { showFoods = true } label: { Label("Каталог блюд и продуктов", systemImage: "books.vertical") }
                        Button { showManual = true } label: { Label("Записать свою еду", systemImage: "square.and.pencil") }
                        TextField("Заметка", text: $entry.note, axis: .vertical).lineLimit(2...5)
                    }
                    if let kcal = entry.kcal, store.state.members.first(where: { $0.id == entry.memberID })?.hidesEnergyNumbers != true {
                        Section { Text(L10n.format("Всего: %.0f ккал", kcal)).font(.headline) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle("Что я съел").navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: prepareGroup)
            #if DEBUG
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if let index = args.firstIndex(of: "--diary-search"), args.indices.contains(index + 1) { searchQuery = args[index + 1] }
            }
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).disabled(!canSave)
                }
            }
            .sheet(isPresented: $showFoods) {
                DiaryFoodPicker(addRecipe: addRecipe, addFood: { entry.foods.append($0) }, enrichFood: enrichFood)
            }
            .sheet(isPresented: $showManual) { ManualDiaryFoodSheet { entry.foods.append($0) } }
            .alert("Проверьте запись", isPresented: $warning) { Button("Готово", role: .cancel) {} } message: {
                Text("Проверьте количество, дату и остаток готовой еды. Нельзя списать больше, чем осталось, или записать еду из будущего.")
            }
        }
    }
    private var peopleSection: some View {
        Section("Кто ел") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: eaterColumnWidth), spacing: 8)],
                      alignment: .leading, spacing: 8) {
                ForEach(store.state.members) { member in
                    let included = eaters.contains(member.id)
                    Button { toggleEater(member.id) } label: {
                        HStack(spacing: 6) {
                            Text(member.name)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .layoutPriority(1)
                            Spacer(minLength: 0)
                            Image(systemName: included ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(included ? Palette.sage : Palette.muted)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(included ? Palette.paleSage : Palette.canvas, in: RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(included ? Palette.sage.opacity(0.35) : Palette.line)
                                .allowsHitTesting(false)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(included ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
            if eaters.count > 1 {
                Picker("Чья порция", selection: Binding(get: { entry.memberID }, set: editPerson)) {
                    ForEach(store.state.members.filter { eaters.contains($0.id) }) { member in
                        Text(member.name).tag(member.id)
                    }
                }
            }
        }
    }

    private func toggleEater(_ id: String) {
        if eaters.remove(id) != nil {
            if entry.memberID == id, let next = store.state.members.first(where: { eaters.contains($0.id) }) {
                editPerson(next.id)
            }
        } else {
            eaters.insert(id)
            editPerson(id)
        }
    }

    private func prepareGroup() {
        guard !initialized else { return }
        initialized = true
        guard let slot = store.plannedSlot(for: entry) else { return }
        plannedSlot = slot
        for person in store.state.members {
            if let saved = store.diaryEntry(for: slot, memberID: person.id) {
                drafts[person.id] = saved
                originalEaters.insert(person.id)
            }
        }
        drafts[entry.memberID] = entry
        eaters = originalEaters.isEmpty ? [entry.memberID] : originalEaters
        if !eaters.contains(entry.memberID), let first = store.state.members.first(where: { eaters.contains($0.id) }) {
            editPerson(first.id)
        }
    }

    private func editPerson(_ id: String) {
        guard id != entry.memberID, let slot = plannedSlot,
              let person = store.state.members.first(where: { $0.id == id }) else { return }
        drafts[entry.memberID] = entry
        entry = drafts[id] ?? store.diaryDraft(for: slot, member: person)
        searchQuery = ""
    }

    private var selectedEntries: [DiaryEntry] {
        store.state.members.filter { eaters.contains($0.id) }.compactMap { member in
            member.id == entry.memberID ? entry : drafts[member.id]
        }
    }

    private var canSave: Bool {
        if plannedSlot != nil {
            return (!eaters.isEmpty || !originalEaters.isEmpty) && selectedEntries.count == eaters.count
                && selectedEntries.allSatisfy(\.isValid)
        }
        return entry.isValid
    }

    private func save() {
        if let slot = plannedSlot {
            let entries = selectedEntries.map { candidate in
                var updated = candidate
                if updated.memberID == entry.memberID { updated.timeEstimated = false }
                return updated
            }
            if store.saveMealDiary(entries, in: slot) { dismiss() } else { warning = true }
        } else {
            entry.timeEstimated = false
            if store.saveDiaryEntry(entry) { dismiss() } else { warning = true }
        }
    }

    private func foodQuantity(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(L10n.text(title))
            Spacer(minLength: 8)
            TextField(L10n.text(title), value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 96)
                .accessibilityLabel(L10n.text(title))
        }
    }

    private func addRecipe(_ recipe: Recipe) {
        let person = store.state.members.first { $0.id == entry.memberID }
        let portion: Double
        if recipe.isFixedPortion { portion = 1 }
        else if let person, let slot = plannedSlot { portion = store.portion(for: person, recipe: recipe, slot: slot) }
        else { portion = person?.portion ?? 1 }
        entry.foods.append(DiaryFood(recipe: recipe, servings: portion))
    }

    private func enrichFood(_ id: String, with product: StoreProduct) {
        func enrich(_ food: inout DiaryFood) {
            let details = product.diaryFood()
            let weight = food.actualWeightGrams
            food.kcalPerServing = details.kcalPerServing
            food.nutrientsPerServing = details.nutrientsPerServing
            food.referenceWeightGrams = details.referenceWeightGrams
            if let weight { food.setPackageWeight(weight) }
        }
        if let index = entry.foods.firstIndex(where: { $0.id == id }) {
            enrich(&entry.foods[index])
        } else {
            for personID in Array(drafts.keys) {
                guard var draft = drafts[personID], let index = draft.foods.firstIndex(where: { $0.id == id }) else { continue }
                enrich(&draft.foods[index])
                drafts[personID] = draft
            }
        }
    }
}

struct DiaryFoodPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    let addRecipe: (Recipe) -> Void
    let addFood: (DiaryFood) -> Void
    let enrichFood: (String, StoreProduct) -> Void

    var body: some View {
        NavigationStack {
            Form {
                DiaryQuickSearch(query: $query, addRecipe: { addRecipe($0); dismiss() },
                                 addFood: { addFood($0); dismiss() }, enrichFood: enrichFood, showCatalogue: true)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle("Каталог блюд и продуктов").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
    }
}

struct ManualDiaryFoodSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var fat: Double?
    @State private var carbs: Double?
    @State private var weight: Double?
    let save: (DiaryFood) -> Void
    private var food: DiaryFood {
        var nutrients: [String: NutrientValue] = [:]
        for (key, value) in [("protein", protein), ("fat", fat), ("carbohydrate", carbs)] {
            if let value { nutrients[key] = NutrientValue(amount: value, unit: "г", source: L10n.text("Введено пользователем"), coverage: 1) }
        }
        var result = DiaryFood(title: name.trimmingCharacters(in: .whitespacesAndNewlines), kcal: kcal, nutrients: nutrients)
        result.actualWeightGrams = weight
        return result
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название еды", text: $name)
                    numberRow("Вес съеденного, г", value: $weight)
                }
                Section {
                    numberRow("Калории, ккал", value: $kcal)
                    numberRow("Белки, г", value: $protein)
                    numberRow("Жиры, г", value: $fat)
                    numberRow("Углеводы, г", value: $carbs)
                } header: { Text("На всю съеденную порцию") } footer: {
                    Text("Можно оставить пустым. Введите данные с упаковки или свои значения; неизвестное не считается нулём.")
                }
            }.navigationTitle("Своя еда")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Добавить") { save(food); dismiss() }.disabled(!food.isValid) }
                }
        }
    }
    private func numberRow(_ label: String, value: Binding<Double?>) -> some View {
        HStack {
            Text(L10n.text(label))
            Spacer()
            TextField("Необязательно", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 120)
        }
    }
}

struct ReadyDishSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    var slot: MealSlot?
    var justCooked = false
    @State private var total: Double
    @State private var eaten: Double
    @State private var eatNow: Bool
    @State private var tomorrow = false
    @State private var preparation: FoodPreparation = .readyCold
    @State private var batchID = "new"
    @State private var useBy = Date.now
    @State private var warning = false
    @State private var consumePantry = false
    @State private var batchUUID = UUID().uuidString
    @State private var diaryUUID = UUID().uuidString
    init(recipe: Recipe, slot: MealSlot? = nil, justCooked: Bool = false, portions: Double = 1) {
        self.recipe = recipe; self.slot = slot; self.justCooked = justCooked
        _total = State(initialValue: max(0.25, portions)); _eaten = State(initialValue: min(1, max(0.25, portions)))
        _eatNow = State(initialValue: !justCooked)
        _preparation = State(initialValue: justCooked ? .fresh : .readyCold)
    }
    private var matches: [PreparedDish] { store.preparedDishes.filter { $0.food.recipeID == recipe.id } }
    private var existing: PreparedDish? { matches.first { $0.id == batchID } }
    private var available: Double { existing.map { $0.remaining(in: store.diary) } ?? total }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(recipe.displayTitle).font(.headline)
                    if !justCooked && !matches.isEmpty {
                        Picker("Готовая еда", selection: $batchID) {
                            Text("Новая готовая порция").tag("new")
                            ForEach(matches) { batch in Text(batch.preparedAt.formatted(date: .abbreviated, time: .shortened)).tag(batch.id) }
                        }
                    }
                    if existing == nil {
                        HStack { Text("Всего готово, базовых порций"); TextField("Количество", value: $total, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                        if justCooked { Toggle("Списать использованные продукты", isOn: $consumePantry) }
                    } else {
                        Text(L10n.format("Осталось: %.2f базовых порций", available))
                    }
                } footer: { if justCooked { Text("Списываются только известные количества продуктов. Неуказанный запас не обнуляется.") } }
                Section {
                    Toggle("Съел сейчас", isOn: $eatNow)
                    if eatNow {
                        HStack { Text("Съел, базовых порций"); TextField("Количество", value: $eaten, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Приготовление")
                            Picker("Приготовление", selection: $preparation) {
                                ForEach(FoodPreparation.allCases, id: \.self) { Text(L10n.text($0.label)).tag($0) }
                            }.labelsHidden().pickerStyle(.menu)
                        }
                    }
                    Toggle("Осталось на завтра", isOn: $tomorrow)
                    Text(L10n.format("После этой записи останется %.2f порции", max(0, available - (eatNow ? eaten : 0))))
                        .font(.caption).foregroundStyle(Palette.sage)
                    DatePicker("Использовать до", selection: $useBy, in: Date.now..., displayedComponents: .date)
                } footer: { Text("Дата — ваша отметка хранения, не гарантия безопасности. Разогрев не продлевает срок хранения автоматически.") }
            }.navigationTitle(L10n.text(justCooked ? "Блюдо готово" : "Готовая еда"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).disabled(!available.isFinite || available <= 0 || available > 100 || (eatNow && (!eaten.isFinite || eaten <= 0 || eaten > available || eaten > 20))) }
                }
                .onChange(of: tomorrow) { _, selected in
                    let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
                    if !selected { useBy = .now }
                    else if Calendar.current.startOfDay(for: useBy) < Calendar.current.startOfDay(for: nextDay) { useBy = nextDay }
                }
                .onChange(of: useBy) { _, date in tomorrow = Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now) }
                .onChange(of: batchID) { _, _ in if let existing { useBy = existing.useBy } }
                .onAppear {
                    guard !justCooked else { return }
                    if let id = slot?.preparedDishIDs?[recipe.id], let batch = matches.first(where: { $0.id == id }) {
                        batchID = id; useBy = batch.useBy
                        eaten = min(store.currentMember.portion, batch.remaining(in: store.diary))
                    }
                }
                .alert("Не удалось записать", isPresented: $warning) { Button("Готово", role: .cancel) {} } message: { Text("Проверьте количество готовой еды и порцию.") }
        }
    }
    private func save() {
        let previousState = store.state
        var batch = existing ?? PreparedDish(id: batchUUID, food: DiaryFood(recipe: recipe, servings: 1), totalServings: total, preparedAt: .now, useBy: useBy)
        batch.useBy = useBy; batch.updatedAt = .now
        store.savePreparedDish(batch, cookedRecipe: recipe, consumePantry: justCooked && consumePantry)
        if let slot { _ = store.attachPreparedDish(batch, to: slot) }
        if eatNow {
            var food = batch.food
            food.id = UUID().uuidString; food.servings = eaten; food.preparation = preparation; food.preparedDishID = batch.id
            var entry = slot.map { store.diaryDraft(for: $0) } ?? DiaryEntry(id: diaryUUID, memberID: store.currentMember.id, memberName: store.currentMember.name, eatenAt: .now, mealKind: 3, foods: [])
            if let slot, store.diaryEntry(for: slot) == nil { entry.foods = [] }
            entry.eatenAt = .now
            entry.foods.removeAll { $0.recipeID == recipe.id }
            entry.foods.append(food)
            if !store.saveDiaryEntry(entry) { store.state = previousState; warning = true; return }
        }
        dismiss()
    }
}

struct PreparedFoodView: View {
    @EnvironmentObject var store: LadStore
    @State private var draft: DiaryEntry?
    @State private var discard: PreparedDish?
    @State private var planning: PreparedDish?
    @State private var warning = false
    @State private var planningWarning = ""
    var body: some View {
        List {
            if store.preparedDishes.isEmpty { Text("Готовых остатков пока нет. Их можно записать в карточке блюда.").foregroundStyle(Palette.muted) }
            ForEach(store.preparedDishes) { batch in
                VStack(alignment: .leading, spacing: 9) {
                    Text(batch.food.displayTitle).font(.headline)
                    Text(L10n.format("Осталось %.2f порции · до %@", batch.remaining(in: store.diary), batch.useBy.formatted(date: .abbreviated, time: .omitted))).font(.caption).foregroundStyle(Palette.muted)
                    HStack {
                        Button("Съел / разогрел") {
                            var food = batch.food
                            food.id = UUID().uuidString; food.servings = min(1, batch.remaining(in: store.diary)); food.preparedDishID = batch.id; food.preparation = .readyCold
                            draft = DiaryEntry(memberID: store.currentMember.id, memberName: store.currentMember.name, eatenAt: .now, mealKind: 3, foods: [food])
                        }
                        Spacer()
                        Button("В меню") { planning = batch }
                    }.font(.system(size: 13, weight: .semibold)).buttonStyle(.borderless)
                    Button("Не осталось", role: .destructive) { discard = batch }
                        .font(.system(size: 12)).buttonStyle(.borderless)
                }.padding(.vertical, 5)
                    .swipeActions { Button("Не осталось", role: .destructive) { discard = batch } }
            }
        }.navigationTitle("Готовая еда и остатки").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $draft) { DiaryEntryEditor(entry: $0) }
            .sheet(item: $planning) { batch in
                NavigationStack {
                    List {
                        Text("Выберите запланированное блюдо, которое возьмёте из готовых остатков.").font(.caption)
                        ForEach(store.state.slots.filter { slot in
                            let date = Calendar.current.date(byAdding: .day, value: slot.day, to: store.state.startDate) ?? store.now
                            return slot.day >= store.currentDay && !store.isSkipped(slot) && !store.state.eatenIDs.contains(where: { $0.hasPrefix(slot.id + "-") }) &&
                                Calendar.current.startOfDay(for: date) <= Calendar.current.startOfDay(for: batch.useBy)
                        }) { slot in
                            Button(L10n.format("%@ · %@", store.dateLabel(slot.day), store.kinds[slot.kind])) {
                                if !slot.allRecipeIDs.contains(batch.food.recipeID ?? ""), let recipe = store.allRecipes.first(where: { $0.id == batch.food.recipeID }) {
                                    if let issue = store.assign(recipe, to: slot) { planningWarning = issue; warning = true; return }
                                }
                                let current = store.state.slots.first(where: { $0.id == slot.id }) ?? slot
                                if store.attachPreparedDish(batch, to: current) { planning = nil }
                                else { planningWarning = L10n.text("Проверьте дату хранения, остаток и отметки о съеденном."); warning = true }
                            }
                        }
                    }.navigationTitle("Использовать готовое")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { planning = nil } } }
                        .alert("Не удалось добавить", isPresented: $warning) { Button("Готово", role: .cancel) {} } message: { Text(planningWarning) }
                }
            }
            .confirmationDialog("Не осталось готовой еды?", isPresented: Binding(get: { discard != nil }, set: { if !$0 { discard = nil } }), titleVisibility: .visible) {
                Button("Не осталось", role: .destructive) { if let discard { store.discardPreparedDish(discard) }; discard = nil }
            } message: { Text("Записи о съеденном сохранятся. Остаток больше не будет предлагаться.") }
    }
}

struct DiaryExport: Identifiable {
    let id = UUID()
    let url: URL
}

struct FoodDiaryReport: View {
    @EnvironmentObject var store: LadStore
    @State private var date: Date
    @State private var endDate: Date
    @State private var period = 0
    @State private var allPeople = false
    @State private var showNutrients = false
    @State private var draft: DiaryEntry?
    @State private var deletion: DiaryEntry?
    @State private var export: DiaryExport?
    @State private var exportError = false
    init(initialDate: Date = .now) { _date = State(initialValue: initialDate); _endDate = State(initialValue: initialDate) }
    private var range: DateInterval {
        let calendar = Calendar.current
        let start = period == 1 ? (calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date) : calendar.startOfDay(for: date)
        let end = period == 1 ? (calendar.date(byAdding: .day, value: 7, to: start) ?? start) : calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: period == 2 ? max(date, endDate) : date)) ?? date
        return DateInterval(start: start, end: end)
    }
    private var entries: [DiaryEntry] {
        store.diary.filter { $0.eatenAt >= range.start && $0.eatenAt < range.end && (allPeople || $0.memberID == store.currentMember.id) }
    }
    private var foods: [DiaryFood] { entries.flatMap(\.foods) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Период отчёта", selection: $period) { Text("День").tag(0); Text("Неделя").tag(1); Text("Период").tag(2) }.pickerStyle(.segmented)
                DatePicker("Дата", selection: $date, displayedComponents: .date)
                if period == 2 { DatePicker("По дату", selection: $endDate, in: date..., displayedComponents: .date) }
                Toggle("Все профили", isOn: $allPeople)
                if !allPeople { Text(store.currentMember.name).font(.headline) }
                reportSummary
                Button { share() } label: { Label("CSV", systemImage: "square.and.arrow.up") }
                    .font(.system(size: 14, weight: .semibold)).disabled(entries.isEmpty)
                Text("Файл содержит личный дневник. Приложение не отправляет его автоматически; получателя выбираете вы.")
                    .font(.caption).foregroundStyle(Palette.muted)
                if entries.isEmpty { Text("За этот период записей нет.").foregroundStyle(Palette.muted) }
                ForEach(entries.reversed()) { entry in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(DiaryCore.preparationLabel(entry.mealKind)).font(.headline)
                            Spacer()
                            Text(entry.eatenAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Palette.muted)
                        }
                        if allPeople { Text(entry.memberName).font(.subheadline).foregroundStyle(Palette.sage) }
                        ForEach(entry.foods) { food in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(food.displayTitle).font(.system(size: 15, weight: .medium))
                                Text(L10n.format("%.2f базовой порции · %@", food.servings, L10n.text(food.preparation.label)))
                                    .font(.caption).foregroundStyle(Palette.muted)
                                if let ml = food.liquidMillilitresPerServing, ml > 0 {
                                    Text(L10n.format("Учтено жидкости: %d мл", Int((ml * food.servings).rounded())))
                                        .font(.caption).foregroundStyle(Palette.sage)
                                }
                                if let components = food.components, !components.isEmpty {
                                    Text(components.map { "\($0.name) \($0.amount.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text($0.unit))" }.joined(separator: " + "))
                                        .font(.caption2).foregroundStyle(Palette.muted)
                                }
                                if let weight = food.actualWeightGrams { Text(L10n.format("Фактический вес: %.0f г", weight)).font(.caption).foregroundStyle(Palette.muted) }
                            }
                        }
                        if !entry.note.isEmpty { Text(entry.note).font(.caption).foregroundStyle(Palette.muted) }
                        HStack {
                            Button("Изменить") { draft = entry }
                            Spacer()
                            Button("Удалить запись", role: .destructive) { deletion = entry }
                        }.font(.system(size: 13, weight: .semibold))
                    }.padding(17).background(.white, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding(21)
        }.background(Palette.canvas.ignoresSafeArea()).navigationTitle("Дневник и отчёты").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        draft = DiaryEntry(memberID: store.currentMember.id, memberName: store.currentMember.name,
                                           eatenAt: Calendar.current.isDate(date, inSameDayAs: store.now) ? store.now : min(date, store.now),
                                           mealKind: 3, foods: [])
                    } label: { Image(systemName: "plus") }
                        .accessibilityLabel(L10n.text("Записать свою еду"))
                        .disabled(Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: store.now))
                }
            }
            .sheet(item: $draft) { DiaryEntryEditor(entry: $0) }
            .sheet(item: $export) { DiaryShareSheet(export: $0) }
            .alert("Не удалось создать CSV", isPresented: $exportError) { Button("Готово", role: .cancel) {} }
            .confirmationDialog("Удалить запись?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible) {
                Button("Удалить запись", role: .destructive) { if let deletion { store.removeDiaryEntry(deletion) }; deletion = nil }
            }
    }
    private var reportSummary: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "Фактически съедено")
            Text(L10n.format("Известно %.0f ккал", foods.compactMap(\.kcal).reduce(0, +)))
                .font(.system(size: 25, weight: .semibold, design: .rounded)).foregroundStyle(Palette.sage)
            let unknown = foods.filter { $0.kcal == nil }.count
            if unknown > 0 { Text(L10n.format("Без калорийности: %d. Итог неполный.", unknown)).font(.caption).foregroundStyle(Palette.muted) }
            let available = Set(foods.flatMap { $0.nutrients.keys })
            ForEach(NutrientGuide.visibleKeys(available: available, expanded: showNutrients), id: \.self) { key in
                let total = DiaryCore.detailedTotal(entries, key: key)
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Text(NutrientGuide.name(key)); Spacer(); Text("\(total.amount.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(total.unit))").foregroundStyle(Palette.sage) }.font(.system(size: 14, weight: .medium))
                    NutrientRoleLine(key: key)
                    if total.partial > 0 { Text(L10n.format("Частичные данные у %d позиций", total.partial)).font(.caption2).foregroundStyle(Palette.terracotta) }
                    if total.missing > 0 { Text(L10n.format("Нет данных у %d позиций", total.missing)).font(.caption2).foregroundStyle(Palette.muted) }
                }
            }
            if !available.subtracting(NutrientGuide.primaryKeys).isEmpty {
                Button(L10n.text(showNutrients ? "Свернуть нутриенты" : "Все нутриенты")) { withAnimation { showNutrients.toggle() } }.font(.system(size: 13, weight: .semibold))
            }
        }.padding(18).background(Palette.paleSage.opacity(0.65), in: RoundedRectangle(cornerRadius: 20))
    }
    private func share() {
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lad-export-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            let url = folder.appendingPathComponent("Lad-food-diary.csv")
            try Data(DiaryCore.csv(entries).utf8).write(to: url, options: [.atomic, .completeFileProtection])
            export = DiaryExport(url: url)
        } catch { exportError = true }
    }
}

struct DiaryShareSheet: UIViewControllerRepresentable {
    let export: DiaryExport
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [export.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: export.url.deletingLastPathComponent()) }
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
