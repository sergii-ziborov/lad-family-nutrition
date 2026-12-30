import SwiftUI

/// Entry point for ready-mixes, shakes, and packaged label products.
/// Lives inside the Catalogue tab without creating a 6th tab, separate diary,
/// or separate shopping list.
struct ReadyMixesHubView: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.festive) private var festive
    @State private var selectedTemplate: ShakeTemplate?
    @State private var selectedIdea: ShakeIdea?
    @State private var showBreakfastWeek = false
    @State private var selectedProduct: LabelProduct?
    @State private var showNewProduct = false
    @State private var repeatingRecipe: Recipe?
    @State private var loggingRecipe: Recipe?

    private var marketBinding: Binding<String> {
        Binding(
            get: { store.preferredMixMarket },
            set: { store.preferredMixMarket = $0 }
        )
    }

    private var marketProducts: [LabelProduct] {
        let market = store.preferredMixMarket
        return store.allLabelProducts.filter { !$0.isReferenceLiquid && ($0.marketCode == market || $0.isLocalOverride) }
    }

    private var pricedLiquids: [LabelProduct] {
        store.allLabelProducts.filter { $0.isReferenceLiquid && $0.packageQuantity != nil }
    }

    private var savedShakes: [(dish: PersonalDish, recipe: Recipe)] {
        store.personalCookbook.visibleDishes
            .filter { $0.usesLabelProducts || $0.isFixedPortion }
            .compactMap { dish in
                guard let recipe = store.recipesByID[dish.id] else { return nil }
                return (dish, recipe)
            }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text(L10n.text("Для тех, у кого уже есть банка Formula 1 или Protein Drink Mix: соберите коктейль по этикетке, посмотрите цену порции и добавьте его в меню на выбранные дни."))
                    .font(.system(size: 14)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)

                disclaimerCard

                marketPickerCard

                if !savedShakes.isEmpty {
                    SectionHeading(title: "Мои коктейли", trailing: L10n.format("%d ШТ.", savedShakes.count))
                    ForEach(savedShakes, id: \.dish.id) { item in
                        savedShakeCard(dish: item.dish, recipe: item.recipe)
                    }
                    Button { showBreakfastWeek = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "calendar")
                                .font(.system(size: 17, weight: .semibold))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L10n.text("Мои завтраки на неделю"))
                                    .font(.system(size: 15, weight: .semibold))
                                Text(L10n.text("Разные коктейли по дням или по очереди — только для одного человека."))
                                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(Palette.sage)
                        .padding(15)
                        .background(Palette.paleSage.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }

                SectionHeading(title: "Готовые сочетания", trailing: L10n.format("%d ШТ.", ShakeIdea.all.count))
                ForEach(ShakeIdea.ordered(newYearFirst: festive)) { idea in
                    Button { selectedIdea = idea } label: { ideaRow(idea) }
                        .buttonStyle(.plain)
                }

                SectionHeading(title: "Собрать коктейль", trailing: L10n.format("%d ФОРМЫ", ShakeTemplate.all.count))
                ForEach(ShakeTemplate.all) { template in
                    Button { selectedTemplate = template } label: {
                        HStack(spacing: 14) {
                            PackPhoto(name: template.imageName, maxPixels: 320) { _ in
                                Palette.paleSage
                            }
                            .frame(width: 78, height: 78)
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(template.title.localized)
                                    .font(.system(size: 16, weight: .semibold, design: .serif))
                                    .foregroundStyle(Palette.ink)
                                    .multilineTextAlignment(.leading)
                                Text(template.subtitle.localized)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Palette.muted)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.sage)
                        }
                        .padding(13)
                        .background(.white, in: RoundedRectangle(cornerRadius: 19))
                    }
                    .buttonStyle(.plain)
                }

                SectionHeading(title: "Продукты по этикетке", trailing: LabelProduct.marketBadge(store.preferredMixMarket))
                ForEach(marketProducts) { product in
                    Button { selectedProduct = product } label: {
                        productRow(product)
                    }
                    .buttonStyle(.plain)
                }

                SectionHeading(title: "Молоко и напитки")
                ForEach(pricedLiquids) { product in
                    Button { selectedProduct = product } label: {
                        productRow(product)
                    }
                    .buttonStyle(.plain)
                }

                Button { showNewProduct = true } label: {
                    HStack {
                        Label(L10n.text("Добавить свой продукт с этикетки"), systemImage: "plus.circle.fill")
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                    .padding(15)
                    .background(Palette.paleSage.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 21)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(L10n.text("Herbalife и другие смеси"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedTemplate) { template in
            ShakeRecipeBuilderSheet(template: template) { savedRecipe in
                repeatingRecipe = savedRecipe
            }
        }
        .sheet(item: $selectedIdea) { idea in
            ShakeRecipeBuilderSheet(template: idea.template, idea: idea) { savedRecipe in
                repeatingRecipe = savedRecipe
            }
        }
        .sheet(isPresented: $showBreakfastWeek) {
            BreakfastWeekSheet(shakes: savedShakes.map(\.recipe))
        }
        .sheet(item: $selectedProduct) { product in
            LabelProductDetailSheet(product: product)
        }
        .sheet(isPresented: $showNewProduct) {
            LabelProductEditorSheet(marketCode: store.preferredMixMarket)
        }
        .sheet(item: $repeatingRecipe) { recipe in
            RepeatBreakfastSheet(recipe: recipe)
        }
        .sheet(item: $loggingRecipe) { recipe in
            QuickShakeLogSheet(recipe: recipe)
        }
    }

    private var marketPickerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.text("Рынок упаковки"), systemImage: "globe")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                Spacer()
                Text(LabelProduct.marketBadge(store.preferredMixMarket))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.ink)
            }
            Picker(L10n.text("Рынок упаковки"), selection: marketBinding) {
                ForEach(LabelProduct.supportedMarkets, id: \.self) { code in
                    Text(LabelProduct.marketBadge(code)).tag(code)
                }
            }
            .pickerStyle(.segmented)
            Text(L10n.text("Рынок выбирается по вашей банке и не зависит от языка телефона: составы, вес порции и аллергены в разных странах отличаются."))
                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private var disclaimerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.text("Мы не связаны с Herbalife"), systemImage: "info.circle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Text(L10n.text("Ladlekin — независимое приложение. Мы не партнёры и не дистрибьюторы Herbalife, ничего не продаём и ничего не получаем за упоминание. Названия принадлежат их владельцам и стоят здесь, чтобы вы узнали свою банку."))
            Text(L10n.text("Цифры взяты с опубликованных этикеток и могут отличаться от вашей банки: сверяйте порцию, состав и аллергены. Это запись еды и расходов, а не программа похудения и не медицинский совет. При беременности, грудном вскармливании, приёме лекарств и для детей сначала спросите врача."))
        }
        .font(.system(size: 13))
        .foregroundStyle(Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.paleSage.opacity(0.55), in: RoundedRectangle(cornerRadius: 16))
    }

    private func ideaRow(_ idea: ShakeIdea) -> some View {
        HStack(spacing: 14) {
            PackPhoto(name: idea.imageName, maxPixels: 240) { _ in Palette.paleSage }
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(idea.title.localized)
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Palette.ink)
                Text(idea.addInsLine)
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: idea.isNewYear ? "snowflake" : "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(idea.isNewYear ? Palette.terracotta : Palette.sage)
        }
        .padding(13)
        .background(.white, in: RoundedRectangle(cornerRadius: 19))
    }

    private func savedShakeCard(dish: PersonalDish, recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            NavigationLink { RecipeDetailView(recipe: recipe) } label: {
                HStack(spacing: 12) {
                    RecipePicture(recipe: recipe, thumbnail: true)
                        .frame(width: 62, height: 62)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(recipe.displayTitle)
                            .font(.system(size: 17, weight: .semibold, design: .serif))
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                        Text(shakeMetricsLine(recipe))
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.leading)
                        Text(shakeCostLine(recipe))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.sage)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.sage)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                MenuActionButton(title: "Повторить на дни", icon: "calendar.badge.plus", prominence: .primary) {
                    repeatingRecipe = recipe
                }
                MenuActionButton(title: "Приготовил / выпил", icon: "checkmark.circle", prominence: .secondary) {
                    loggingRecipe = recipe
                }
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 19))
    }

    private func shakeMetricsLine(_ recipe: Recipe) -> String {
        var parts: [String] = []
        if !store.currentMember.hidesEnergyNumbers, let kcal = recipe.effectiveKcal {
            parts.append(L10n.format("~%d ккал", Int(kcal.rounded())))
        }
        if let protein = recipe.nutrients["protein"]?.amount {
            parts.append(L10n.format("белок %@ г", protein.formatted(.number.precision(.fractionLength(0...1)))))
        }
        if let ml = recipe.liquidMillilitresPerServing, ml > 0 {
            parts.append(L10n.format("жидкость %d мл", Int(ml.rounded())))
        }
        if recipe.isFixedPortion {
            parts.append(L10n.text("фикс. порция"))
        }
        return parts.joined(separator: " · ")
    }

    /// Cost is shown only when every ingredient has a price; a partial sum would look too cheap.
    private func shakeCostLine(_ recipe: Recipe) -> String {
        let cost = FoodCost.recipe(recipe, prices: store.ingredientPrices)
        guard cost.hasPrices, cost.missingNames.isEmpty else {
            return L10n.text("Укажите цену банки, чтобы видеть стоимость порции")
        }
        let total = cost.totals.sorted { $0.key < $1.key }.map { FoodCost.money($0.value, currency: $0.key) }.joined(separator: " + ")
        return L10n.format("≈ %@ за порцию", total)
    }

    private func productRow(_ product: LabelProduct) -> some View {
        let price = FoodCost.price(forProductRef: product.id, prices: store.ingredientPrices)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(product.displayTitle(includeMarket: true))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.leading)
                    Text(productSubtitle(product))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.sage)
                    .padding(.top, 3)
            }
            HStack(spacing: 10) {
                if !product.allergens.isEmpty {
                    Text(L10n.format("Аллергены: %@", product.allergens.map(L10n.text).joined(separator: ", ")))
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.terracotta)
                }
                Spacer(minLength: 4)
                if let price {
                    Text(packPriceLine(product, price: price))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.sage)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 17))
    }

    private func packPriceLine(_ product: LabelProduct, price: IngredientPrice) -> String {
        let pack = FoodCost.money(price.packagePrice, currency: price.currency)
        guard let serving = product.pricePerServing(price) else { return pack }
        return L10n.format("%@ · порция ≈ %@", pack, FoodCost.money(serving, currency: price.currency))
    }

    private func productSubtitle(_ product: LabelProduct) -> String {
        var parts: [String] = []
        if let sku = product.sku { parts.append("SKU \(sku)") }
        if let serving = product.servingQuantity, let unit = product.servingUnit {
            parts.append(L10n.format("порция %@ %@", serving.formatted(.number.precision(.fractionLength(0...1))), L10n.text(unit)))
        }
        if let pack = product.packageQuantity, let unit = product.packageUnit {
            parts.append(L10n.format("банка %@ %@", pack.formatted(.number.precision(.fractionLength(0...1))), L10n.text(unit)))
        }
        if let kcal = product.kcalPerBasis {
            parts.append("\(Int(kcal.rounded())) \(L10n.text("ккал")) / \(product.basisQuantity.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(product.basisUnit))")
        }
        return parts.joined(separator: " · ")
    }
}

