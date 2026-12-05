import XCTest
@testable import Lad

final class DistributionTests: XCTestCase {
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
