import ImageIO
import SwiftUI
import Translation

/// Catalogue entry for recipe feeds from other sites.
struct RecipeFeedsCatalogueCard: View {
    @ObservedObject private var library = RecipeFeedLibrary.shared

    var body: some View {
        NavigationLink { RecipeFeedsView() } label: {
            HStack(spacing: 14) {
                Image(systemName: "dot.radiowaves.up.forward")
                    .font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.sage)
                    .frame(width: 52, height: 52)
                    .background(Palette.paleSage, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Рецепты с других сайтов"))
                        .font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    Text(library.snapshots.isEmpty
                         ? L10n.text("Открытые сборники, которые разрешают подключать свои рецепты. Включите те, что нравятся.")
                         : L10n.format("Подключено сборников: %d · рецептов: %d", library.snapshots.count, library.recipes.count))
                        .font(.system(size: 13)).foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").foregroundStyle(Palette.sage)
            }
            .padding(19)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

struct RecipeFeedsView: View {
    @ObservedObject private var library = RecipeFeedLibrary.shared
    @StateObject private var translator = FeedTranslator()
    @State private var query = ""
    @State private var visibleCount = 30
    @State private var showCustom = false
    @State private var removing: RecipeFeed?

    private var results: [(feed: RecipeFeed, recipe: FeedRecipe)] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return library.recipes }
        return library.recipes.filter { entry in
            entry.recipe.title.localizedCaseInsensitiveContains(text) ||
                translator.text(entry.recipe.title).localizedCaseInsensitiveContains(text) ||
                entry.recipe.ingredients.contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    var body: some View {
        let results = results
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(L10n.text("Рецепты загружаются с сайта сборника на этот iPhone, только когда вы его включили. Понравившийся рецепт можно сохранить к своим блюдам, исправить и поставить в меню."))
                    .font(.system(size: 14)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Array(library.available.enumerated()), id: \.element.id) { index, feed in
                        if index > 0 { Divider().padding(.leading, 16) }
                        FeedSourceRow(feed: feed) { removing = feed }
                    }
                }
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                Button { showCustom = true } label: {
                    Label(L10n.text("Добавить свою ссылку RSS"), systemImage: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(Palette.sage)
                        .background(Palette.paleSage.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)

                if !library.snapshots.isEmpty {
                    SectionHeading(title: "Рецепты", trailing: L10n.format("%d ШТ.", results.count)).padding(.top, 6)
                    HStack(spacing: 9) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                        TextField(L10n.text("Блюдо или продукт"), text: $query)
                            .font(.system(size: 16)).autocorrectionDisabled()
                    }
                    .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 15))
                    FeedTranslationToggle(translator: translator)
                    if results.isEmpty {
                        Text(L10n.text("Ничего не нашлось. Попробуйте другое слово."))
                            .font(.system(size: 14)).foregroundStyle(Palette.muted)
                    }
                    ForEach(results.prefix(visibleCount), id: \.recipe.id) { entry in
                        NavigationLink {
                            FeedRecipeView(feed: entry.feed, recipe: entry.recipe, translator: translator)
                        } label: { FeedRecipeRow(entry: entry, title: translator.text(entry.recipe.title)) }
                            .buttonStyle(.plain)
                    }
                    if results.count > visibleCount {
                        Button(L10n.text("Показать ещё")) { visibleCount += 30 }
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.sage)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 21).padding(.top, 14).padding(.bottom, 34)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(L10n.text("Рецепты с других сайтов"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await library.refreshAll() }
        .task { await library.refreshStale() }
        .onChange(of: query) { _, _ in visibleCount = 30 }
        .onChange(of: library.recipes.count, initial: true) { _, _ in
            translator.titles = library.snapshots.filter { $0.language == "en" }.flatMap { $0.recipes.map(\.title) }
        }
        .modifier(FeedTranslation(translator: translator))
        .sheet(isPresented: $showCustom) { CustomFeedSheet() }
        .confirmationDialog(L10n.text("Отключить сборник?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { feed in
            Button(L10n.text("Отключить"), role: .destructive) { library.disconnect(feed.id) }
        } message: { _ in
            Text(L10n.text("Загруженные рецепты удалятся с iPhone. Блюда, которые вы сохранили к себе, останутся."))
        }
    }
}

private struct FeedSourceRow: View {
    @ObservedObject private var library = RecipeFeedLibrary.shared
    let feed: RecipeFeed
    let onDisconnect: () -> Void

    var body: some View {
        let snapshot = library.snapshot(feed.id)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(feed.title).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    if let snapshot {
                        Text(L10n.format("Рецептов: %d · обновлено %@", snapshot.recipes.count,
                                         snapshot.updatedAt.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: L10n.languageCode)))))
                            .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    } else {
                        Text(L10n.text("На английском · не подключён")).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 8)
                if library.phase(feed.id) == .loading {
                    ProgressView().tint(Palette.sage)
                } else {
                    Toggle(feed.title, isOn: Binding(
                        get: { snapshot != nil },
                        set: { enabled in
                            if enabled { Task { await library.connect(feed) } } else { onDisconnect() }
                        }
                    ))
                    .labelsHidden().tint(Palette.sage)
                }
            }
            if case .failed(let message) = library.phase(feed.id) {
                Text(message).font(.system(size: 13)).foregroundStyle(Palette.terracotta)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                Link(L10n.text("Открыть сайт"), destination: feed.site)
                if let license = feed.licenseURL { Link(L10n.text("Общественное достояние"), destination: license) }
            }
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.sage)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

