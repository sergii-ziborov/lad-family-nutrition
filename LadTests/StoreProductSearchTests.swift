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

    func testWholePackageIsOneServing() {
        let bar = StoreProduct(id: "x", title: "Snickers 50g", grams: 50, kcal100: 480, protein100: 8, fat100: 23, carbs100: 60, source: "Novus")
        let food = bar.diaryFood()
        XCTAssertEqual(food.kcal ?? 0, 240, accuracy: 0.01)
        XCTAssertEqual(food.nutrients["protein"]?.amount ?? 0, 4, accuracy: 0.01)
        XCTAssertEqual(food.actualWeightGrams, 50)
        XCTAssertTrue(food.isValid)
        let loose = StoreProduct(id: "y", title: "Орехи", kcal100: 600, source: "Novus").diaryFood()
        XCTAssertEqual(loose.kcal ?? 0, 600, accuracy: 0.01)
        XCTAssertTrue(loose.title.hasSuffix("100 г"))
        XCTAssertNil(StoreProduct(id: "z", title: "Без состава", grams: 30, source: "Shufersal").diaryFood().kcal)
    }
}
