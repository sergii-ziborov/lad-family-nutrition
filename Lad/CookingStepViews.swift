import SwiftUI

/// A recipe step drawn as a short illustrated list: each action gets its own
/// row with an icon for the kind of work, chips for heat, time and degrees, the
/// products it uses with their amounts, and how to tell it is done.
struct StepActionsView: View {
    let recipe: Recipe
    let index: Int
    let portions: Double
    var compact = false

    var body: some View {
        let actions = StepReader.actions(in: CookingGuide.stepText(recipe: recipe, index: index), language: L10n.languageCode)
        let rows = Self.amounts(recipe: recipe, index: index, portions: portions)
        let fallback = actions.firstIndex { $0.kind != .tip && $0.kind != .done } ?? 0
        let owners = rows.map { StepReader.actionIndex(for: $0.name, source: $0.source, in: actions) ?? fallback }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(actions.indices, id: \.self) { position in
                StepActionRow(action: actions[position],
                              amounts: rows.indices.filter { owners[$0] == position }.map { rows[$0] },
                              isLast: position == actions.count - 1,
                              compact: compact,
                              timer: .init(recipeID: recipe.id, step: index, action: position))
            }
        }
    }

    /// Measured amounts first named in this step, then salt or pepper «по вкусу»
    /// when the step seasons and the recipe left them unmeasured.
    static func amounts(recipe: Recipe, index: Int, portions: Double) -> [CookingGuide.StepAmount] {
        var rows = CookingGuide.stepAmounts(recipe: recipe, index: index, portions: portions)
        let listed = Set(rows.map { ProductNames.canonical($0.source) })
        rows += CookingGuide.tasteAmounts(recipe: recipe, index: index).filter { !listed.contains(ProductNames.canonical($0.source)) }
        return rows
    }
}

private struct StepActionRow: View {
    let action: StepAction
    let amounts: [CookingGuide.StepAmount]
    let isLast: Bool
    let compact: Bool
    let timer: TimerPlace

    struct TimerPlace {
        let recipeID: String
        let step: Int
        let action: Int
    }

    private var iconSize: CGFloat { compact ? 26 : 38 }

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 10 : 14) {
            VStack(spacing: 0) {
                Image(systemName: action.kind.symbol)
                    .font(.system(size: action.kind == .other ? (compact ? 6 : 8) : (compact ? 11 : 16), weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: iconSize, height: iconSize)
                    .background(iconBackground, in: Circle())
                    .accessibilityHidden(true)
                if !isLast {
                    Rectangle().fill(Palette.line).frame(width: 2).frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: iconSize)
            content
                .padding(.bottom, isLast ? 0 : (compact ? 12 : 20))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var content: some View {
        switch action.kind {
        case .tip, .done:
            Text(action.text)
                .font(compact ? .system(size: 14) : .system(size: 17, design: .serif))
                .foregroundStyle(Palette.ink).lineSpacing(compact ? 2 : 4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, compact ? 10 : 14).padding(.vertical, compact ? 8 : 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(action.kind == .tip ? Palette.peach.opacity(0.55) : Palette.paleSage.opacity(0.8),
                            in: RoundedRectangle(cornerRadius: compact ? 11 : 15))
        default:
            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                Text(emphasized(action.text))
                    .font(compact ? .system(size: 15) : .system(size: 19, design: .serif))
                    .foregroundStyle(Palette.ink).lineSpacing(compact ? 2 : 4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: iconSize, alignment: .center)
                if hasChips {
                    ChipFlow(spacing: 6) {
                        if let heat = action.heat { HeatChip(heat: heat, compact: compact) }
                        if let temperature = action.temperature {
                            InfoChip(symbol: "thermometer.medium", text: temperature, compact: compact)
                        }
                        ForEach(Array(action.durations.enumerated()), id: \.offset) { offset, duration in
                            if let seconds = duration.timerSeconds {
                                StepTimerChip(id: "\(timer.recipeID)|\(timer.step)|\(timer.action)|\(offset)",
                                              recipeID: timer.recipeID, step: timer.step,
                                              title: TimerText.title(action.text), duration: duration,
                                              seconds: seconds, compact: compact)
                            } else {
                                InfoChip(symbol: "timer", text: duration.label, compact: compact)
                            }
                        }
                        if let interval = action.interval {
                            InfoChip(symbol: "arrow.clockwise", text: L10n.format("каждые %@", interval.label), compact: compact)
                        }
                    }
                }
                if !amounts.isEmpty {
                    if compact {
                        StepAmountsList(rows: amounts, compact: true)
                    } else {
                        ActionAmounts(rows: amounts)
                    }
                }
                if let doneWhen = action.doneWhen {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.sage)
                        Text(doneWhen).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: compact ? 13 : 15, weight: .medium))
                    .padding(.horizontal, compact ? 9 : 12).padding(.vertical, compact ? 6 : 9)
                    .background(Palette.paleSage.opacity(0.7), in: RoundedRectangle(cornerRadius: compact ? 9 : 12))
                }
            }
        }
    }

    private var hasChips: Bool {
        action.heat != nil || action.temperature != nil || !action.durations.isEmpty || action.interval != nil
    }

    private var iconColor: Color {
        switch action.kind {
        case .tip: return Palette.terracotta
        case .done: return .white
        default: return Palette.sage
        }
    }

    private var iconBackground: Color {
        switch action.kind {
        case .tip: return Palette.peach
        case .done: return Palette.sage
        default: return Palette.paleSage
        }
    }

    /// Minutes, centimetres and degrees in the sentence read a little bolder.
    private func emphasized(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        for range in StepReader.emphasis(in: text) {
            guard let target = Range(range, in: result) else { continue }
            result[target].inlinePresentationIntent = .stronglyEmphasized
            result[target].foregroundColor = Palette.sage
        }
        return result
    }
}

