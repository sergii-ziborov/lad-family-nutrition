import SwiftUI

private struct OpenCatalogueTabKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openCatalogueTab: () -> Void {
        get { self[OpenCatalogueTabKey.self] }
        set { self[OpenCatalogueTabKey.self] = newValue }
    }
}

@main struct LadApp: App {
    @StateObject private var store = LadStore()
    @StateObject private var profileSetup = ProfileSetupSession()
    @StateObject private var personalProgress = PersonalProgressStore()
    @StateObject private var accessLock = AppAccessLock()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(L10n.languageKey) private var language = "system"
    @AppStorage(FestiveSeason.modeKey) private var festiveMode = FestiveSeason.automatic
    #if DEBUG
    @State private var showsSplash = !ProcessInfo.processInfo.arguments.contains("--screenshots")
    #else
    @State private var showsSplash = true
    #endif
    @State private var phoneInvite: FamilyPhoneInvite?
    @State private var inviteFailed = false
    @State private var pendingInvitation: URL?
    @State private var foregroundVisitOwner: String?
    @State private var loadedCatalogue = false
    private var isContentActive: Bool { scenePhase == .active && !accessLock.coversContent(phase: scenePhase) }

    var body: some Scene {
        WindowGroup {
            Group {
                if accessLock.coversContent(phase: scenePhase) {
                    AppLockedView(isActive: scenePhase == .active)
                } else { appContent }
            }
            .onOpenURL { url in
                guard url.isFileURL, url.pathExtension.lowercased() == FamilyPhoneInvite.fileExtension else { return }
                if isContentActive { openInvitation(url) }
                else { pendingInvitation = url }
            }
            .environmentObject(store)
            .environmentObject(profileSetup)
            .environmentObject(personalProgress)
            .environmentObject(accessLock)
            .environment(\.locale, Locale(identifier: language == "system" ? L10n.languageCode : language))
            .environment(\.layoutDirection, L10n.languageCode == "he" ? .rightToLeft : .leftToRight)
            .environment(\.festive, FestiveSeason.isOn(festiveMode, date: store.now))
            .tint(Palette.sage)
            .preferredColorScheme(.light)
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    accessLock.enteredBackground()
                    foregroundVisitOwner = nil
                }
            }
            .onChange(of: isContentActive, initial: true) { _, active in
                guard active else { return }
                recordForegroundVisit()
                if store.state.requiresProfileSetup { profileSetup.retryRead() }
                else {
                    store.refreshClock(); store.personalServicesForeground()
                    Task { await store.refreshReferencePrices(announce: false) }
                }
                if let url = pendingInvitation {
                    pendingInvitation = nil
                    openInvitation(url)
                }
            }
            .onChange(of: store.state.phoneOwner?.id) { _, _ in recordForegroundVisit() }
            .task(id: isContentActive && !store.state.requiresProfileSetup) {
                guard isContentActive, !store.state.requiresProfileSetup, !loadedCatalogue else { return }
                profileSetup.clear()
                store.startPersonalServices()
                await store.refreshCourseCatalog()
                await store.installCoursePhotosIfNeeded()
                await store.refreshReferencePrices(announce: false)
                if !Task.isCancelled { loadedCatalogue = true }
            }
        }
    }

    private var appContent: some View {
        ZStack {
            if store.state.requiresProfileSetup { ProfileSetupView(openInvitation: openInvitation) }
            else { AppShell(openInvitation: openInvitation) }
            if showsSplash {
                LaunchSplash()
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
                    .task {
                        do { try await Task.sleep(nanoseconds: LaunchSplash.duration) }
                        catch { return }
                        withAnimation(.easeInOut(duration: 0.4)) { showsSplash = false }
                    }
            }
        }
        .sheet(item: $phoneInvite) { PhoneInvitationSheet(invite: $0) }
        .alert("Не удалось открыть приглашение", isPresented: $inviteFailed) { Button("Готово", role: .cancel) {} }
    }

    private func recordForegroundVisit() {
        #if DEBUG
        guard !ProcessInfo.processInfo.arguments.contains("--screenshots") else { return }
        #endif
        guard isContentActive, !store.state.requiresProfileSetup, !store.protectedStateReadFailed,
              let owner = store.state.phoneOwner, foregroundVisitOwner != owner.id else { return }
        if personalProgress.recordVisit(for: owner.id, now: .now, foodDays: store.progressFoodDays(for: owner.id)) {
            foregroundVisitOwner = owner.id
        }
    }

    private func openInvitation(_ url: URL) {
        do {
            let invite = try FamilyPhoneInvite.open(url)
            guard store.canAcceptPhoneInvitation(invite) else { inviteFailed = true; return }
            if store.state.requiresProfileSetup {
                guard !profileSetup.cannotRead else { inviteFailed = true; return }
                let member = store.existingProfile(for: invite) ?? .profileDraft(name: invite.memberName)
                profileSetup.begin(member, invitation: invite)
            } else { phoneInvite = invite }
        } catch { inviteFailed = true }
    }
}

