import XCTest
@testable import Lad

final class CookingStepsTests: XCTestCase {
    private let browning = "Нарежьте говядину кубиками 2–3 см и обсушите бумажным полотенцем, лук — тонкими полукольцами. В кастрюле с толстым дном разогрейте растительное масло на сильном огне и обжарьте мясо 5–6 минут, переворачивая, пока со всех сторон не появится корочка. Добавьте лук, убавьте огонь до среднего и жарьте ещё 4 минуты, пока он не станет мягким."
    private let braising = "Влейте горячую воду, доведите до кипения и убавьте огонь до самого слабого. Накройте крышкой и томите 1,5–2 часа, помешивая каждые 30 минут; если соус опустился ниже мяса, подлейте немного кипятка. За 10 минут до конца посолите по вкусу; гуляш готов, когда кусок мяса легко разделяется вилкой."

    func testParagraphBecomesActionsWithHeatTimeAndReadiness() {
        let first = StepReader.actions(in: browning, language: "ru")
        XCTAssertEqual(first.map(\.kind), [.cut, .fry, .fry])
        XCTAssertEqual(first[1].heat, .high)
        XCTAssertEqual(first[1].durations, [StepAction.Duration(value: "5–6", unit: .minutes)])
        XCTAssertEqual(first[1].doneWhen, "Пока со всех сторон не появится корочка")
        XCTAssertFalse(first[1].text.contains("пока"))
        XCTAssertEqual(first[2].heat, .medium)
        XCTAssertEqual(first[2].durations.map(\.value), ["4"])

        let second = StepReader.actions(in: braising, language: "ru")
        XCTAssertEqual(second.map(\.kind), [.boil, .simmer, .tip, .season, .done])
        XCTAssertEqual(second[0].heat, .lowest)
        XCTAssertEqual(second[1].durations, [StepAction.Duration(value: "1,5–2", unit: .hours)])
        XCTAssertEqual(second[1].interval, StepAction.Duration(value: "30", unit: .minutes))
        XCTAssertTrue(second[3].durations.isEmpty, "«за 10 минут до конца» is a moment, not a duration")
        XCTAssertEqual(second[4].text, "Гуляш готов, когда кусок мяса легко разделяется вилкой")
    }

    func testEnglishAndUkrainianReadTheSameWay() {
        let english = StepReader.actions(in: "Heat the vegetable oil in a heavy-based pot over high heat and brown the meat for 5–6 minutes, turning, until crusty on all sides. Add the onion, lower the heat to medium and fry for 4 more minutes, until soft.", language: "en")
        XCTAssertEqual(english.map(\.kind), [.fry, .fry])
        XCTAssertEqual(english.map(\.heat), [.high, .medium])
        XCTAssertEqual(english[1].durations.map(\.value), ["4"])
        XCTAssertEqual(english[0].doneWhen, "Until crusty on all sides")

        let ukrainian = StepReader.actions(in: "Влийте гарячу воду, доведіть до кипіння й зменште вогонь до найслабшого. Накрийте кришкою і томіть 1,5–2 години, помішуючи кожні 30 хвилин; якщо соус опустився нижче за м’ясо, долийте трохи окропу.", language: "uk")
        XCTAssertEqual(ukrainian.map(\.kind), [.boil, .simmer, .tip])
        XCTAssertEqual(ukrainian[0].heat, .lowest)
        XCTAssertEqual(ukrainian[1].durations.first?.unit, .hours)
        XCTAssertEqual(ukrainian[1].interval?.value, "30")
    }

    func testWordsThatOnlyLookLikeCookingAreNotMisread() {
        XCTAssertNil(StepReader.heat(in: "Натрите сыр на средней тёрке", language: "ru"))
        XCTAssertTrue(StepReader.durations(in: "Разделите фарш на 4–6 частей", language: "ru").durations.isEmpty)
        XCTAssertEqual(StepReader.actions(in: "Переложите овощи в жаропрочную форму.", language: "ru").first?.kind, .other)
        let warming = StepReader.actions(in: "Включите духовку на 190 °C и, пока она греется, нарежьте овощи.", language: "ru")
        XCTAssertNil(warming.first?.doneWhen, "«пока она греется» describes no result to wait for")
        XCTAssertEqual(warming.first?.temperature, "190 °C")
    }