/// Products of one action with their photos: what to take and how much.
private struct ActionAmounts: View {
    let rows: [CookingGuide.StepAmount]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 46) }
                HStack(spacing: 10) {
                    IngredientPhoto(name: row.source.isEmpty ? row.name : row.source)
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    Text(row.name).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(row.displayAmount).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.sage)
                        if let hint = row.hint {
                            Text(hint).font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                    }
                }
                .padding(.vertical, 7)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 3)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct HeatChip: View {
    let heat: StepAction.Heat
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { flame in
                    Image(systemName: "flame.fill")
                        .foregroundStyle(flame < heat.flames ? Palette.terracotta : Palette.terracotta.opacity(0.22))
                }
            }
            .font(.system(size: compact ? 9 : 11))
            Text(L10n.text(heat.label))
        }
        .font(.system(size: compact ? 11 : 13, weight: .semibold))
        .foregroundStyle(Palette.terracotta)
        .padding(.horizontal, compact ? 7 : 10).padding(.vertical, compact ? 3 : 5)
        .background(Palette.peach.opacity(0.6), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text(heat.label))
    }
}

private struct InfoChip: View {
    let symbol: String
    let text: String
    let compact: Bool

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: compact ? 11 : 13, weight: .semibold))
            .foregroundStyle(Palette.sage)
            .padding(.horizontal, compact ? 7 : 10).padding(.vertical, compact ? 3 : 5)
            .background(Palette.paleSage, in: Capsule())
    }
}

/// Chips laid out left to right, wrapping onto the next line when they do not fit.
struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.items.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append(index)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

extension StepAction.Kind {
    var symbol: String {
        switch self {
        case .prep: return "tray.fill"
        case .cut: return "carrot.fill"
        case .shape: return "hand.raised.fill"
        case .wash: return "water.waves"
        case .mix: return "arrow.triangle.2.circlepath"
        case .pour: return "drop.fill"
        case .fry: return "frying.pan.fill"
        case .boil: return "cooktop.fill"
        case .simmer: return "hourglass"
        case .bake: return "oven.fill"
        case .season: return "sparkles"
        case .cool: return "snowflake"
        case .rest: return "timer"
        case .serve: return "fork.knife"
        case .other: return "circle.fill"
        case .tip: return "lightbulb.fill"
        case .done: return "checkmark.seal.fill"
        }
    }
}

extension StepAction.Heat {
    var flames: Int {
        switch self {
        case .lowest, .low: return 1
        case .medium: return 2
        case .high: return 3
        }
    }

    /// Russian key for `L10n.text`.
    var label: String {
        switch self {
        case .lowest: return "Самый слабый огонь"
        case .low: return "Слабый огонь"
        case .medium: return "Средний огонь"
        case .high: return "Сильный огонь"
        }
    }
}

extension StepAction.Duration {
    var label: String {
        switch unit {
        case .seconds: return L10n.format("%@ сек", value)
        case .minutes: return L10n.format("%@ мин", value)
        case .hours: return L10n.format("%@ ч", value)
        }
    }
}

/// Sides served with this meal («+ Гороховое пюре с луком» on the meal card):
/// each opens its own recipe, with ingredients, amounts and cooking steps.
struct SideDishesSection: View {
    @EnvironmentObject var store: LadStore
    let slot: MealSlot
    let main: Recipe

    var body: some View {
        let current = store.state.slots.first { $0.id == slot.id } ?? slot
        let sides = store.recipes(current).filter { !$0.isBeverage && $0.id != main.id && !$0.isUnavailable }
        if current.recipeID == main.id, !sides.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "Подаётся вместе с", trailing: nil)
                ForEach(sides) { side in
                    NavigationLink { RecipeDetailView(recipe: side) } label: {
                        HStack(spacing: 12) {
                            RecipePicture(recipe: side, thumbnail: true).frame(width: 58, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.text(side.title)).font(.system(size: 16, weight: .semibold, design: .serif))
                                    .foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(L10n.format("%d мин · ингредиентов: %d · шагов: %d", side.minutes, side.ingredients.count, side.steps.count))
                                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                                Text(L10n.text("Рецепт и шаги готовки"))
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.sage)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").foregroundStyle(Palette.sage)
                        }
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