struct AppShell: View {
    @EnvironmentObject var store: LadStore
    @State private var selected = 0
    let openInvitation: (URL) -> Void
    private var screenshotRecipe: Recipe? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--screenshot-recipe"), args.indices.contains(index + 1) {
            return store.allRecipes.first { $0.id == args[index + 1] }
        }
        #endif
        return nil
    }
    private var screenshotCourseID: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--screenshot-course"), args.indices.contains(index + 1) {
            return args[index + 1]
        }
        #endif
        return nil
    }
    private var screenshotMember: FamilyMember? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--screenshot-profile") { return store.state.members.first }
        if ProcessInfo.processInfo.arguments.contains("--screenshot-family-member") { return store.state.members.dropFirst().first }
        #endif
        return nil
    }
    private var screenshotsFamilyProfiles: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--screenshot-family-profiles")
        #else
        return false
        #endif
    }
    private var screenshotPage: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        for page in ["diary", "entry", "ready", "settings", "leftovers", "ingredient", "price-editor", "weight", "progress", "legal", "stats", "meal", "ready-mixes", "shake-idea", "breakfast-week", "feeds", "feed-recipe", "feed-save", "feed-custom", "new-year", "budget-sheet"] where args.contains("--screenshot-" + page) { return page }
        #endif
        return nil
    }
    @ViewBuilder private var feedScreenshotPage: some View {
        #if DEBUG
        FeedScreenshotPage(page: screenshotPage ?? "feeds")
        #endif
    }
    init(openInvitation: @escaping (URL) -> Void) {
        self.openInvitation = openInvitation
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--screenshot-tab"), args.indices.contains(index + 1),
           let tab = Int(args[index + 1]), (0...4).contains(tab) {
            _selected = State(initialValue: tab)
        }
        #endif
    }
    var body: some View {
        TabView(selection: $selected) {
            NavigationStack {
                if screenshotPage == "diary" { FoodDiaryReport() }
                else if screenshotPage == "entry", let entry = store.diary.first { DiaryEntryEditor(entry: entry) }
                else if screenshotPage == "ready", let recipe = Recipe.all.first(where: { $0.id == "pancakes" }) { ReadyDishSheet(recipe: recipe, portions: 3) }
                else if screenshotPage == "settings" { LanguageSettingsSheet() }
                else if screenshotPage == "leftovers" { PreparedFoodView() }
                else if screenshotPage == "ingredient" { IngredientDetailView(name: "Йогурт греческий") }
                else if screenshotPage == "price-editor" { IngredientPriceEditor(name: "Йогурт греческий") }
                else if screenshotPage == "weight" { BodyMeasurementsView() }
                else if screenshotPage == "progress", let owner = store.state.phoneOwner { PersonalProgressView(ownerID: owner.id) }
                else if screenshotPage == "legal" { LegalDocumentView(page: .privacy) }
                else if screenshotPage == "budget-sheet" { ShoppingBudgetSheet(replan: {}) }
                else if screenshotPage == "stats" { NutritionStatsView() }
                else if screenshotPage == "meal" { RecipeDetailView(recipe: store.recipe(store.slot(store.currentDay, 2)), slot: store.slot(store.currentDay, 2)) }
                else if let screenshotRecipe { RecipeDetailView(recipe: screenshotRecipe) }
                else { TodayView {
                    store.selectedDay = store.currentDay
                    selected = 1
                } }
            }.tabItem { Label("Сегодня", systemImage: "sun.max") }.tag(0)
            NavigationStack { WeekView() }.tabItem { Label("Меню", systemImage: "calendar") }.tag(1)
            NavigationStack {
                if screenshotPage == "ready-mixes" { ReadyMixesHubView() }
                else if screenshotPage == "shake-idea" { ShakeRecipeBuilderSheet(template: ShakeIdea.all[7].template, idea: ShakeIdea.all[7]) }
                else if screenshotPage == "new-year" { NewYearTableSheet() }
                else if screenshotPage == "breakfast-week" { BreakfastWeekSheet(shakes: Array(store.allRecipes.filter { $0.mealKinds.contains(0) }.prefix(3))) }
                else if screenshotPage?.hasPrefix("feed") == true { feedScreenshotPage }
                else if let screenshotCourseID { CourseDetailView(courseID: screenshotCourseID) }
                else { CatalogHubView() }
            }.tabItem { Label("Каталог", systemImage: "books.vertical") }.tag(2)
            NavigationStack { ShoppingView() }.tabItem { Label("Продукты", systemImage: "refrigerator") }.tag(3)
            NavigationStack {
                if screenshotsFamilyProfiles { FamilyProfilesView(openInvitation: openInvitation) }
                else if let screenshotMember { MemberEditor(member: screenshotMember) }
                else { FamilyView(openInvitation: openInvitation) }
            }.tabItem { Label("Дом", systemImage: "house") }.tag(4)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(Palette.canvas, for: .tabBar)
        .environment(\.openCatalogueTab) { selected = 2 }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { date in
            store.refreshClock(date)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            store.refreshClock()
        }
    }

}