/// Interactive shake builder: every starting value comes from a real `asSold` label
/// and stays editable. Live preview uses `LabelCompositionResolver` directly.
struct ShakeRecipeBuilderSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let template: ShakeTemplate
    var idea: ShakeIdea? = nil
    var onSavedAndRepeat: ((Recipe) -> Void)? = nil

    @State private var marketCode: String = "IL"
    @State private var title: String = ""
    @State private var selectedImage: String = "Shake-banana-milk"
    @State private var primaryPowderID: String = ""
    @State private var primaryPowderGramsText: String = "26"
    @State private var useSecondPowder: Bool = false
    @State private var secondPowderID: String = ""
    @State private var secondPowderGramsText: String = "28"
    @State private var liquidID: String = ""
    @State private var liquidMlText: String = "250"
    @State private var addIns: [AddInRow] = []
    @State private var outputVolumeText: String = ""
    @State private var outputWeightText: String = ""
    @State private var mealKinds: Set<Int> = [0]
    @State private var showMeasuredYield = false
    @State private var validationError: String?
    @State private var initialized = false

    private struct AddInRow: Identifiable {
        let id = UUID()
        var name: String
        var gramsText: String
    }

    private let imageChoices = [
        ("Shake-banana-milk", "Светлый коктейль"),
        ("Shake-chocolate-milk", "Шоколадный"),
        ("Shake-vanilla-protein", "Ванильный"),
        ("Shake-fruit-blend", "Фруктовый")
    ]

    private var availablePowders: [LabelProduct] {
        store.allLabelProducts.filter {
            $0.isUsableAsEditableIngredient && $0.role == "powder" &&
                ($0.marketCode == marketCode || $0.isLocalOverride)
        }
    }

    private var f1Candidates: [LabelProduct] {
        let f1 = availablePowders.filter { $0.line.localizedCaseInsensitiveContains("formula 1") || !$0.line.localizedCaseInsensitiveContains("protein drink") }
        return f1.isEmpty ? availablePowders : f1
    }

    private var pdmCandidates: [LabelProduct] {
        let pdm = availablePowders.filter { $0.line.localizedCaseInsensitiveContains("protein drink") || $0.id != primaryPowderID }
        return pdm.isEmpty ? availablePowders : pdm
    }

    private var availableLiquids: [LabelProduct] {
        store.allLabelProducts.filter { $0.isUsableAsEditableIngredient && $0.role == "liquid" }
    }

    private var draftIngredients: [Ingredient] {
        var result: [Ingredient] = []
        let byID = store.labelProductsByID
        if let powder = byID[primaryPowderID], let grams = QuantityInput.parse(primaryPowderGramsText), grams > 0 {
            result.append(Ingredient(name: powder.displayTitle(includeMarket: true), amount: grams, unit: "г",
                                     category: powder.category, productRef: powder.id, productRevision: powder.labelRevision))
        }
        if useSecondPowder, let second = byID[secondPowderID], let grams = QuantityInput.parse(secondPowderGramsText), grams > 0 {
            result.append(Ingredient(name: second.displayTitle(includeMarket: true), amount: grams, unit: "г",
                                     category: second.category, productRef: second.id, productRevision: second.labelRevision))
        }
        if let liquid = byID[liquidID], let ml = QuantityInput.parse(liquidMlText), ml > 0 {
            result.append(Ingredient(name: liquid.displayTitle(includeMarket: false), amount: ml, unit: "мл",
                                     category: liquid.category, productRef: liquid.id, productRevision: liquid.labelRevision))
        }
        for row in addIns {
            let cleanName = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanName.isEmpty, let grams = QuantityInput.parse(row.gramsText), grams > 0 {
                result.append(PersonalDish.ingredient(named: cleanName, amount: grams, unit: "г"))
            }
        }
        return result
    }

    private var liveComposition: LabelCompositionResult {
        LabelCompositionResolver.evaluate(ingredients: draftIngredients, baseServings: 1, products: store.labelProductsByID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L10n.text("Рынок банки"), selection: $marketCode) {
                        ForEach(LabelProduct.supportedMarkets, id: \.self) { code in
                            Text(LabelProduct.marketDisplayName(code)).tag(code)
                        }
                    }
                    TextField(L10n.text("Название рецепта"), text: $title)
                } header: {
                    Text(L10n.text("Основа и рынок"))
                } footer: {
                    Text(L10n.text("Все количества берутся с этикетки сухого продукта и свободно редактируются."))
                }

                Section(L10n.text("Сухая смесь")) {
                    Picker(L10n.text("Основная смесь"), selection: $primaryPowderID) {
                        ForEach(f1Candidates) { item in
                            Text(item.displayTitle(includeMarket: false)).tag(item.id)
                        }
                    }
                    HStack {
                        Text(L10n.text("Количество, г"))
                        Spacer()
                        TextField("26", text: $primaryPowderGramsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    Toggle(L10n.text("Добавить Protein Drink Mix / вторую смесь"), isOn: $useSecondPowder)
                        .tint(Palette.sage)
                    if useSecondPowder {
                        Picker(L10n.text("Вторая смесь"), selection: $secondPowderID) {
                            ForEach(pdmCandidates) { item in
                                Text(item.displayTitle(includeMarket: false)).tag(item.id)
                            }
                        }
                        HStack {
                            Text(L10n.text("Количество, г"))
                            Spacer()
                            TextField("28", text: $secondPowderGramsText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                        }
                    }
                }

                Section(L10n.text("Жидкость")) {
                    Picker(L10n.text("Выбранная жидкость"), selection: $liquidID) {
                        ForEach(availableLiquids) { item in
                            Text(item.displayTitle(includeMarket: false)).tag(item.id)
                        }
                    }
                    HStack {
                        Text(L10n.text("Объём, мл"))
                        Spacer()
                        TextField("250", text: $liquidMlText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                }

                Section {
                    ForEach($addIns) { $row in
                        HStack(spacing: 10) {
                            TextField(L10n.text("Например, Банан или Ягоды"), text: $row.name)
                            TextField("0", text: $row.gramsText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 56)
                                .accessibilityLabel(L10n.text("Вес, г"))
                            Text(L10n.text("г")).foregroundStyle(Palette.muted)
                        }
                    }
                    .onDelete { addIns.remove(atOffsets: $0) }
                    if addIns.count < 6 {
                        Button { addIns.append(AddInRow(name: "", gramsText: "")) } label: {
                            Label(L10n.text("Добавить продукт"), systemImage: "plus")
                        }
                        .tint(Palette.sage)
                    }
                } header: {
                    Text(L10n.text("Добавки (по желанию)"))
                } footer: {
                    if !addIns.isEmpty {
                        Text(L10n.text("Чтобы убрать добавку, смахните строку или поставьте 0 г."))
                    }
                }

                Section(L10n.text("Расчёт на 1 фиксированную порцию")) {
                    livePreviewContent
                }

                Section {
                    DisclosureGroup(L10n.text("Дополнительно: фото, приёмы и выход"), isExpanded: $showMeasuredYield) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(imageChoices, id: \.0) { item in
                                    Button { selectedImage = item.0 } label: {
                                        VStack(spacing: 4) {
                                            PackPhoto(name: item.0, maxPixels: 200) { _ in Palette.paleSage }
                                                .frame(width: 60, height: 60)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                                .overlay(RoundedRectangle(cornerRadius: 12)
                                                    .stroke(selectedImage == item.0 ? Palette.sage : .clear, lineWidth: 2.5))
                                            Text(L10n.text(item.1))
                                                .font(.system(size: 10))
                                                .foregroundStyle(Palette.muted)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        ForEach(0..<3, id: \.self) { kind in
                            Toggle(store.kinds[kind], isOn: Binding(
                                get: { mealKinds.contains(kind) },
                                set: { enabled in
                                    if enabled { mealKinds.insert(kind) }
                                    else if mealKinds.count > 1 { mealKinds.remove(kind) }
                                }
                            ))
                            .tint(Palette.sage)
                        }
                        HStack {
                            Text(L10n.text("Фактический объём готового, мл"))
                            Spacer()
                            TextField(L10n.text("Необязательно"), text: $outputVolumeText)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                        }
                        HStack {
                            Text(L10n.text("Фактический вес готового, г"))
                            Spacer()
                            TextField(L10n.text("Необязательно"), text: $outputWeightText)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                        }
                        Text(L10n.text("Итоговый объём не вычисляется как граммы порошка + мл жидкости. Укажите только если измеряли в шейкере."))
                            .font(.caption).foregroundStyle(Palette.muted)
                    }
                }

                if let validationError {
                    Section {
                        Text(validationError)
                            .font(.footnote).foregroundStyle(Palette.terracotta)
                    }
                }

                Section {
                    Button {
                        if let saved = saveShake() {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onSavedAndRepeat?(saved)
                            }
                        }
                    } label: {
                        Label(L10n.text("Сохранить и повторить на дни"), systemImage: "calendar.badge.plus")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(draftIngredients.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle(L10n.text("Новый коктейль"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("Сохранить")) {
                        if saveShake() != nil { dismiss() }
                    }
                    .disabled(draftIngredients.isEmpty)
                }
            }
            .onAppear(perform: configureInitialState)
            .onChange(of: marketCode) { _, newMarket in
                applyMarketDefaults(newMarket)
            }
            .onChange(of: primaryPowderID) { _, newID in
                if let product = store.labelProductsByID[newID], let serving = product.servingQuantity {
                    primaryPowderGramsText = serving.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
                }
            }
            .onChange(of: secondPowderID) { _, newID in
                if let product = store.labelProductsByID[newID], let serving = product.servingQuantity {
                    secondPowderGramsText = serving.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
                }
            }
        }
    }

    @ViewBuilder
    private var livePreviewContent: some View {
        let comp = liveComposition
        if !store.currentMember.hidesEnergyNumbers {
            HStack {
                Text(L10n.text("Энергия"))
                Spacer()
                if let kcal = comp.exactKcalPerServing {
                    Text(L10n.format("%d ккал", Int(kcal.rounded())))
                        .fontWeight(.semibold).foregroundStyle(Palette.sage)
                } else {
                    Text(L10n.text("Неполные данные"))
                        .foregroundStyle(Palette.terracotta)
                }
            }
        }
        ForEach(["protein", "fat", "carbohydrate", "fiber"], id: \.self) { key in
            if let value = comp.nutrientsPerServing[key] {
                HStack {
                    Text(NutrientGuide.name(key))
                    Spacer()
                    Text("\(value.amount.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(value.unit))")
                        .foregroundStyle(Palette.sage)
                }
                .font(.subheadline)
            }
        }
        if let ml = comp.liquidMillilitresPerServing, ml > 0 {
            HStack {
                Text(L10n.text("Учтено жидкости"))
                Spacer()
                Text(L10n.format("%d мл", Int(ml.rounded())))
                    .foregroundStyle(Palette.sage)
            }
            .font(.subheadline)
        }
        if !comp.allergens.isEmpty {
            Text(L10n.format("Аллергены: %@", comp.allergens.map(L10n.text).joined(separator: ", ")))
                .font(.caption).foregroundStyle(Palette.terracotta)
        }
        if !comp.incompleteNutrientKeys.isEmpty {
            Text(L10n.text("Часть витаминов и минералов не указана на этикетке — неизвестное не считается нулём."))
                .font(.caption).foregroundStyle(Palette.muted)
        }
        Text(L10n.text("Фиксированная порция: вес, цель и автоподбор не меняют граммы коктейля."))
            .font(.caption).foregroundStyle(Palette.muted)
    }

    private func configureInitialState() {
        guard !initialized else { return }
        initialized = true
        marketCode = store.preferredMixMarket
        selectedImage = template.imageName
        useSecondPowder = template.usesSecondPowder
        if let idea {
            selectedImage = idea.imageName
            title = idea.title.localized
            addIns = idea.addIns.map {
                AddInRow(name: L10n.text($0.name), gramsText: $0.grams.formatted(.number.grouping(.never).precision(.fractionLength(0...1))))
            }
        } else if template.includesBanana {
            addIns = [AddInRow(name: L10n.text("Банан"), gramsText: "100")]
        }
        applyMarketDefaults(marketCode)
    }

    private func applyMarketDefaults(_ market: String) {
        let f1s = f1Candidates
        if let first = idea?.powder(from: f1s) ?? f1s.first {
            primaryPowderID = first.id
            if let serving = first.servingQuantity {
                primaryPowderGramsText = serving.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
            }
        }
        let pdms = pdmCandidates
        if let pdm = pdms.first {
            secondPowderID = pdm.id
            if let serving = pdm.servingQuantity {
                secondPowderGramsText = serving.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
            }
        }
        liquidID = idea?.liquidID ?? ShakeTemplate.defaultLiquidID(for: template, marketCode: market)
        let defaultMl = ShakeTemplate.defaultLiquidMl(for: template, marketCode: market)
        liquidMlText = defaultMl.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = suggestedTitle(market: market)
        }
    }

    private func suggestedTitle(market: String) -> String {
        if let powder = store.labelProductsByID[primaryPowderID] {
            let flavor = powder.flavorTitle.localized
            if useSecondPowder {
                return "\(flavor) + PDM"
            }
            if template.includesBanana, idea == nil, !addIns.isEmpty {
                return L10n.format("Коктейль %@ с бананом", flavor)
            }
            return L10n.format("Коктейль %@", flavor)
        }
        return template.title.localized
    }

    private func saveShake() -> Recipe? {
        let ingredients = draftIngredients
        guard !ingredients.isEmpty else {
            validationError = L10n.text("Укажите положительные количества смеси и жидкости.")
            return nil
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? suggestedTitle(market: marketCode) : cleanTitle
        var dish = PersonalDish()
        dish.name = finalTitle
        dish.minutes = 3
        dish.servings = 1
        dish.mealKinds = mealKinds.sorted()
        dish.ingredients = ingredients
        dish.steps = ShakeTemplate.defaultSteps(for: template, hasAddIns: ingredients.contains { $0.productRef == nil })
        dish.fixedPortion = true
        dish.manualOnly = true
        dish.imageName = selectedImage
        dish.templateID = template.id
        dish.packID = LabelProductCatalog.herbalifePackID
        dish.outputVolumeMl = QuantityInput.parse(outputVolumeText)
        dish.outputWeightGrams = QuantityInput.parse(outputWeightText)
        store.preferredMixMarket = marketCode
        guard store.savePersonalDish(dish) else {
            validationError = L10n.text("Не удалось сохранить рецепт. Проверьте название и количества.")
            return nil
        }
        return store.recipesByID[dish.id]
    }
}

/// Full product label sheet with dry basis, optional prepared reference,
/// exact canister price entry, pantry stock entry, and "my label differs" local override.
struct LabelProductDetailSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let product: LabelProduct
    @State private var showEditor = false
    @State private var priceText = ""
    @State private var currency = "ILS"
    @State private var stockText = ""
    @State private var statusMessage: String?

    private var currentProduct: LabelProduct {
        store.labelProductsByID[product.id] ?? product
    }

    private var existingPrice: IngredientPrice? {
        FoodCost.price(forProductRef: currentProduct.id, prices: store.ingredientPrices)
    }

    private var existingPantry: PantryItem? {
        store.pantry.first { $0.productRef == currentProduct.id }
    }

    private let previewNutrients = [
        "protein", "fat", "carbohydrate", "fiber",
        "vitamin_a", "vitamin_c", "vitamin_d", "vitamin_e", "vitamin_k",
        "vitamin_b1", "vitamin_b2", "vitamin_b3", "vitamin_b5", "vitamin_b6",
        "folate", "vitamin_b12", "calcium", "iron", "magnesium", "phosphorus",
        "potassium", "zinc", "selenium", "copper", "manganese", "sodium"
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(currentProduct.displayTitle(includeMarket: true))
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                        .foregroundStyle(Palette.ink)
                    detailRow("Бренд", currentProduct.brand)
                    detailRow("Рынок", LabelProduct.marketDisplayName(currentProduct.marketCode))
                    if let sku = currentProduct.sku { detailRow("SKU", sku) }
                    detailRow("Ревизия этикетки", currentProduct.labelRevision)
                    detailRow("База расчёта", currentProduct.nutritionBasis == .asSold
                              ? L10n.text("Сухой продукт / как продаётся")
                              : L10n.text("Готовый напиток (as prepared)"))
                    if let serving = currentProduct.servingQuantity, let unit = currentProduct.servingUnit {
                        let extra = currentProduct.servingMeasureLabel.map { " (\($0.localized))" } ?? ""
                        detailRow("Порция на этикетке", "\(serving.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(unit))\(extra)")
                    }
                    if let pack = currentProduct.packageQuantity, let unit = currentProduct.packageUnit {
                        detailRow("Упаковка", "\(pack.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(unit))")
                    }
                }

                Section {
                    if let kcal = currentProduct.kcalPerBasis {
                        detailRow("Калории", "\(kcal.formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text("ккал"))")
                    } else {
                        detailRow("Калории", L10n.text("Не указано"))
                    }
                    ForEach(previewNutrients, id: \.self) { key in
                        if let rec = currentProduct.nutrientsPerBasis[key] {
                            detailRow(NutrientGuide.name(key), "\(rec.amount.formatted(.number.precision(.fractionLength(0...2)))) \(L10n.text(rec.unit))")
                        }
                    }
                } header: {
                    Text(L10n.format("Состав на %@ %@", currentProduct.basisQuantity.formatted(.number.precision(.fractionLength(0...1))), L10n.text(currentProduct.basisUnit)))
                } footer: {
                    Text(L10n.text("Показаны только указанные на этикетке значения. Отсутствующие витамины и минералы считаются неизвестными, а не нулём."))
                }

                if let refs = currentProduct.preparedReferences, !refs.isEmpty {
                    Section {
                        ForEach(Array(refs.enumerated()), id: \.offset) { _, ref in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ref.description.localized).font(.subheadline.weight(.medium))
                                if let kcal = ref.kcal {
                                    Text(L10n.format("~%d ккал (справочно с этикетки)", Int(kcal.rounded())))
                                        .font(.caption).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                    } header: {
                        Text(L10n.text("Справочно с этикетки"))
                    } footer: {
                        Text(L10n.text("Справочный столбец «как готово» не используется при сложении порошка с молоком, чтобы молоко не считалось дважды."))
                    }
                }

                Section(L10n.text("Аллергены")) {
                    if currentProduct.allergens.isEmpty {
                        Text(currentProduct.allergenStatus == .declared
                             ? L10n.text("Основные аллергены не заявлены")
                             : L10n.text("Состав аллергенов не подтверждён — проверьте упаковку"))
                            .font(.subheadline).foregroundStyle(Palette.muted)
                    } else {
                        Text(currentProduct.allergens.map(L10n.text).joined(separator: ", "))
                            .font(.subheadline.weight(.medium)).foregroundStyle(Palette.terracotta)
                    }
                    if let trace = currentProduct.traceNote {
                        Text(trace.localized).font(.caption).foregroundStyle(Palette.muted)
                    }
                }

                if currentProduct.packageQuantity != nil {
                    Section {
                        HStack {
                            Text(L10n.text("Цена упаковки"))
                            Spacer()
                            TextField(L10n.text("Необязательно"), text: $priceText)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                        }
                        ShoppingCurrencyPicker(currency: $currency)
                        Button(L10n.text("Сохранить цену упаковки")) { savePrice() }
                            .disabled(ShoppingBudget.amount(from: priceText) == nil)
                    } header: {
                        Text(L10n.text("Моя цена"))
                    } footer: {
                        Text(L10n.text("Цена хранится локально и привязана только к этому продукту и рынку."))
                    }

                    Section {
                        HStack {
                            Text(L10n.format("Дома в запасе, %@", L10n.text(currentProduct.packageUnit ?? currentProduct.basisUnit)))
                            Spacer()
                            TextField(L10n.text("Например, 550"), text: $stockText)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                        }
                        Button(L10n.text("Обновить запас дома")) { savePantryStock() }
                            .disabled(QuantityInput.parse(stockText) == nil)
                    } header: {
                        Text(L10n.text("Запас дома"))
                    }
                }

                Section(L10n.text("Источник и проверка")) {
                    detailRow("Источник", currentProduct.source.publisher)
                    detailRow("Проверено", currentProduct.source.checkedDate)
                    if let link = currentProduct.source.link {
                        Link(destination: link) {
                            Label(L10n.text("Открыть официальную этикетку"), systemImage: "safari")
                        }
                    }
                    Button { showEditor = true } label: {
                        Label(L10n.text("У меня другие значения на банке"), systemImage: "pencil")
                    }
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage).font(.footnote).foregroundStyle(Palette.sage)
                    }
                }
            }
            .navigationTitle(L10n.text("Этикетка продукта"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L10n.text("Готово")) { dismiss() } }
            }
            .onAppear {
                currency = existingPrice?.currency ?? store.shoppingBudget.currency
                if let p = existingPrice {
                    priceText = p.packagePrice.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
                }
                if let q = existingPantry?.quantity {
                    stockText = q.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
                }
            }
            .sheet(isPresented: $showEditor) {
                LabelProductEditorSheet(marketCode: currentProduct.marketCode, editingProduct: currentProduct)
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(L10n.text(title)).foregroundStyle(Palette.muted)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(Palette.ink).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func savePrice() {
        guard let amount = ShoppingBudget.amount(from: priceText), amount > 0,
              let packQty = currentProduct.packageQuantity, packQty > 0 else { return }
        let unit = currentProduct.packageUnit ?? currentProduct.basisUnit
        let record = IngredientPrice(productName: currentProduct.displayTitle(includeMarket: true),
                                     packagePrice: amount, packageQuantity: packQty, packageUnit: unit,
                                     currency: currency, productRef: currentProduct.id)
        store.setIngredientPrice(record)
        statusMessage = L10n.text("Цена упаковки сохранена.")
    }

    private func savePantryStock() {
        guard let qty = QuantityInput.parse(stockText), qty >= 0 else { return }
        let unit = currentProduct.packageUnit ?? currentProduct.basisUnit
        var item = existingPantry ?? PantryItem(name: currentProduct.displayTitle(includeMarket: true),
                                                quantity: qty, unit: unit,
                                                category: currentProduct.category,
                                                productRef: currentProduct.id)
        item.quantity = qty
        item.unit = unit
        item.productRef = currentProduct.id
        store.savePantryItem(item)
        statusMessage = L10n.text("Запас дома обновлён.")
    }
}

/// Create a new packaged `LabelProduct` from any brand's nutrition label,
/// or save a local override revision for an existing product without mutating bundled data.
struct LabelProductEditorSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let marketCode: String
    var editingProduct: LabelProduct? = nil

    @State private var brand = ""
    @State private var packageTitle = ""
    @State private var market = "IL"
    @State private var role = "powder"
    @State private var basis: LabelNutritionBasis = .asSold
    @State private var basisQuantityText = "100"
    @State private var basisUnit = "г"
    @State private var servingText = ""
    @State private var packageText = ""
    @State private var kcalText = ""
    @State private var proteinText = ""
    @State private var fatText = ""
    @State private var carbsText = ""
    @State private var fiberText = ""
    @State private var calciumText = ""
    @State private var ironText = ""
    @State private var vitaminCText = ""
    @State private var vitaminDText = ""
    @State private var selectedAllergens: Set<String> = []
    @State private var allergensDeclared = false
    @State private var error: String?
    @State private var initialized = false

    private let allergenChoices = ["Молоко", "Соя", "Злаки с глютеном", "Овёс", "Яйцо", "Орехи", "Арахис"]

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.text("Продукт и упаковка")) {
                    TextField(L10n.text("Название бренда"), text: $brand)
                    TextField(L10n.text("Название с упаковки"), text: $packageTitle)
                    Picker(L10n.text("Рынок"), selection: $market) {
                        ForEach(LabelProduct.supportedMarkets, id: \.self) { code in
                            Text(LabelProduct.marketBadge(code)).tag(code)
                        }
                    }
                    Picker(L10n.text("Тип"), selection: $role) {
                        Text(L10n.text("Сухая смесь / порошок")).tag("powder")
                        Text(L10n.text("Жидкость / молоко")).tag("liquid")
                        Text(L10n.text("Продукт")).tag("food")
                    }
                    Picker(L10n.text("База таблицы на этикетке"), selection: $basis) {
                        Text(L10n.text("Как продаётся (as sold)")).tag(LabelNutritionBasis.asSold)
                        Text(L10n.text("Готовый напиток (as prepared)")).tag(LabelNutritionBasis.asPrepared)
                    }
                }

                Section {
                    HStack {
                        Text(L10n.text("На сколько указаны значения"))
                        Spacer()
                        TextField("100", text: $basisQuantityText)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 76)
                        Picker("", selection: $basisUnit) {
                            Text(L10n.text("г")).tag("г")
                            Text(L10n.text("мл")).tag("мл")
                        }
                        .labelsHidden().frame(width: 68)
                    }
                    HStack {
                        Text(L10n.format("Порция, %@", L10n.text(basisUnit)))
                        Spacer()
                        TextField(L10n.text("Необязательно"), text: $servingText)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                    }
                    HStack {
                        Text(L10n.format("Вся упаковка, %@", L10n.text(basisUnit)))
                        Spacer()
                        TextField(L10n.text("Необязательно"), text: $packageText)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110)
                    }
                } header: {
                    Text(L10n.text("Единицы и фасовка"))
                } footer: {
                    Text(L10n.text("Пустое поле означает «не указано». Введите 0 только если на этикетке явно указан ноль."))
                }

                Section(L10n.text("Пищевая ценность на базу")) {
                    nutrientField("Калории, ккал", text: $kcalText)
                    nutrientField("Белки, г", text: $proteinText)
                    nutrientField("Жиры, г", text: $fatText)
                    nutrientField("Углеводы, г", text: $carbsText)
                    nutrientField("Клетчатка, г", text: $fiberText)
                    nutrientField("Кальций, мг", text: $calciumText)
                    nutrientField("Железо, мг", text: $ironText)
                    nutrientField("Витамин C, мг", text: $vitaminCText)
                    nutrientField("Витамин D, мкг", text: $vitaminDText)
                }

                Section(L10n.text("Аллергены с этикетки")) {
                    Toggle(L10n.text("Аллергены проверены по этикетке"), isOn: $allergensDeclared)
                        .tint(Palette.sage)
                    ForEach(allergenChoices, id: \.self) { allergen in
                        Toggle(L10n.text(allergen), isOn: Binding(
                            get: { selectedAllergens.contains(allergen) },
                            set: { on in
                                if on { selectedAllergens.insert(allergen) } else { selectedAllergens.remove(allergen) }
                            }
                        ))
                        .tint(Palette.terracotta)
                    }
                }

                if let error {
                    Section {
                        Text(error).font(.footnote).foregroundStyle(Palette.terracotta)
                    }
                }
            }
            .navigationTitle(L10n.text(editingProduct == nil ? "Свой продукт с этикетки" : "Моя ревизия этикетки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L10n.text("Сохранить"), action: save) }
            }
            .onAppear(perform: populate)
        }
    }

    private func nutrientField(_ label: String, text: Binding<String>) -> some View {
        HStack {
            Text(L10n.text(label))
            Spacer()
            TextField(L10n.text("Не указано"), text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
        }
    }

    private func populate() {
        guard !initialized else { return }
        initialized = true
        market = editingProduct?.marketCode ?? marketCode
        guard let source = editingProduct else { return }
        brand = source.brand
        packageTitle = source.packageTitle
        role = source.role
        basis = source.nutritionBasis
        basisQuantityText = formatNumber(source.basisQuantity)
        basisUnit = LabelProduct.canonicalUnit(source.basisUnit) == "мл" ? "мл" : "г"
        servingText = source.servingQuantity.map(formatNumber) ?? ""
        packageText = source.packageQuantity.map(formatNumber) ?? ""
        kcalText = source.kcalPerBasis.map(formatNumber) ?? ""
        proteinText = source.nutrientsPerBasis["protein"].map { formatNumber($0.amount) } ?? ""
        fatText = source.nutrientsPerBasis["fat"].map { formatNumber($0.amount) } ?? ""
        carbsText = source.nutrientsPerBasis["carbohydrate"].map { formatNumber($0.amount) } ?? ""
        fiberText = source.nutrientsPerBasis["fiber"].map { formatNumber($0.amount) } ?? ""
        calciumText = source.nutrientsPerBasis["calcium"].map { formatNumber($0.amount) } ?? ""
        ironText = source.nutrientsPerBasis["iron"].map { formatNumber($0.amount) } ?? ""
        vitaminCText = source.nutrientsPerBasis["vitamin_c"].map { formatNumber($0.amount) } ?? ""
        vitaminDText = source.nutrientsPerBasis["vitamin_d"].map { formatNumber($0.amount) } ?? ""
        selectedAllergens = Set(source.allergens)
        allergensDeclared = source.allergenStatus == .declared
    }

    private func formatNumber(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }

    private func optionalNonNegative(_ raw: String) -> (valid: Bool, value: Double?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return (true, nil) }
        guard let value = QuantityInput.parse(trimmed), value >= 0 else { return (false, nil) }
        return (true, value)
    }

    private func save() {
        let cleanTitle = packageTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty,
              let basisQty = QuantityInput.parse(basisQuantityText), basisQty > 0 else {
            error = L10n.text("Укажите название и положительную базу расчёта.")
            return
        }
        let kcalParsed = optionalNonNegative(kcalText)
        let servingParsed = optionalNonNegative(servingText)
        let packParsed = optionalNonNegative(packageText)
        guard kcalParsed.valid, servingParsed.valid, packParsed.valid else {
            error = L10n.text("Проверьте введённые числа.")
            return
        }
        var nutrients: [String: LabelNutrientRecord] = editingProduct?.nutrientsPerBasis ?? [:]
        let pairs: [(String, String, String)] = [
            ("protein", proteinText, "г"), ("fat", fatText, "г"),
            ("carbohydrate", carbsText, "г"), ("fiber", fiberText, "г"),
            ("calcium", calciumText, "мг"), ("iron", ironText, "мг"),
            ("vitamin_c", vitaminCText, "мг"), ("vitamin_d", vitaminDText, "мкг")
        ]
        for (key, text, unit) in pairs {
            let parsed = optionalNonNegative(text)
            guard parsed.valid else {
                error = L10n.text("Проверьте значения нутриентов.")
                return
            }
            if let value = parsed.value {
                nutrients[key] = LabelNutrientRecord(amount: value, unit: unit)
            } else {
                nutrients.removeValue(forKey: key)
            }
        }
        let allergens = selectedAllergens.sorted()
        let status: LabelAllergenStatus = allergensDeclared ? .declared : .unknown
        let saved: LabelProduct
        if let existing = editingProduct {
            var revised = existing.makeLocalRevision(
                kcal: kcalParsed.value,
                nutrients: nutrients,
                packageQuantity: packParsed.value.flatMap { $0 > 0 ? $0 : nil },
                servingQuantity: servingParsed.value.flatMap { $0 > 0 ? $0 : nil },
                allergens: allergens,
                allergenStatus: status
            )
            revised.brand = cleanBrand.isEmpty ? existing.brand : cleanBrand
            revised.packageTitle = cleanTitle
            revised.marketCode = market
            revised.role = role
            revised.nutritionBasis = basis
            revised.basisQuantity = basisQty
            revised.basisUnit = basisUnit
            saved = revised
        } else {
            let stamp = ISO8601DateFormatter.string(from: .now, timeZone: .current, formatOptions: [.withFullDate])
            saved = LabelProduct(
                id: "custom.\(UUID().uuidString.prefix(10).lowercased())",
                packID: nil,
                brand: cleanBrand.isEmpty ? L10n.text("Свой продукт") : cleanBrand,
                line: cleanTitle,
                packageTitle: cleanTitle,
                flavorTitle: .uniform(cleanTitle),
                marketCode: market,
                sku: nil,
                barcode: nil,
                labelRevision: "user-\(stamp)",
                role: role,
                nutritionBasis: basis,
                basisQuantity: basisQty,
                basisUnit: basisUnit,
                kcalPerBasis: kcalParsed.value,
                nutrientsPerBasis: nutrients,
                packageQuantity: packParsed.value.flatMap { $0 > 0 ? $0 : nil },
                packageUnit: packParsed.value.map { _ in basisUnit },
                servingQuantity: servingParsed.value.flatMap { $0 > 0 ? $0 : nil },
                servingUnit: servingParsed.value.map { _ in basisUnit },
                allergens: allergens,
                allergenStatus: status,
                category: role == "liquid" ? "Молочные продукты" : "Коктейли и смеси",
                source: LabelProductSource(publisher: L10n.text("Ваша этикетка"), url: nil, checkedDate: stamp, isUserEdited: true),
                isLocalOverride: true
            )
        }
        guard store.saveLabelProduct(saved) else {
            error = L10n.text("Не удалось сохранить продукт.")
            return
        }
        dismiss()
    }
}

