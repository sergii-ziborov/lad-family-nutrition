import XCTest
@testable import Lad

final class ContentPacksTests: XCTestCase {
    func testPackFileReadsEntriesByName() throws {
        let first = Data("hello".utf8), second = Data([0, 1, 2, 3])
        let header = try JSONSerialization.data(withJSONObject: ["files": ["a": [0, first.count], "b": [first.count, second.count]]])
        var data = Data("LPK1".utf8)
        withUnsafeBytes(of: UInt32(header.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(header); data.append(first); data.append(second)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".lpk")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let pack = try XCTUnwrap(PackFile(url: url))
        XCTAssertEqual(pack.file("a"), first)
        XCTAssertEqual(pack.file("b"), second)
        XCTAssertNil(pack.file("c"))
    }

    /// Every cuisine published from packs/ converts in the app, has calories
    /// for each dish and a translation for every ingredient name.
    func testPublishedCuisinesConvertWithCaloriesAndTranslations() throws {
        let packs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("packs")
        let folders = try FileManager.default.contentsOfDirectory(atPath: packs.path).filter { !$0.hasPrefix(".") && !$0.hasSuffix(".md") }
        XCTAssertGreaterThanOrEqual(folders.count, 5)
        struct File: Decodable { let recipes: [PrivateRecipePayload]; let strings: [String: [String: String]] }
        for folder in folders {
            let data = try Data(contentsOf: packs.appendingPathComponent(folder).appendingPathComponent("recipes.json"))
            let file = try JSONDecoder().decode(File.self, from: data)
            XCTAssertFalse(file.recipes.isEmpty, folder)
            for payload in file.recipes {
                let recipe = try XCTUnwrap(payload.recipe(privateAccess: false, remoteImage: false), payload.id)
                XCTAssertEqual(recipe.energyEstimate?.unresolvedNames ?? [], [], recipe.id)
                XCTAssertNotNil(recipe.kcal, recipe.id)
                for ingredient in recipe.ingredients {
                    for language in ["en", "uk"] {
                        let bundle = Bundle(path: Bundle.main.path(forResource: language, ofType: "lproj") ?? "")
                        let known = bundle?.localizedString(forKey: ingredient.name, value: "\u{0}", table: nil) != "\u{0}"
                        XCTAssertTrue(known || file.strings[language]?[ingredient.name] != nil, "\(language): \(ingredient.name)")
                    }
                }
            }
        }
    }

    func testDamagedPackIsRejected() throws {
        var data = Data("LPK1".utf8)
        withUnsafeBytes(of: UInt32(500).littleEndian) { data.append(contentsOf: $0) }
        data.append(Data("{}".utf8))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".lpk")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertNil(PackFile(url: url))
    }

    func testStarterEditionOffersOnlyDishesWithPhotosInTheApp() throws {
        let full = try XCTUnwrap(CourseCatalogAccess.bundledFullCourses.first(where: \.isCombinedDefaultMenu))
        let starter = full.starterEdition()
        let starterIDs = Set(try XCTUnwrap(full.starterRecipeIDs))
        XCTAssertEqual(Set(starter.recipeIDs), starterIDs)
        XCTAssertEqual(starter.fullRecipeCount, full.recipeIDs.count)
        XCTAssertTrue(starter.isStarterEdition)
        XCTAssertFalse(full.isStarterEdition)
        XCTAssertTrue(CourseCatalogAccess.suggestionsAreValid(starter))
        XCTAssertFalse(starter.suggestedPairs?.isEmpty ?? true)
        XCTAssertTrue(Set(starter.breakfastRecipeIDs ?? []).isSubset(of: starterIDs))
        for pair in starter.suggestedPairs ?? [] {
            for id in [pair.lunchRecipeID] + (pair.dinnerRecipeID.map { [$0] } ?? []) + (pair.lunchExtraRecipeIDs ?? []) + (pair.dinnerExtraRecipeIDs ?? []) {
                XCTAssertTrue(starterIDs.contains(id), id)
            }
        }
    }

    func testWeekMenuWithoutThePackUsesStarterDishes() throws {
        ContentPacks.courseInstalledOverride = false
        defer { ContentPacks.courseInstalledOverride = true }
        XCTAssertTrue(try XCTUnwrap(CourseCatalogAccess.bundledCourses.first).isStarterEdition)
        let offered = Set(try XCTUnwrap(CourseCatalogAccess.bundledCourses.first).recipeIDs)
        for week in 0..<6 {
            for slot in DemoState.launchMenu(week: week, memberIDs: ["a"]) {
                XCTAssertTrue(offered.contains(slot.recipeID), slot.recipeID)
            }
        }
    }

    func testPackTranslationsFillGapsOnly() {
        PackStrings.replace(["en": ["Борщ тестовый": "Test borscht"]])
        defer { PackStrings.replace([:]) }
        XCTAssertEqual(PackStrings.lookup("Борщ тестовый", language: "en"), "Test borscht")
        XCTAssertNil(PackStrings.lookup("Борщ тестовый", language: "uk"))
    }
}