#if DEBUG
/// Connects the first open collection for local screenshots only.
private struct FeedScreenshotPage: View {
    @ObservedObject private var library = RecipeFeedLibrary.shared
    @StateObject private var translator = FeedTranslator()
    let page: String
    var body: some View {
        Group {
            if page == "feed-custom" { CustomFeedSheet() }
            else if page != "feeds", let entry = library.recipes.first(where: { $0.recipe.image != nil && $0.recipe.ingredients.count > 5 && $0.recipe.isComplete }) {
                if page == "feed-save" { PersonalDishEditor(dish: entry.recipe.personalDish(from: entry.feed), originalLines: entry.recipe.ingredients) }
                else { FeedRecipeView(feed: entry.feed, recipe: entry.recipe, translator: translator) }
            } else { RecipeFeedsView() }
        }
        .task { for feed in RecipeFeed.builtIn where !library.isConnected(feed.id) { await library.connect(feed) } }
    }
}
#endif

struct MenuSourceEmptyState: View {
    @Environment(\.openCatalogueTab) private var openCatalogueTab

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: "books.vertical.circle")
                .font(.system(size: 36, weight: .ultraLight)).foregroundStyle(Palette.sage)
            Text("Меню пока пустое")
                .font(.system(size: 23, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
            Text("Выберите кухню или курс в каталоге. Пока ничего не выбрано, блюда не появятся ни в дне, ни в неделе.")
                .font(.system(size: 13)).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: openCatalogueTab) {
                Label("Выбрать меню в каталоге", systemImage: "arrow.right")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(14)
                    .foregroundStyle(.white)
                    .background(Palette.sage, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(21)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
    }
}

struct PageTitle: View {
    let eyebrow: String
    let title: String
    var body: some View {
        Text(L10n.text(title))
            .font(.system(size: 22, weight: .semibold, design: .serif))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionHeading: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L10n.text(title)).font(.system(size: 23, weight: .semibold, design: .serif))
                .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Palette.ink)
            Spacer(minLength: 6)
            if let trailing {
                Text(L10n.text(trailing)).font(.system(size: 12, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Palette.muted)
            }
        }
    }
}

struct PersonDots: View {
    let members: [FamilyMember]
    var size: CGFloat = 30
    var body: some View {
        HStack(spacing: -7) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                Text(member.initials).font(.system(size: size * 0.39, weight: .bold, design: .rounded))
                    .frame(width: size, height: size)
                    .background([Palette.paleSage, Palette.peach, Color(red: 0.87, green: 0.84, blue: 0.73)][index % 3], in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .foregroundStyle(Palette.ink)
                    .accessibilityLabel(member.name)
            }
        }
    }
}

struct DayPicker: View {
    @EnvironmentObject var store: LadStore
    var body: some View {
        GeometryReader { geometry in
            let cellWidth = max(0, (geometry.size.width - 30) / 7)
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { day in
                    Button { withAnimation(.easeInOut(duration: 0.2)) { store.selectedDay = day } } label: {
                        VStack(spacing: 9) {
                            Text(store.dayLabels[day]).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                            Text(store.dayNumber(day)).font(.system(size: 18, weight: .semibold, design: .rounded))
                            Circle().fill(day == store.selectedDay ? .white : (day == 0 ? Palette.terracotta : .clear)).frame(width: 4, height: 4)
                        }
                        .foregroundStyle(day == store.selectedDay ? .white : Palette.ink)
                        .frame(width: cellWidth, height: 76)
                        .background(day == store.selectedDay ? Palette.sage : .white, in: RoundedRectangle(cornerRadius: 17))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 76)
    }
}

struct TodayView: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.festive) private var festive
    let openWeek: () -> Void
    @State private var showBudget = false
    @State private var replanAfterBudget = false
    @State private var showPersonPicker = false
    @State private var showMealTimes = false
    @State private var showSupplements = false
    @State private var showLeftovers = false
    @State private var editingSlot: MealSlot?
    @State private var warning: String?
    @State private var confirmClearOutside = false
    @State private var newEntry: DiaryEntry?