private struct FeedRecipeRow: View {
    let entry: (feed: RecipeFeed, recipe: FeedRecipe)
    let title: String

    var body: some View {
        HStack(spacing: 13) {
            FeedImage(url: entry.recipe.image, maxPixels: 240)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                Text(FeedRecipeView.facts(entry.recipe, site: entry.feed.title))
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.sage)
        }
        .padding(12)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
}

struct FeedRecipeView: View {
    @EnvironmentObject private var store: LadStore
    let feed: RecipeFeed
    let recipe: FeedRecipe
    @ObservedObject var translator: FeedTranslator
    @State private var editing: PersonalDish?
    @State private var planning: PersonalDish?

    private var address: String { (recipe.link ?? feed.site).absoluteString }
    private var saved: PersonalDish? { store.personalCookbook.visibleDishes.last { $0.source?.url == address } }

    static func facts(_ recipe: FeedRecipe, site: String) -> String {
        [recipe.minutes.map { L10n.format("%d мин", $0) }, recipe.servings.map { L10n.format("Порций · %d", $0) }, site]
            .compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if recipe.image != nil {
                    FeedImage(url: recipe.image, maxPixels: 1080)
                        .frame(height: 230).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(translator.text(recipe.title))
                        .font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    Text(Self.facts(recipe, site: feed.title)).font(.system(size: 13)).foregroundStyle(Palette.muted)
                }
                FeedTranslationToggle(translator: translator)
                if !recipe.intro.isEmpty {
                    Text(translator.text(recipe.intro)).font(.system(size: 15)).foregroundStyle(Palette.ink)
                        .modifier(SourceDirection(sample: translator.text(recipe.intro)))
                }
                if recipe.isComplete {
                    SectionHeading(title: "Ингредиенты")
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, line in
                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                Circle().fill(Palette.sage).frame(width: 5, height: 5).accessibilityHidden(true)
                                Text(translator.text(line)).font(.system(size: 15)).foregroundStyle(Palette.ink)
                            }
                        }
                    }
                    .modifier(SourceDirection(sample: translator.text(recipe.ingredients[0])))
                    SectionHeading(title: "Приготовление")
                    VStack(alignment: .leading, spacing: 13) {
                        ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 11) {
                                Text("\(index + 1)").font(.system(size: 15, weight: .semibold, design: .serif))
                                    .foregroundStyle(Palette.terracotta).frame(minWidth: 18, alignment: .leading)
                                Text(translator.text(step)).font(.system(size: 15)).foregroundStyle(Palette.ink)
                            }
                        }
                    }
                    .modifier(SourceDirection(sample: translator.text(recipe.steps[0])))
                } else {
                    Text(L10n.text("В ленте нет полного состава этого рецепта. Откройте его на сайте, а к себе можно сохранить название и ссылку и дописать состав вручную."))
                        .font(.system(size: 14)).foregroundStyle(Palette.muted)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.format("Источник: %@. Права: %@.", feed.title, feed.license))
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    Link(L10n.text("Открыть рецепт на сайте"), destination: recipe.link ?? feed.site)
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 21).padding(.top, 12).padding(.bottom, 24)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { actions }
        .onAppear { translator.details = [recipe.intro] + recipe.ingredients + recipe.steps }
        .modifier(FeedTranslation(translator: translator))
        .sheet(item: $editing) { PersonalDishEditor(dish: $0, originalLines: recipe.ingredients.map(translator.text)) }
        .sheet(item: $planning) { PersonalDishPlanSheet(dish: $0) }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if let saved {
                Label(L10n.text("Сохранено в «Мои блюда»"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage)
                Button { planning = saved } label: { primary("Добавить в меню", icon: "calendar.badge.plus") }
            } else {
                Button { editing = draft } label: { primary("Сохранить к себе", icon: "plus") }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 21).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Palette.canvas)
    }

    private func primary(_ title: String, icon: String) -> some View {
        Label(L10n.text(title), systemImage: icon)
            .font(.system(size: 16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(Palette.sage, in: RoundedRectangle(cornerRadius: 16))
    }

    private var draft: PersonalDish {
        var dish = recipe.personalDish(from: feed)
        dish.name = String(translator.text(recipe.title).prefix(120))
        dish.steps = recipe.steps.map(translator.text)
        return dish
    }
}

/// Recipe text keeps the reading direction of its own language: English stays left to
/// right in the Hebrew app, and a Hebrew feed stays right to left in the others.
private struct SourceDirection: ViewModifier {
    let sample: String
    func body(content: Content) -> some View {
        let isRightToLeft = sample.unicodeScalars.first { $0.properties.isAlphabetic }.map { (0x0590...0x08FF).contains($0.value) } ?? false
        content.frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
    }
}

struct CustomFeedSheet: View {
    @ObservedObject private var library = RecipeFeedLibrary.shared
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var allowed = false
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://site.com/feed.xml", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                } header: {
                    Text(L10n.text("Ссылка на ленту RSS или Atom"))
                } footer: {
                    Text(L10n.text("Многие кулинарные сайты публикуют ленту по адресу /feed. Подходят только ссылки https."))
                }
                Section {
                    Toggle(L10n.text("Сайт разрешает читать свою ленту в приложениях"), isOn: $allowed).tint(Palette.sage)
                } footer: {
                    Text(L10n.text("Проверьте правила сайта. Рецепты остаются на вашем iPhone, права на них принадлежат авторам."))
                }
                if let message { Text(message).font(.footnote).foregroundStyle(Palette.terracotta) }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle(L10n.text("Своя лента"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else {
                        Button(L10n.text("Подключить"), action: connect)
                            .disabled(!allowed || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private func connect() {
        guard let feed = RecipeFeed.custom(link: link) else {
            message = L10n.text("Нужна полная ссылка, которая начинается с https.")
            return
        }
        busy = true
        Task {
            let connected = await library.connect(feed)
            busy = false
            if connected { dismiss() }
            else if case .failed(let text) = library.phase(feed.id) { message = text }
        }
    }
}

// MARK: - Pictures

/// Downsampled picture from a connected site. Recipes without one get a quiet placeholder.
struct FeedImage: View {
    let url: URL?
    let maxPixels: Int
    @State private var image: UIImage?
    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                Palette.paleSage
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "fork.knife").font(.system(size: 19)).foregroundStyle(Palette.sage.opacity(0.6))
                }
            }
            .frame(width: bounds.size.width, height: bounds.size.height).clipped()
        }
        .accessibilityHidden(true)
        .task(id: url) {
            image = nil
            guard let url else { return }
            let key = "\(url.absoluteString)|\(maxPixels)" as NSString
            if let ready = Self.cache.object(forKey: key) { image = ready; return }
            guard let data = try? await RecipeFeedLibrary.fetch(url), !Task.isCancelled,
                  let picture = await Self.downsample(data, maxPixels: maxPixels) else { return }
            Self.cache.setObject(picture, forKey: key)
            if !Task.isCancelled { image = picture }
        }
    }

    private static func downsample(_ data: Data, maxPixels: Int) async -> UIImage? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixels
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: image)
        }.value
    }
}

