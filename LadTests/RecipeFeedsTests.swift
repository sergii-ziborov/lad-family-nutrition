import XCTest
@testable import Lad

@MainActor
final class RecipeFeedsTests: XCTestCase {
    private let feed = RecipeFeed(id: "test", title: "Test Kitchen", feed: URL(string: "https://example.com/feed.xml")!,
                                  site: URL(string: "https://example.com/")!, license: "CC0")

    private func rss(_ body: String, title: String = "Onion &amp; Egg Soup") -> Data {
        Data("""
        <?xml version="1.0" encoding="utf-8"?><rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel>
        <title>Test Kitchen</title><link>https://example.com/</link>
        <item><title>\(title)</title><link>https://example.com/soup/</link><guid>https://example.com/soup/</guid>
        <description><![CDATA[\(body)]]></description></item></channel></rss>
        """.utf8)
    }

    func testReadsRecipeSectionsTimeAndServings() throws {
        let parsed = try RecipeFeedParser.parse(rss("""
        <p>A quick soup.</p><script>alert(1)</script><img alt="x" src="/pix/soup.webp">
        <ul><li>⏲️ Prep time: 20 min</li><li>🍳 Cook time: 1 h 15 min</li><li>🍽️ Servings: 6</li></ul>
        <h2 id="ingredients">Ingredients</h2><h3>For the preparation</h3><ul><li>2 onions</li><li>&frac12; cup <em>flour</em></li></ul>
        <h2 id="directions">Directions</h2><p>For the soup:</p><ol><li>Fry the onions.</li><li>Add flour &amp; stir.</li></ol>
        <h2>Notes</h2><ul><li>Keeps well.</li></ul>
        """))
        XCTAssertEqual(parsed.title, "Test Kitchen")
        let recipe = try XCTUnwrap(parsed.recipes.first)
        XCTAssertEqual(recipe.title, "Onion & Egg Soup")
        XCTAssertEqual(recipe.intro, "A quick soup.")
        XCTAssertEqual(recipe.image?.absoluteString, "https://example.com/pix/soup.webp")
        XCTAssertEqual(recipe.minutes, 95)
        XCTAssertEqual(recipe.servings, 6)
        XCTAssertEqual(recipe.ingredients, ["2 onions", "½ cup flour"])
        XCTAssertEqual(recipe.steps, ["For the soup: Fry the onions.", "Add flour & stir."])
        XCTAssertTrue(recipe.isComplete)
    }