    private var today: Date { Calendar.current.date(byAdding: .day, value: store.currentDay, to: store.state.startDate) ?? store.now }
    private var daySlots: [MealSlot] {
        store.mealKinds(on: store.currentDay, forMember: store.currentMember.id).map { store.slot(store.currentDay, $0) }
    }
    private var offMenuEntries: [DiaryEntry] {
        store.diary.filter { $0.memberID == store.currentMember.id && $0.planKey == nil &&
            Calendar.current.isDate($0.eatenAt, inSameDayAs: today) }
            .sorted { $0.eatenAt < $1.eatenAt }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                header.festiveGarland(festive)
                PlannerOverview(openWeek: openWeek, openBudget: { showBudget = true })
                if store.hasVisibleMenu {
                    let slots = daySlots
                    let nextID = slots.first { slot in
                        !store.isSkipped(slot) && !store.hasEaten(slot, member: store.currentMember) &&
                        !store.isPastWindow(slot) && !store.recipes(slot, for: store.currentMember.id).isEmpty
                    }?.id
                    ForEach(slots) { slot in
                        MealRow(slot: slot, featured: slot.id == nextID) { editingSlot = $0 }
                    }
                } else {
                    MenuSourceEmptyState()
                }
                SectionHeading(title: "Дневник")
                    .padding(.top, 6)
                DaySummaryCard(day: store.currentDay)
                Button {
                    newEntry = DiaryEntry(memberID: store.currentMember.id, memberName: store.currentMember.name,
                                          eatenAt: store.now, mealKind: 3, foods: [])
                } label: {
                    Label(L10n.text("Записать, что съел"), systemImage: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .foregroundStyle(Palette.sage)
                        .background(Palette.paleSage.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
                ForEach(offMenuEntries) { entry in
                    Button { newEntry = entry } label: { OffMenuEntryRow(entry: entry) }.buttonStyle(.plain)
                }
                WaterCard(day: store.currentDay, compact: true)
                if store.outsideFutureSlotCount > 0 {
                    Button { confirmClearOutside = true } label: {
                        Label(L10n.format("Убрать блюда вне курсов: %d", store.outsideFutureSlotCount), systemImage: "xmark.circle")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.terracotta)
                    }.buttonStyle(.plain)
                }
                NavigationLink { FoodDiaryReport(initialDate: today) } label: {
                    HStack {
                        Label(L10n.text("Весь дневник и отчёты"), systemImage: "book.closed")
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    }
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.sage)
                    .padding(.horizontal, 4).padding(.vertical, 8)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 21).padding(.top, festive ? 0 : 8).padding(.bottom, 24)
        }
        .festiveBackground(festive)
        .onAppear {
            store.maintainsDayMenu = true; store.scheduleDayMenuFill()
            #if DEBUG
            // Store screenshots: a day that has already started.
            if ProcessInfo.processInfo.arguments.contains("--screenshot-eaten"), let first = daySlots.first,
               !store.hasEaten(first, member: store.currentMember) {
                store.toggleEaten(first, member: store.currentMember)
                store.addWater(750, day: store.currentDay, memberID: store.currentMember.id)
            }
            #endif
        }
        .navigationDestination(isPresented: $showLeftovers) { PreparedFoodView() }
        .sheet(isPresented: $showBudget, onDismiss: {
            guard replanAfterBudget else { return }
            replanAfterBudget = false
            Task { await store.proposeBudgetReplan() }
        }) {
            ShoppingBudgetSheet { replanAfterBudget = true }
        }
        .sheet(isPresented: $showPersonPicker) { PersonPickerSheet() .presentationDetents([.medium]) }
        .sheet(isPresented: $showMealTimes) { MealTimesSheet() }
        .sheet(isPresented: $showSupplements) { SupplementLogSheet(memberID: store.currentMember.id) }
        .sheet(item: $newEntry) { DiaryEntryEditor(entry: $0) }
        .sheet(item: $store.replanPreview) { preview in ReplanPreviewSheet(preview: preview) }
        .sheet(item: $editingSlot) { slot in
            RecipeChooser(slot: slot) { recipe, allowDraft in
                warning = store.assign(recipe, to: slot, allowUnverifiedCourseDraft: allowDraft)
                if warning == nil { editingSlot = nil }
            }
        }
        .alert("Проверьте ограничения", isPresented: Binding(get: { warning != nil }, set: { if !$0 { warning = nil } })) {
            Button("Понятно", role: .cancel) { warning = nil }
        } message: { Text(warning ?? "") }
        .confirmationDialog("Очистить будущие блюда вне выбранных курсов?", isPresented: $confirmClearOutside) {
            Button("Очистить будущий план") { store.clearFutureDishesOutsideCourses() }
            Button("Отмена", role: .cancel) { }
        } message: {
            Text("Отмеченные съеденными блюда останутся в истории. Пустые приёмы можно заполнить после выбора курса и пересчёта меню.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.text("Сегодня"))
                    .font(.system(size: 30, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                Text(store.currentMember.name)
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.sage).lineLimit(1)
                Text(today.formatted(.dateTime.weekday(.wide).day().month(.wide)
                    .locale(Locale(identifier: L10n.languageCode))))
                    .font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            Menu {
                Button { showMealTimes = true } label: { Label(L10n.text("Время еды"), systemImage: "clock") }
                Button { showSupplements = true } label: { Label("Мои добавки", systemImage: "pills") }
                if store.state.phoneOwner?.id == store.currentMember.id {
                    NavigationLink {
                        PersonalProgressView(ownerID: store.currentMember.id)
                    } label: {
                        Label("Мой прогресс", systemImage: "chart.line.uptrend.xyaxis")
                    }
                }
                Button { showLeftovers = true } label: {
                    Label(L10n.format("Готовая еда и остатки: %d", store.preparedDishes.count), systemImage: "takeoutbag.and.cup.and.straw")
                }
            } label: {
                HeaderCircle(systemImage: "ellipsis")
            }.accessibilityLabel(L10n.text("Ещё"))
            NavigationLink { NutritionStatsView() } label: {
                HeaderCircle(systemImage: "chart.bar.xaxis")
            }.accessibilityLabel(L10n.text("Статистика"))
            Button { showPersonPicker = true } label: {
                Text(store.currentMember.initials).font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(Palette.sage).frame(width: 38, height: 38)
                    .background(Palette.paleSage, in: Circle())
            }.accessibilityLabel(L10n.text("Выбрать человека"))
        }
    }
}

/// The shared plan and weekly spending stay visible for every profile.
private struct PlannerOverview: View {
    @EnvironmentObject private var store: LadStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.festive) private var festive
    let openWeek: () -> Void
    let openBudget: () -> Void

    var body: some View {
        let projection = store.shoppingBudgetProjection
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 12) {
            if festive {
                Label(FestiveSeason.greeting(store.now), systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Garland.gold)
            }
            Button(action: openBudget) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Бюджет недели", systemImage: "wallet.bifold")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }.foregroundStyle(Palette.paleSage)
                    layout {
                        Text(projection.isIncomplete && projection.projected == 0
                             ? L10n.text("Для расчёта нужны цены")
                             : "≈ " + FoodCost.money(projection.projected, currency: projection.budget.currency))
                            .font(.system(.title, design: .serif, weight: .semibold))
                            .monospacedDigit().minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                            if let limit = projection.budget.weeklyLimit {
                                Text(L10n.format("Лимит · %@", FoodCost.money(limit, currency: projection.budget.currency)))
                            } else {
                                Text("Задать лимит")
                            }
                            Text(projection.isIncomplete ? L10n.text("Смета неполная") : L10n.text("Прогноз расходов"))
                                .foregroundStyle(Palette.paleSage)
                        }.font(.caption.weight(.medium))
                    }
                    if let limit = projection.budget.weeklyLimit, limit > 0 {
                        ProgressView(value: min(1, max(0, projection.projected / limit)))
                            .tint(projection.projected > limit ? Palette.peach : Palette.paleSage)
                            .accessibilityLabel(L10n.text("Прогноз расходов"))
                    }
                }.contentShape(Rectangle())
            }
            Divider().overlay(.white.opacity(0.28))
            layout {
                Button(action: openWeek) {
                    Label("Меню на неделю", systemImage: "calendar")
                }
                if store.state.phoneOwner?.id == store.currentMember.id {
                    Spacer(minLength: 0)
                    NavigationLink { BodyMeasurementsView() } label: {
                        Label("Мои замеры", systemImage: "ruler")
                    }
                }
            }.font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .padding(18).padding(.top, festive ? 8 : 0)
        .background(LinearGradient(colors: [Palette.ink, Palette.sage],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 23))
        .festiveCard(festive, cornerRadius: 23)
    }
}

