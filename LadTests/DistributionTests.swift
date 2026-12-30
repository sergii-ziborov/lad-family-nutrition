import XCTest
@testable import Lad

final class DistributionTests: XCTestCase {
    func testMigratesOnlyKnownLadCatalogueOrigins() throws {
        let previous = "https://116.203.99.11"
        let current = "https://46.225.60.104"
        let defaults = UserDefaults.standard
        let keys = ["lad.catalogURL", "lad.privateCatalogURL"]
        let original = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, original) { defaults.set(value, forKey: key) }
        }
        for key in keys { defaults.removeObject(forKey: key) }
        XCTAssertEqual(CourseCatalogAccess.savedURL, current)
        XCTAssertNil(PrivateRecipeAccess.savedURL)
        for key in keys { defaults.set(previous, forKey: key) }
        XCTAssertEqual(CourseCatalogAccess.savedURL, current)
        XCTAssertEqual(PrivateRecipeAccess.savedURL, current)
        for key in keys { XCTAssertEqual(defaults.string(forKey: key), current) }
        try CourseCatalogAccess.saveURL(previous + "/")
        XCTAssertEqual(defaults.string(forKey: keys[0]), current)
        defaults.removeObject(forKey: keys[0])
        defaults.set(previous + ":443/sandbox/", forKey: keys[1])
        XCTAssertEqual(CourseCatalogAccess.savedURL, current + "/sandbox")
        XCTAssertEqual(PrivateRecipeAccess.savedURL, current + "/sandbox")
        for url in [previous + ".example.org", previous + ":8443", previous + "/custom",
                    previous + "@example.org", previous + "?q=1", "http://116.203.99.11",
                    "https://example.org", current, current + "/sandbox"] {
            for key in keys { defaults.set(url, forKey: key) }
            XCTAssertEqual(CourseCatalogAccess.savedURL, url)
            XCTAssertEqual(PrivateRecipeAccess.savedURL, url)
            for key in keys { XCTAssertEqual(defaults.string(forKey: key), url) }
        }
    }

    func testAppShipsWithoutInAppPurchaseOrAdvertisingConfiguration() {
        XCTAssertNil(Bundle.main.url(forResource: "Lad", withExtension: "storekit"))
        for key in ["GADApplicationIdentifier", "LadAdMobBannerID", "SKAdNetworkItems"] {
            XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: key))
        }
        XCTAssertFalse(Bundle.main.privateFrameworksURL.map {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("GoogleMobileAds.framework").path)
        } ?? false)
    }

    func testBundledCatalogueIncludesTheWholeCourse() throws {
        let catalogue = try CourseCatalogAccess.bundledCatalogue()
        let course = try XCTUnwrap(catalogue.courses.first(where: \.isCombinedDefaultMenu))
        XCTAssertEqual(course.recipeIDs.count, 199)
        XCTAssertTrue(Set(course.recipeIDs).isSubset(of: Set(catalogue.recipes.map(\.id))))
        XCTAssertFalse(course.recipeIDsWithoutBundledPhotos.isEmpty)
    }

    func testReleaseExcludesLegacyRecipeBodies() throws {
        guard ReleasePolicy.isStoreRelease else { throw XCTSkip("Run with the Release configuration") }
        XCTAssertNil(Bundle.main.url(forResource: "legacy-recipes", withExtension: "json"))
        XCTAssertEqual(Set(Recipe.all.map(\.id)), Set(Recipe.launchRecipes.map(\.id)))
    }
}
