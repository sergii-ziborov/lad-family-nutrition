import XCTest
@testable import Lad

@MainActor final class CookingTimersTests: XCTestCase {
    func testTimerTakesTheShorterEndOfTheStepTime() {
        XCTAssertEqual(StepAction.Duration(value: "5–6", unit: .minutes).timerSeconds, 300)
        XCTAssertEqual(StepAction.Duration(value: "1,5–2", unit: .hours).timerSeconds, 5400)
        XCTAssertEqual(StepAction.Duration(value: "30", unit: .seconds).timerSeconds, 30)
        XCTAssertNil(StepAction.Duration(value: "несколько", unit: .minutes).timerSeconds)
        XCTAssertNil(StepAction.Duration(value: "24", unit: .hours).timerSeconds, "overnight soaking is not a kitchen timer")
    }

    func testTimerCountsDownAddsAMinuteAndStops() {
        let timers = CookingTimers.shared
        timers.start(id: "test|0|0|0", recipeID: "test", step: 0, title: "Тушите", seconds: 120)
        defer { timers.stop("test|0|0|0") }
        let item = timers.item("test|0|0|0")!
        XCTAssertEqual(timers.remaining(item), 120, accuracy: 1)
        timers.addMinute("test|0|0|0")
        XCTAssertEqual(timers.remaining(timers.item("test|0|0|0")!), 180, accuracy: 1)
        timers.stop("test|0|0|0")
        XCTAssertNil(timers.item("test|0|0|0"))
    }

    func testClockText() {
        XCTAssertEqual(TimerText.clock(65), "1:05")
        XCTAssertEqual(TimerText.clock(5400), "1:30:00")
    }
}