private struct HeaderCircle: View {
    let systemImage: String
    var body: some View {
        Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.sage).frame(width: 38, height: 38)
            .background(Palette.paleSage, in: Circle())
    }
}

/// One glance at the day: how much is eaten against the person's guide.
struct DaySummaryCard: View {
    @EnvironmentObject var store: LadStore
    let day: Int
    private var member: FamilyMember { store.currentMember }
    private var date: Date { Calendar.current.date(byAdding: .day, value: day, to: store.state.startDate) ?? store.now }

    var body: some View {
        let entries = store.diary.filter { $0.memberID == member.id && Calendar.current.isDate($0.eatenAt, inSameDayAs: date) }
        let foods = entries.flatMap(\.foods)
        let eaten = foods.compactMap(\.kcal).reduce(0, +)
        let incomplete = foods.contains { $0.kcal == nil }
        let slots = store.mealKinds(on: day, forMember: member.id).map { store.slot(day, $0) }
        let planned = store.plannedDayEnergy(for: member, day: day)
        let target = NutrientNorms.energy(for: member)
        let guide = target ?? planned ?? 0
        let logged = slots.filter { store.hasEaten($0, member: member) }.count
        let share = guide > 0 ? min(1, eaten / guide) : 0
        NavigationLink { FoodDiaryReport(initialDate: date) } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Съедено сегодня")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                    if member.hidesEnergyNumbers || incomplete {
                        Text(L10n.format("Приёмов: %d из %d", logged, slots.count))
                            .font(.system(size: 24, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                    } else {
                        Text(L10n.format("%d ккал", Int(eaten.rounded())))
                            .font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink)
                            .contentTransition(.numericText())
                        if let target {
                            Text(L10n.format("Ориентир · ~%d ккал", Int(target.rounded())))
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                        if let planned {
                            Text(L10n.format("В меню · ~%d ккал", Int(planned.rounded())))
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                    }
                }
                Spacer(minLength: 8)
                ZStack {
                    Circle().stroke(Palette.paleSage, lineWidth: 7)
                    Circle().trim(from: 0, to: member.hidesEnergyNumbers || incomplete ? (slots.isEmpty ? 0 : Double(logged) / Double(slots.count)) : share)
                        .stroke(Palette.sage, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "fork.knife").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.sage)
                }
                .frame(width: 58, height: 58)
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: share)
            }
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.plain)
    }
}