    func testReadsAtomAndKeepsIncompleteEntriesHonest() throws {
        let atom = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Blog</title><entry><title>Soup</title><id>tag:1</id>
        <link rel="alternate" href="https://example.com/a"/><summary>Only a teaser.</summary></entry></feed>
        """.utf8)
        let recipe = try XCTUnwrap(RecipeFeedParser.parse(atom).recipes.first)
        XCTAssertEqual(recipe.link?.absoluteString, "https://example.com/a")
        XCTAssertFalse(recipe.isComplete)
        XCTAssertFalse(recipe.personalDish(from: feed).isValid, "A dish without ingredients must be completed by the user")
    }

    func testRefusesPagesEntitiesAndInsecurePictures() throws {
        XCTAssertThrowsError(try RecipeFeedParser.parse(Data("<html><body>Hello</body></html>".utf8)))
        XCTAssertThrowsError(try RecipeFeedParser.parse(Data("not xml".utf8)))
        XCTAssertThrowsError(try RecipeFeedParser.parse(Data("<!DOCTYPE r [<!ENTITY a \"b\">]><rss><channel></channel></rss>".utf8)))
        let recipe = try XCTUnwrap(RecipeFeedParser.parse(rss("<img src=\"http://example.com/a.jpg\"><p>x</p>")).recipes.first)
        XCTAssertNil(recipe.image)
    }

    func testCustomLinkRules() {
        XCTAssertEqual(RecipeFeed.custom(link: " example.com/feed ")?.feed.absoluteString, "https://example.com/feed")
        for link in ["http://example.com/feed", "https://localhost/feed", "https://user:pass@example.com/feed", "https://printer.local/feed",
                     "https://192.168.1.1/feed", "ftp://example.com", "", "feed"] {
            XCTAssertNil(RecipeFeed.custom(link: link), link)
        }
    }

    func testIngredientLines() {
        let cases: [(String, String, Double?, String)] = [
            ("1 1/2 cups all-purpose flour, sifted", "Мука", 188, "г"),
            ("1-1/2 cups milk", "Молоко", 360, "мл"),
            ("2 tbsp olive oil, plus more for the pan", "Оливковое масло", 2, "ст. л."),
            ("1 lb chicken breasts", "Куриное филе", 454, "г"),
            ("1 whole chicken about 1.2kg (divide into 4)", "Курица", 1200, "г"),
            ("2 x 400 g cans tomatoes", "Томаты", 800, "г"),
            ("6 cloves garlic", "Чеснок", 18, "г"),
            ("4 garlic cloves, minced", "Чеснок", 12, "г"),
            ("3 large eggs", "Яйцо", 3, "шт."),
            ("2-3 potatoes", "Картофель", 2, "шт."),
            ("1 cup (250 g) sour cream", "Сметана", 250, "г"),
            ("1 stick butter", "Сливочное масло", 113, "г"),
            ("1 stick cinnamon", "Корица", nil, "г"),
            ("Salt to taste", "Соль", nil, "г"),
            ("a pinch of salt", "Соль", nil, "г"),
            ("1 can tomatoes", "Томаты", nil, "г"),
            ("½ tsp ground black pepper", "Чёрный перец", 0.5, "ч. л."),
            ("250ml coconut milk", "Кокосовое молоко", 250, "мл"),
            ("1 cup quinoa", "Quinoa", 240, "мл"),
            ("~50 g cleaned chicory leaves. You should pick young and tender ones.", "Cleaned chicory leaves", 50, "г"),
            ("2 tbsp. olive oil", "Оливковое масло", 2, "ст. л."),
            ("~30 g fresh tomato", "Томаты", 30, "г")
        ]
        for (line, name, amount, unit) in cases {
            let result = FeedIngredient.parse(line)
            XCTAssertEqual(result.name, name, line)
            XCTAssertEqual(result.amount, amount, line)
            XCTAssertEqual(result.unit, unit, line)
        }
    }

    func testDangerousLookalikesAreNotMappedToPlainFood() {
        // A wrong match would hide an allergen or give a false price.
        for line in ["1 cup almond milk", "2 tbsp peanut sauce", "100 g cashew butter", "1 cup rice milk", "200 g vegan cheese"] {
            let name = FeedIngredient.parse(line).name
            XCTAssertFalse(["Молоко", "Сливочное масло", "Сыр", "Рис"].contains(name), "\(line) → \(name)")
        }
    }

    func testSavedDishKeepsItsSourceAndStaysOutOfAutomaticMenus() throws {
        let recipe = try XCTUnwrap(RecipeFeedParser.parse(rss("""
        <h2>Ingredients</h2><ul><li>500 g potatoes</li><li>2 onions</li></ul><h2>Directions</h2><ol><li>Boil.</li></ol>
        """)).recipes.first)
        let dish = recipe.personalDish(from: feed)
        XCTAssertTrue(dish.isValid)
        XCTAssertTrue(dish.isManualOnly)
        XCTAssertEqual(dish.recipe.source?.site, "Test Kitchen")
        XCTAssertEqual(dish.recipe.source?.link?.absoluteString, "https://example.com/soup/")
        let copy = try JSONDecoder().decode(PersonalDish.self, from: JSONEncoder().encode(dish))
        XCTAssertEqual(copy, dish)
    }

    func testNothingIsDownloadedUntilAFeedIsConnected() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let requests = Counter()
        let body = rss("<h2>Ingredients</h2><ul><li>1 egg</li></ul><h2>Directions</h2><ol><li>Boil the egg for ten minutes.</li></ol>")
        let library = RecipeFeedLibrary(folder: folder) { _ in await requests.add(); return body }
        await library.refreshStale()
        await library.refreshAll()
        let quiet = await requests.value
        XCTAssertEqual(quiet, 0)
        XCTAssertTrue(library.recipes.isEmpty)

        let connected = await library.connect(feed)
        XCTAssertTrue(connected)
        XCTAssertEqual(library.recipes.count, 1)
        let reopened = RecipeFeedLibrary(folder: folder) { _ in throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(reopened.recipes.first?.recipe.title, "Onion & Egg Soup", "Recipes stay available offline")
        let refreshed = await reopened.connect(feed)
        XCTAssertFalse(refreshed)
        XCTAssertEqual(reopened.recipes.count, 1, "A failed refresh keeps the saved copy")
        reopened.disconnect(feed.id)
        XCTAssertTrue(RecipeFeedLibrary(folder: folder) { _ in body }.recipes.isEmpty)
    }

    private actor Counter {
        private(set) var value = 0
        func add() { value += 1 }
    }
}