/// Repeat a saved breakfast or shake for ONE chosen member across chosen open days.
/// Defaults to the first confirmed adult (`ageYears >= 18`); never auto-selects children
/// or the whole family; applying shows a clear preview and is idempotent & undoable.
struct RepeatBreakfastSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let recipe: Recipe

    @State private var selectedMemberID: String = ""
    @State private var selectedDays: Set<Int> = []
    @State private var servings: Double = 1.0
    @State private var replaceMemberExisting: Bool = true
    @State private var confirmNonAdult: Bool = false
    @State private var initialized = false

    private var selectedMember: FamilyMember? {
        store.state.members.first { $0.id == selectedMemberID }
    }

    private var needsAgeConfirmation: Bool {
        guard let member = selectedMember else { return false }
        return (member.ageYears ?? 0) < 18
    }

    private var openDays: [Int] {
        store.openBreakfastDays(for: selectedMemberID)
    }

    private var preview: ReplanPreview {
        store.makeRepeatBreakfastPreview(
            recipe: recipe,
            memberID: selectedMemberID,
            days: selectedDays,
            servings: servings,
            replaceMemberExisting: replaceMemberExisting
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        RecipePicture(recipe: recipe, thumbnail: true)
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(recipe.displayTitle).font(.headline)
                            Text(L10n.text("Назначение только для одного участника — завтрак остальной семьи не меняется."))
                                .font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                    Picker(L10n.text("Для кого"), selection: $selectedMemberID) {
                        ForEach(store.state.members) { member in
                            Text(member.name).tag(member.id)
                        }
                    }
                    if needsAgeConfirmation {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(L10n.text("Возраст участника меньше 18 лет или не указан. Коктейли и заменители еды не подбираются автоматически для детей — убедитесь, что это подходит."),
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.caption).foregroundStyle(Palette.terracotta)
                            Toggle(L10n.text("Подтверждаю назначение вручную"), isOn: $confirmNonAdult)
                                .tint(Palette.terracotta)
                        }
                    }
                    Stepper(L10n.format("Порций: %@", servings.formatted(.number.precision(.fractionLength(0...2)))),
                            value: $servings, in: 0.5...4.0, step: 0.5)
                    Toggle(L10n.text("Заменить только мой завтрак"), isOn: $replaceMemberExisting)
                        .tint(Palette.sage)
                } header: {
                    Text(L10n.text("Участник и порция"))
                }

                Section {
                    HStack(spacing: 8) {
                        ForEach(BreakfastRepeatPreset.allCases) { preset in
                            Button(preset.title) {
                                selectedDays = preset.days(openDays: openDays, startDate: store.state.startDate)
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .foregroundStyle(Palette.sage)
                            .background(Palette.paleSage, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    ForEach(store.currentDay..<7, id: \.self) { day in
                        let isOpen = openDays.contains(day)
                        Toggle(isOn: Binding(
                            get: { selectedDays.contains(day) },
                            set: { enabled in
                                if enabled { selectedDays.insert(day) } else { selectedDays.remove(day) }
                            }
                        )) {
                            HStack {
                                Text(store.dateLabel(day))
                                Spacer()
                                if !isOpen {
                                    Text(L10n.text("недоступно")).font(.caption).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                        .disabled(!isOpen)
                        .tint(Palette.sage)
                    }
                } header: {
                    Text(L10n.text("Дни текущей недели"))
                } footer: {
                    Text(L10n.text("Пресеты — только быстрый выбор дней. Повтор создаёт план и покупки, не записывает дневник и не списывает запасы."))
                }

                Section(L10n.text("Предпросмотр изменений")) {
                    let currentPreview = preview
                    Text(currentPreview.explanation)
                        .font(.caption).foregroundStyle(Palette.muted)
                    if currentPreview.changes.isEmpty {
                        Text(currentPreview.emptyMessage)
                            .font(.subheadline).foregroundStyle(Palette.muted)
                    } else {
                        ForEach(currentPreview.changes) { change in
                            if let slot = store.state.slots.first(where: { $0.id == change.slotID }) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(store.dateLabel(slot.day))
                                        .font(.caption.weight(.bold)).foregroundStyle(Palette.terracotta)
                                    Text(change.summaryDetail ?? recipe.displayTitle)
                                        .font(.subheadline).foregroundStyle(Palette.ink)
                                }
                            }
                        }
                        if !currentPreview.shoppingDelta.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.text("Изменение в покупках"))
                                    .font(.caption.weight(.semibold)).foregroundStyle(Palette.sage)
                                ForEach(currentPreview.shoppingDelta, id: \.self) { line in
                                    Text("• \(line)").font(.caption).foregroundStyle(Palette.ink)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(L10n.text("Повторить на дни"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("Применить")) {
                        store.applyReplan(preview)
                        dismiss()
                    }
                    .disabled(preview.changes.isEmpty || (needsAgeConfirmation && !confirmNonAdult))
                }
            }
            .onAppear(perform: configureDefaults)
            .onChange(of: selectedMemberID) { _, _ in
                confirmNonAdult = false
                selectedDays = selectedDays.intersection(openDays)
            }
        }
    }

    private func configureDefaults() {
        guard !initialized else { return }
        initialized = true
        selectedMemberID = store.defaultShakeMemberID
        if let firstOpen = openDays.first {
            selectedDays = [firstOpen]
        }
    }
}

/// One person's breakfasts for the open days of this week, each day with its own shake.
/// Applies through the same preview as a single repeat, so nothing changes silently.
struct BreakfastWeekSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let shakes: [Recipe]

    @State private var memberID = ""
    @State private var choices: [Int: String] = [:]
    @State private var confirmNonAdult = false

    private var member: FamilyMember? { store.state.members.first { $0.id == memberID } }
    private var needsAgeConfirmation: Bool { (member?.ageYears ?? 0) < 18 }
    private var openDays: [Int] { store.openBreakfastDays(for: memberID) }
    private var preview: ReplanPreview {
        let byID = Dictionary(shakes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return store.makeBreakfastWeekPreview(recipesByDay: choices.compactMapValues { byID[$0] }, memberID: memberID)
    }

    var body: some View {
        NavigationStack {
            let current = preview
            Form {
                Section {
                    Picker(L10n.text("Для кого"), selection: $memberID) {
                        ForEach(store.state.members) { Text($0.name).tag($0.id) }
                    }
                    if needsAgeConfirmation {
                        Label(L10n.text("Возраст участника меньше 18 лет или не указан. Коктейли и заменители еды не подбираются автоматически для детей — убедитесь, что это подходит."),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Palette.terracotta)
                        Toggle(L10n.text("Подтверждаю назначение вручную"), isOn: $confirmNonAdult)
                            .tint(Palette.terracotta)
                    }
                } footer: {
                    Text(L10n.text("Завтраки остальной семьи, обеды и ужины не меняются."))
                }

                Section {
                    if openDays.isEmpty {
                        Text(L10n.text("На этой неделе не осталось открытых завтраков."))
                            .foregroundStyle(Palette.muted)
                    }
                    ForEach(openDays, id: \.self) { day in
                        Picker(store.dateLabel(day), selection: Binding(
                            get: { choices[day] ?? "" },
                            set: { choices[day] = $0.isEmpty ? nil : $0 }
                        )) {
                            Text(L10n.text("Не менять")).tag("")
                            ForEach(shakes) { Text($0.displayTitle).tag($0.id) }
                        }
                    }
                } header: {
                    HStack {
                        Text(L10n.text("Дни текущей недели"))
                        Spacer()
                        Button(L10n.text("По очереди")) {
                            choices = BreakfastRotation.fill(openDays: openDays, recipeIDs: shakes.map(\.id))
                        }
                        .font(.caption.weight(.semibold))
                        .disabled(openDays.isEmpty)
                    }
                } footer: {
                    Text(L10n.text("Список покупок обновится, дневник и запасы — нет."))
                }

                if !choices.isEmpty {
                    Section(L10n.text("Предпросмотр изменений")) {
                        if current.changes.isEmpty {
                            Text(current.explanation).font(.footnote).foregroundStyle(Palette.muted)
                            Text(current.emptyMessage).font(.subheadline)
                        }
                        ForEach(current.changes) { change in
                            if let slot = store.state.slots.first(where: { $0.id == change.slotID }) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(store.dateLabel(slot.day))
                                        .font(.caption.weight(.bold)).foregroundStyle(Palette.terracotta)
                                    Text(change.summaryDetail ?? "").font(.subheadline)
                                }
                            }
                        }
                        ForEach(current.shoppingDelta, id: \.self) { line in
                            Text("• \(line)").font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle(L10n.text("Завтраки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("Применить")) {
                        store.applyReplan(preview)
                        dismiss()
                    }
                    .disabled(current.changes.isEmpty || (needsAgeConfirmation && !confirmNonAdult))
                }
            }
            .onAppear { if memberID.isEmpty { memberID = store.defaultShakeMemberID } }
            .onChange(of: memberID) { _, _ in
                confirmNonAdult = false
                let open = Set(openDays)
                choices = choices.filter { open.contains($0.key) }
            }
        }
    }
}

extension LadStore {
    /// Breakfasts that can still change this week for one person.
    func openBreakfastDays(for memberID: String) -> [Int] {
        (currentDay..<7).filter { day in
            guard let slot = state.slots.first(where: { $0.day == day && $0.kind == 0 }) else { return false }
            return !isSkipped(slot) && !state.eatenIDs.contains("\(slot.id)-\(memberID)")
        }
    }

    /// Current member when a confirmed adult, otherwise the first confirmed adult; a child is never picked silently.
    var defaultShakeMemberID: String {
        if (currentMember.ageYears ?? 0) >= 18 { return currentMember.id }
        return state.members.first { ($0.ageYears ?? 0) >= 18 }?.id ?? currentMember.id
    }
}

/// Fast, honest shake logging:
/// - "Приготовил дома": creates PreparedDish, optionally consumes raw ingredients ONCE
///   (never negative, reports shortage/unknown stock), logs drunk fraction (`¼`/`½`/`¾`/`1`),
///   keeps remainder in PreparedDish, and rolls back atomically if diary save fails.
/// - "Выпил вне дома": logs DiaryEntry only with zero pantry/batch impact.
struct QuickShakeLogSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss

    let recipe: Recipe
    var slot: MealSlot? = nil

    @State private var mode = 0 // 0 = home, 1 = away
    @State private var cookedServings: Double = 1.0
    @State private var drunkServings: Double = 1.0
    @State private var consumePantry: Bool = true
    @State private var mealKind: Int = 0
    @State private var memberID: String = ""
    @State private var reportMessage: String?
    @State private var errorMessage: String?
    @State private var initialized = false

    private let fractionChoices: [(label: String, value: Double)] = [
        ("¼", 0.25), ("½", 0.5), ("¾", 0.75), ("1", 1.0)
    ]

    private var effectiveMaxDrunk: Double {
        mode == 0 ? cookedServings : 10.0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(recipe.displayTitle).font(.headline)
                    Picker(L10n.text("Режим"), selection: $mode) {
                        Text(L10n.text("Приготовил дома")).tag(0)
                        Text(L10n.text("Выпил вне дома")).tag(1)
                    }
                    .pickerStyle(.segmented)
                    Picker(L10n.text("Кто выпил"), selection: $memberID) {
                        ForEach(store.state.members) { member in
                            Text(member.name).tag(member.id)
                        }
                    }
                    Picker(L10n.text("Приём пищи"), selection: $mealKind) {
                        ForEach(0..<4, id: \.self) { kind in
                            Text(DiaryCore.preparationLabel(kind)).tag(kind)
                        }
                    }
                }

                if mode == 0 {
                    Section {
                        Stepper(L10n.format("Приготовил: %@ порц.", cookedServings.formatted(.number.precision(.fractionLength(0...2)))),
                                value: $cookedServings, in: 0.25...10, step: 0.25)
                        Toggle(L10n.text("Списать продукты из запасов"), isOn: $consumePantry)
                            .tint(Palette.sage)
                    } footer: {
                        Text(L10n.text("Сырьё списывается один раз за весь приготовленный объём. Если выпили часть, остаток сохранится в готовой еде."))
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        ForEach(fractionChoices, id: \.value) { choice in
                            Button(choice.label) {
                                drunkServings = min(choice.value, effectiveMaxDrunk)
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(abs(drunkServings - choice.value) < 0.001 ? .white : Palette.sage)
                            .background(abs(drunkServings - choice.value) < 0.001 ? Palette.sage : Palette.paleSage,
                                        in: RoundedRectangle(cornerRadius: 10))
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Text(L10n.text("Выпил сейчас, порций"))
                        Spacer()
                        TextField("1", value: $drunkServings, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 84)
                    }
                    if mode == 0 {
                        let leftover = max(0, cookedServings - drunkServings)
                        Text(L10n.format("Останется в готовой еде: %@ порц.", leftover.formatted(.number.precision(.fractionLength(0...2)))))
                            .font(.caption).foregroundStyle(Palette.sage)
                    }
                    if let ml = recipe.liquidMillilitresPerServing, ml > 0 {
                        Text(L10n.format("В водный баланс попадёт: %d мл (учитывается один раз после отметки факта)", Int((ml * drunkServings).rounded())))
                            .font(.caption).foregroundStyle(Palette.muted)
                    }
                } header: {
                    Text(L10n.text("Фактически выпито"))
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).font(.footnote).foregroundStyle(Palette.terracotta)
                    }
                }
            }
            .navigationTitle(L10n.text("Приготовил / выпил"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("Записать"), action: save)
                        .disabled(!drunkServings.isFinite || drunkServings <= 0 || drunkServings > effectiveMaxDrunk)
                }
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                memberID = store.currentMember.id
                mealKind = slot?.kind ?? recipe.mealKinds.first ?? 0
            }
            .alert(L10n.text("Записано с примечанием"), isPresented: Binding(get: { reportMessage != nil }, set: { if !$0 { reportMessage = nil; dismiss() } })) {
                Button(L10n.text("Готово"), role: .cancel) {
                    reportMessage = nil
                    dismiss()
                }
            } message: {
                Text(reportMessage ?? "")
            }
        }
    }

    private func save() {
        guard let member = store.state.members.first(where: { $0.id == memberID }),
              drunkServings.isFinite, drunkServings > 0, drunkServings <= effectiveMaxDrunk else {
            errorMessage = L10n.text("Проверьте количество порций.")
            return
        }
        let previousState = store.state
        var consumptionNotes: [String] = []
        var food = DiaryFood(recipe: recipe, servings: drunkServings)
        food.preparation = .fresh

        if mode == 0 {
            let batch = PreparedDish(
                food: DiaryFood(recipe: recipe, servings: 1),
                totalServings: cookedServings,
                preparedAt: store.now,
                useBy: Calendar.current.date(byAdding: .day, value: 1, to: store.now) ?? store.now
            )
            let report = store.savePreparedDishWithReport(batch, cookedRecipe: recipe, consumePantry: consumePantry)
            food.preparedDishID = batch.id
            if !report.shortIngredients.isEmpty {
                consumptionNotes.append(L10n.format("В запасах не хватило для списания: %@. Остаток обнулён без ухода в минус.",
                                                    report.shortIngredients.map(L10n.text).joined(separator: ", ")))
            }
            if !report.unknownStockIngredients.isEmpty {
                consumptionNotes.append(L10n.format("Неизвестное количество в запасах не изменено: %@.",
                                                    report.unknownStockIngredients.map(L10n.text).joined(separator: ", ")))
            }
        }

        let planKey: String? = slot.map { DiaryCore.planKey(startDate: store.state.startDate, slotID: $0.id, memberID: member.id) }
        let entry = DiaryEntry(
            memberID: member.id,
            memberName: member.name,
            eatenAt: store.now,
            mealKind: mealKind,
            planKey: planKey,
            foods: [food],
            note: mode == 1 ? L10n.text("Вне дома") : ""
        )

        guard store.saveDiaryEntry(entry) else {
            store.state = previousState
            errorMessage = L10n.text("Не удалось сохранить запись в дневник. Изменения отменены.")
            return
        }

        if consumptionNotes.isEmpty {
            dismiss()
        } else {
            reportMessage = consumptionNotes.joined(separator: "\n")
        }
    }
}