/// Something eaten that was not on the menu.
struct OffMenuEntryRow: View {
    @EnvironmentObject var store: LadStore
    let entry: DiaryEntry
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Palette.sage)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.foods.map(\.displayTitle).joined(separator: ", "))
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text([entry.eatenAt.formatted(date: .omitted, time: .shortened),
                      store.currentMember.hidesEnergyNumbers ? nil : entry.kcal.map { L10n.format("~%d ккал", Int($0.rounded())) }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A planned meal as a diary line: photo, dish, one round button to log it.
/// Changing the plan (portion, another dish, drinks, skipping) is in «…».
struct MealRow: View {
    @EnvironmentObject var store: LadStore
    let slot: MealSlot
    var featured = false
    let onEdit: (MealSlot) -> Void
    @State private var diaryDraft: DiaryEntry?
    @State private var showDrinks = false

    private var canLog: Bool { slot.day <= store.currentDay }

    var body: some View {
        let dishes = store.recipes(slot, for: store.currentMember.id)
        let foodDishes = dishes.filter { !$0.isBeverage }
        let recipe = foodDishes.first ?? dishes.first ?? Recipe.unplanned
        let mealKcal = dishes.reduce(0.0) { $0 + ($1.effectiveKcal ?? 0) * store.portion(for: store.currentMember, recipe: $1, slot: slot) }
        let eaten = store.hasEaten(slot, member: store.currentMember)
        let skipped = store.isSkipped(slot)
        let hasMemberDish = !dishes.isEmpty && !recipe.isUnplanned && !recipe.isUnavailable
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 7) {
                    Text(store.kinds[slot.kind].uppercased()).font(.system(size: 10, weight: .bold)).tracking(1.3)
                        .foregroundStyle(eaten ? Palette.sage : Palette.terracotta)
                    if skipped {
                        Text(L10n.text("пропущен")).font(.caption2).foregroundStyle(Palette.muted)
                    } else {
                        HStack(spacing: 3) {
                            Image(systemName: "clock").accessibilityHidden(true)
                            Text(L10n.format("до %@", store.mealCutoffText(for: slot.kind))).monospacedDigit()
                        }.font(.caption2.weight(.medium)).foregroundStyle(Palette.muted)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                MealPlanMenu(slot: slot, onEdit: onEdit,
                             onPortion: { diaryDraft = store.diaryDraft(for: slot) },
                             onDrinks: { showDrinks = true })
            }
            HStack(alignment: .center, spacing: 12) {
                NavigationLink { RecipeDetailView(recipe: recipe, slot: slot) } label: {
                    HStack(spacing: 12) {
                        RecipePicture(recipe: recipe, thumbnail: true)
                            .frame(width: featured ? 82 : 58, height: featured ? 82 : 58).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(hasMemberDish || recipe.isUnavailable ? recipe.displayTitle : L10n.text("Нет блюда для этого профиля"))
                                .font(.system(featured ? .title3 : .headline, design: .serif, weight: .semibold))
                                .foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(subtitle(recipe: recipe, dishes: dishes, foodDishes: foodDishes, kcal: mealKcal))
                                .font(.system(size: 12)).foregroundStyle(Palette.muted)
                                .lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!hasMemberDish)
                    .accessibilityLabel(L10n.format("Открыть рецепт: %@", recipe.displayTitle))
                Button {
                    diaryDraft = store.diaryDraft(for: slot)
                } label: {
                    Image(systemName: eaten ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(eaten ? Palette.sage : Palette.line)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(!hasMemberDish || !canLog)
                .opacity(canLog ? 1 : 0.4)
                .accessibilityLabel(L10n.text(eaten ? "Изменить запись о съеденном" : "Отметить как съеденное"))
            }
            notes(recipe: recipe)
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            if featured { RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.sage.opacity(0.4), lineWidth: 1.5) }
        }
        .opacity(skipped ? 0.65 : 1)
        .sheet(item: $diaryDraft) { DiaryEntryEditor(entry: $0) }
        .sheet(isPresented: $showDrinks) { BeveragePicker(slot: slot) }
    }

    @ViewBuilder
    private func notes(recipe: Recipe) -> some View {
        let outside = !recipe.isUnplanned && !recipe.isManualOnly && store.isOutsideSelectedCourses(recipe.id, for: slot)
        let notice = store.mealCardNotice(for: slot)
        let cautions = recipe.isUnplanned ? [] : store.dietCautions(slot, recipe: recipe)
        if outside || notice != nil || !cautions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                DietCautionLines(cautions: cautions)
                if outside {
                    Label("Вне выбранных курсов", systemImage: "exclamationmark.circle")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.terracotta)
                }
                if let notice {
                    Label(notice, systemImage: "cart")
                        .font(.system(size: 12)).foregroundStyle(Palette.terracotta)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func subtitle(recipe: Recipe, dishes: [Recipe], foodDishes: [Recipe], kcal: Double) -> String {
        if recipe.isUnplanned || dishes.isEmpty { return L10n.text("Выберите курс и составьте меню") }
        if recipe.isUnavailable { return L10n.text("Подключите закрытый каталог") }
        var parts: [String] = []
        if let entry = store.diaryEntry(for: slot), entry.foods.compactMap(\.recipeID) != dishes.map(\.id) {
            return L10n.format("Съел: %@", entry.foods.map(\.displayTitle).joined(separator: ", "))
        }
        if dishes.allSatisfy({ $0.effectiveKcal != nil }) && !store.currentMember.hidesEnergyNumbers {
            parts.append(L10n.format("~%d ккал", Int(kcal.rounded())))
        }
        if let ml = recipe.liquidMillilitresPerServing, ml > 0 {
            let portion = store.portion(for: store.currentMember, recipe: recipe, slot: slot)
            parts.append(L10n.format("%d мл", Int((ml * portion).rounded())))
        } else if recipe.minutes > 0 {
            parts.append(L10n.format("%d мин", recipe.minutes))
        }
        if recipe.isFixedPortion { parts.append(L10n.text("фикс. порция")) }
        var line = parts.joined(separator: " · ")
        let extras = foodDishes.dropFirst().map { L10n.text($0.title) } +
            dishes.filter(\.isBeverage).map { L10n.text($0.title) }
        if !extras.isEmpty { line += (line.isEmpty ? "" : "\n") + "+ " + extras.joined(separator: ", ") }
        return line
    }
}

/// Everything that changes a planned meal, in one «…» menu.
struct MealPlanMenu: View {
    @EnvironmentObject var store: LadStore
    let slot: MealSlot
    let onEdit: (MealSlot) -> Void
    var onAdd: ((MealSlot) -> Void)? = nil
    let onPortion: () -> Void
    let onDrinks: () -> Void

    private var hasLoggedMeal: Bool { store.state.eatenIDs.contains { $0.hasPrefix("\(slot.id)-") } }
    private var canChange: Bool { slot.day >= store.currentDay && !hasLoggedMeal }

    var body: some View {
        let recipe = store.recipe(slot)
        let memberHasDish = !store.recipes(slot, for: store.currentMember.id).isEmpty
        let skipped = store.isSkipped(slot)
        Menu {
            if slot.day <= store.currentDay && memberHasDish && slot.memberIDs.contains(store.currentMember.id) {
                Button(action: onPortion) { Label(L10n.text("Порция или другое блюдо"), systemImage: "fork.knife") }
            }
            if canChange && !skipped {
                Button { onEdit(slot) } label: { Label(L10n.text("Заменить блюдо"), systemImage: "arrow.left.arrow.right") }
                if !recipe.isUnplanned {
                    Button { store.proposeNotToday(slot) } label: {
                        Label(L10n.text("Предложить другое"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    if let onAdd {
                        Button { onAdd(slot) } label: { Label(L10n.text("Добавить ещё блюдо"), systemImage: "plus") }
                    }
                }
            }
            if store.hasVisibleMenu && slot.hasAnyPlannedDish {
                Button(action: onDrinks) { Label(L10n.text("Напитки"), systemImage: "cup.and.saucer") }
            }
            if canChange && !slot.memberIDs.isEmpty {
                Divider()
                if skipped {
                    Button { store.toggleSkipped(slot) } label: { Label(L10n.text("Вернуть в план"), systemImage: "arrow.uturn.backward") }
                } else {
                    Button(role: .destructive) { store.toggleSkipped(slot) } label: {
                        Label(L10n.text("Пропустить приём"), systemImage: "forward.end")
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.muted).frame(width: 40, height: 26).contentShape(Rectangle())
        }
        .accessibilityLabel(L10n.format("Действия: %@", store.kinds[slot.kind]))
    }
}

/// Menu warnings in the shared terracotta style: product — names (reason).
struct DietCautionLines: View {
    let cautions: [DietCaution]
    var body: some View {
        ForEach(cautions) { caution in
            Label(caution.text, systemImage: "exclamationmark.triangle")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.terracotta)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct MealBeveragesView: View {
    @EnvironmentObject var store: LadStore
    let slot: MealSlot
    @State private var showPicker = false
    private var currentSlot: MealSlot { store.state.slots.first { $0.id == slot.id } ?? slot }
    private var names: String {
        let titles = currentSlot.selectedBeverageIDs.compactMap { id in
            CourseBeverages.all.first { $0.id == id }.map { L10n.text($0.title) }
        }
        return titles.joined(separator: ", ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { showPicker = true } label: {
                Label(names.isEmpty ? L10n.text("Напитки") : L10n.format("Напитки: %@", names), systemImage: "cup.and.saucer")
                    .fixedSize(horizontal: false, vertical: true)
            }.buttonStyle(.plain)
            if currentSlot.selectedBeverageIDs.contains("course-drink-red-wine") {
                Text(L10n.text("Алкоголь выбран вручную; при беременности его следует избегать. Проверьте индивидуальные противопоказания."))
                    .font(.system(size: 10)).foregroundStyle(Palette.terracotta)
            }
        }
        .sheet(isPresented: $showPicker) { BeveragePicker(slot: slot) }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("--screenshot-drinks"), slot.day == store.currentDay, slot.kind == 0 {
                showPicker = true
            }
        }
        #endif
    }
}

/// Drinks served with a meal; they also count towards the day's water.
struct BeveragePicker: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    let slot: MealSlot
    @State private var warning: String?
    private var currentSlot: MealSlot { store.state.slots.first { $0.id == slot.id } ?? slot }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(CourseBeverages.all) { drink in
                        Button { warning = store.toggleBeverage(drink.id, for: currentSlot) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: currentSlot.selectedBeverageIDs.contains(drink.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(Palette.sage)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.text(drink.title)).foregroundStyle(Palette.ink)
                                    Text(drink.ingredients.map { ingredient in
                                        "\(L10n.text(ingredient.name)) \((ingredient.amount ?? 0).formatted(.number.precision(.fractionLength(0...1)))) \(L10n.text(ingredient.unit))"
                                    }.joined(separator: ", "))
                                        .font(.caption).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                    }
                } footer: {
                    if currentSlot.selectedBeverageIDs.contains("course-drink-red-wine") {
                        Text(L10n.text("Алкоголь выбран вручную; при беременности его следует избегать. Проверьте индивидуальные противопоказания."))
                            .foregroundStyle(Palette.terracotta)
                    }
                }
                Button(L10n.text("Убрать все напитки")) { warning = store.setBeverages([], for: currentSlot) }
            }
            .font(.body)
            .navigationTitle(L10n.text("Напитки к приёму"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button(L10n.text("Готово")) { dismiss() }
            } }
            .alert(L10n.text("Проверьте ограничения"), isPresented: Binding(get: { warning != nil }, set: { if !$0 { warning = nil } })) {
                Button(L10n.text("Понятно"), role: .cancel) { warning = nil }
            } message: { Text(warning ?? "") }
        }
    }
}

struct MenuActionButton: View {
    enum Prominence { case primary, secondary, caution }
    let title: String
    let icon: String
    var prominence: Prominence = .secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionPillLabel(title: title, icon: icon, prominence: prominence)
        }.buttonStyle(.plain)
    }
}

/// The rounded pill used by meal actions, shared by buttons and menus.
struct ActionPillLabel: View {
    let title: String
    let icon: String
    var prominence: MenuActionButton.Prominence = .secondary
    var trailingIcon: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(L10n.text(title)).lineLimit(1).minimumScaleFactor(0.7)
            if let trailingIcon { Image(systemName: trailingIcon).font(.system(size: 9, weight: .bold)) }
        }
        .font(.system(size: 13, weight: .semibold))
        .frame(maxWidth: .infinity, minHeight: 38)
        .padding(.horizontal, 10)
        .foregroundStyle(prominence == .primary ? .white : prominence == .caution ? Palette.terracotta : Palette.sage)
        .background(prominence == .primary ? Palette.sage : prominence == .caution ? Palette.peach.opacity(0.45) : Palette.paleSage.opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// Two calm actions per meal: log the portion, or change the plan. Choosing a
/// dish, a new suggestion and skipping the meal sit together in one menu.
struct MealActions: View {
    @EnvironmentObject var store: LadStore
    let slot: MealSlot
    let onEdit: (MealSlot) -> Void
    let onPortion: () -> Void

    private var hasLoggedMeal: Bool { store.state.eatenIDs.contains { $0.hasPrefix("\(slot.id)-") } }
    private var canChange: Bool { slot.day >= store.currentDay && !hasLoggedMeal }
    private var portionDisabled: Bool { slot.day > store.currentDay || !slot.memberIDs.contains(store.currentMember.id) }

    var body: some View {
        HStack(spacing: 8) {
            MenuActionButton(title: "Порция / съел другое", icon: "fork.knife") { onPortion() }
                .disabled(portionDisabled)
                .opacity(portionDisabled ? 0.5 : 1)
            if canChange {
                if store.isSkipped(slot) {
                    MenuActionButton(title: "Вернуть в план", icon: "arrow.uturn.backward") { store.toggleSkipped(slot) }
                } else {
                    Menu {
                        Button { onEdit(slot) } label: { Label(L10n.text("Изменить блюдо"), systemImage: "square.and.pencil") }
                        if !store.recipe(slot).isUnplanned {
                            Button { store.proposeNotToday(slot) } label: {
                                Label(L10n.text("Предложить другое"), systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        if !slot.memberIDs.isEmpty {
                            Divider()
                            Button(role: .destructive) { store.toggleSkipped(slot) } label: {
                                Label(L10n.text("Пропустить приём"), systemImage: "forward.end")
                            }
                        }
                    } label: {
                        ActionPillLabel(title: "Заменить", icon: "arrow.left.arrow.right", trailingIcon: "chevron.down")
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct PersonPickerSheet: View {
    @EnvironmentObject var store: LadStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Чей день смотрим?").font(.system(size: 25, weight: .semibold, design: .serif)).foregroundStyle(Palette.ink).padding(.top, 20)
            ForEach(store.state.members) { member in
                Button {
                    store.state.selectedMemberID = member.id
                    dismiss()
                } label: {
                    HStack {
                        Text(member.initials).frame(width: 38, height: 38).background(Palette.paleSage, in: Circle())
                        VStack(alignment: .leading) {
                            Text(member.name).font(.system(size: 15, weight: .semibold))
                            Text(L10n.text(member.goal)).font(.system(size: 12)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        if member.id == store.state.selectedMemberID { Image(systemName: "checkmark").foregroundStyle(Palette.sage) }
                    }.foregroundStyle(Palette.ink).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(.plain)
            }
            Spacer()
        }.padding(21).frame(maxWidth: .infinity, alignment: .leading).background(Palette.canvas.ignoresSafeArea())
    }
}