// MARK: - Translation

/// Apple's on-device translation from English to the app language. Offered only when
/// iPhone supports the pair; the text of a recipe is never sent to our servers.
@MainActor
final class FeedTranslator: ObservableObject {
    @Published private(set) var isSupported = false
    @Published private(set) var failed = false
    @Published private(set) var isWorking = false
    @Published private var translations: [String: String] = [:]
    @Published var configuration: TranslationSession.Configuration?
    @Published var isOn = false { didSet { failed = false; restart() } }
    var titles: [String] = [] { didSet { restart() } }
    var details: [String] = [] { didSet { restart() } }

    func text(_ source: String) -> String { isOn ? translations[source] ?? source : source }

    func checkSupport() async {
        let target = Locale.Language(identifier: L10n.languageCode)
        guard L10n.languageCode != "en" else { return }
        isSupported = await LanguageAvailability().status(from: Locale.Language(identifier: "en"), to: target) != .unsupported
    }

    private var pending: [String] {
        var seen = Set<String>()
        return (details + titles).filter { !$0.isEmpty && translations[$0] == nil && seen.insert($0).inserted }
    }

    private func restart() {
        guard isOn, !pending.isEmpty else { return }
        if configuration == nil {
            configuration = .init(source: Locale.Language(identifier: "en"), target: Locale.Language(identifier: L10n.languageCode))
        } else { configuration?.invalidate() }
    }

