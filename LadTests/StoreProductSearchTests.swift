import XCTest
@testable import Lad

final class StoreProductSearchTests: XCTestCase {
    func testLabelNumbersAreRead() {
        XCTAssertEqual(StoreProductSearch.leadingNumber("530.00ккал"), 530)
        XCTAssertEqual(StoreProductSearch.leadingNumber("5,8г"), 5.8)
        XCTAssertNil(StoreProductSearch.leadingNumber("—"))
        XCTAssertEqual(StoreProductSearch.number("12.5"), 12.5)
    }

    func testShufersalSizesBecomeGrams() {
        XCTAssertEqual(StoreProductSearch.grams(80, unit: "גרם"), 80)
        XCTAssertEqual(StoreProductSearch.grams(1.5, unit: "ליטר"), 1500)
        XCTAssertEqual(StoreProductSearch.grams(1, unit: "ק\"ג"), 1000)
        XCTAssertNil(StoreProductSearch.grams(3, unit: "יחידה"))
    }

    func testCommonSnackQueriesUseMarketLanguage() {
        XCTAssertEqual(StoreProductSearch.Term(query: "Чип")?.query(for: "IL"), "תפוציפס")
        XCTAssertEqual(StoreProductSearch.Term(query: "чипсы")?.query(for: "UA"), "чипси")
        XCTAssertEqual(StoreProductSearch.Term(query: "Шоколад")?.query(for: "IL"), "שוקולד")
        XCTAssertEqual(StoreProductSearch.Term(query: "йогурт")?.query(for: ""), "yogurt")
        XCTAssertNil(StoreProductSearch.Term(query: "Snickers"))
    }

    func testThumbnailURLsUseTheSiteAndPreserveValidBarcodes() {
        let url = StoreProductSearch.thumbnail(for: "04820015944023")
        XCTAssertEqual(url?.host, "46.225.60.104")
        XCTAssertEqual(url?.path, "/ladlekin/api/v1/product-thumbnails/04820015944023.webp")
        XCTAssertNil(StoreProductSearch.thumbnail(for: "../12345678"))
        XCTAssertNil(StoreProductSearch.thumbnail(for: "1234567a"))
    }

    func testNewCuisineIngredientsAndGroceryCategoriesHaveBundledPhotos() throws {
        let names = ["Дрожжи", "Кукурузная мука", "Сливочное масло", "Кинза", "Хмели-сунели", "Фасоль",
                     "Острый перец", "Баранина", "Сулугуни", "Тархун", "Щавель", "Гранат"]
        for name in names {
            let image = try XCTUnwrap(IngredientCatalog.photo(for: name), name)
            XCTAssertNotNil(DishPhotos.image(image, maxPixels: 100), name)
        }
        for category in ["chips", "chocolate", "yogurt"] {
            XCTAssertNotNil(DishPhotos.image("Store-" + category, maxPixels: 100))
        }
    }

    func testWholePackageIsOneServing() {
        let bar = StoreProduct(id: "x", title: "Snickers 50g", grams: 50, kcal100: 480, protein100: 8, fat100: 23, carbs100: 60, source: "Novus")
        var food = bar.diaryFood()
        XCTAssertEqual(food.kcal ?? 0, 240, accuracy: 0.01)
        XCTAssertEqual(food.nutrients["protein"]?.amount ?? 0, 4, accuracy: 0.01)
        XCTAssertEqual(food.actualWeightGrams, 50)
        XCTAssertTrue(food.isValid)
        food.setPackageWeight(25)
        XCTAssertEqual(food.servings, 0.5, accuracy: 0.001)
        XCTAssertEqual(food.kcal ?? 0, 120, accuracy: 0.01)
        let loose = StoreProduct(id: "y", title: "Орехи", kcal100: 600, source: "Novus").diaryFood()
        XCTAssertEqual(loose.kcal ?? 0, 600, accuracy: 0.01)
        XCTAssertTrue(loose.title.hasSuffix("100 г"))
        XCTAssertNil(StoreProduct(id: "z", title: "Без состава", grams: 30, source: "Shufersal").diaryFood().kcal)
    }
}