    func testHebrewUsesSystemPreferenceAndReadsCookingTimers() {
        XCTAssertEqual(L10n.systemLanguage(from: ["fr-FR", "he-IL", "en-US"]), "he")
        XCTAssertEqual(L10n.systemLanguage(from: ["uk-UA", "he-IL"]), "uk")
        XCTAssertEqual(L10n.translated("Дом", in: "he"), "בית")
        let actions = StepReader.actions(in: "חתכו את הגזר. אפו בתנור ב־180 מעלות במשך 20 דקות.", language: "he")
        XCTAssertEqual(actions.map(\.kind), [.cut, .bake])
        XCTAssertEqual(actions.last?.temperature, "180 °C")
        XCTAssertEqual(actions.last?.durations, [StepAction.Duration(value: "20", unit: .minutes)])
    }

    func testProductsSitNextToTheActionThatUsesThem() {
        let actions = StepReader.actions(in: browning, language: "ru")
        XCTAssertEqual(StepReader.actionIndex(for: "Говядина", source: "Говядина", in: actions), 0)
        XCTAssertEqual(StepReader.actionIndex(for: "Растительное масло", source: "Растительное масло", in: actions), 1)
        let braise = StepReader.actions(in: braising, language: "ru")
        XCTAssertEqual(StepReader.actionIndex(for: "Вода", source: "Вода", in: braise), 0)
        XCTAssertEqual(StepReader.actionIndex(for: "Соль", source: "Соль", in: braise), 3)
        let english = StepReader.actions(in: "Cut the beef into 2–3 cm cubes. Slice the onion into thin half-rings.", language: "en")
        XCTAssertEqual(StepReader.actionIndex(for: "Onion", source: "Лук", in: english), 1)
    }

    func testUnmeasuredSaltIsShownOnTheStepThatSalts() {
        let original = UserDefaults.standard.string(forKey: L10n.languageKey)
        defer { UserDefaults.standard.set(original, forKey: L10n.languageKey) }
        UserDefaults.standard.set("ru", forKey: L10n.languageKey)
        let goulash = Recipe(id: "goulash", title: "Гуляш", caption: "", image: "", cuisine: "", minutes: 135,
                             kcal: nil, protein: nil, allergens: [], ingredients: [
                                Ingredient(name: "Говядина", amount: 300, unit: "г", category: "Рыба и мясо"),
                                Ingredient(name: "Вода", amount: 400, unit: "мл", category: "Напитки")
                             ], steps: [browning, braising])
        XCTAssertTrue(CookingGuide.tasteAmounts(recipe: goulash, index: 0).isEmpty)
        XCTAssertEqual(CookingGuide.tasteAmounts(recipe: goulash, index: 1).map(\.source), ["Соль"])
        XCTAssertEqual(CookingGuide.tasteAmounts(recipe: goulash, index: 1).first?.amount, "по вкусу")
    }

    /// Every course step in every language turns into readable actions.
    func testEveryCourseStepReadsAsActions() {
        let original = UserDefaults.standard.string(forKey: L10n.languageKey)
        defer { UserDefaults.standard.set(original, forKey: L10n.languageKey) }
        var problems: [String] = []
        for language in ["ru", "en", "uk"] {
            UserDefaults.standard.set(language, forKey: L10n.languageKey)
            for recipe in Recipe.launchRecipes {
                for index in recipe.steps.indices {
                    let actions = StepReader.actions(in: CookingGuide.stepText(recipe: recipe, index: index), language: language)
                    if actions.isEmpty { problems.append("\(language) \(recipe.id) #\(index + 1): no actions") }
                    for action in actions {
                        if StepReader.tokens(action.text).isEmpty { problems.append("\(language) \(recipe.id) #\(index + 1): «\(action.text)»") }
                        if let hours = action.durations.first(where: { $0.unit == .hours }),
                           let value = Double(hours.value.split(separator: "–").last.map(String.init)?.replacingOccurrences(of: ",", with: ".") ?? ""),
                           value > 12 {
                            problems.append("\(language) \(recipe.id) #\(index + 1): \(hours.value) h")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(problems.isEmpty, problems.prefix(20).joined(separator: "\n"))
    }
}