    func run(_ session: TranslationSession) async {
        guard isOn else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            while isOn, case let batch = Array(pending.prefix(60)), !batch.isEmpty {
                let answers = try await session.translations(from: batch.map { .init(sourceText: $0) })
                for answer in answers { translations[answer.sourceText] = answer.targetText }
                // A line the system returned nothing for must not be asked again forever.
                for line in batch where translations[line] == nil { translations[line] = line }
            }
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }
}

private struct FeedTranslation: ViewModifier {
    @ObservedObject var translator: FeedTranslator

    func body(content: Content) -> some View {
        content
            .task { await translator.checkSupport() }
            .translationTask(translator.configuration) { session in await translator.run(session) }
    }
}

private struct FeedTranslationToggle: View {
    @ObservedObject var translator: FeedTranslator

    var body: some View {
        if translator.isSupported {
            VStack(alignment: .leading, spacing: 5) {
                Toggle(isOn: $translator.isOn) {
                    HStack(spacing: 8) {
                        Label(L10n.text("Перевести средствами iPhone"), systemImage: "translate")
                        if translator.isWorking { ProgressView().controlSize(.small) }
                    }
                }
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.ink).tint(Palette.sage)
                if translator.failed {
                    Text(L10n.text("Перевод сейчас недоступен. Рецепт показан на английском."))
                        .font(.system(size: 12)).foregroundStyle(Palette.terracotta)
                }
            }
            .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 15))
        }
    }
}
