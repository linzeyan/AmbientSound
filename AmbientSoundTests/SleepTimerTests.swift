import XCTest
@testable import AmbientSound

/// endAt-based semantics: remaining() derives from the deadline (immune to
/// throttled ticks), fade fires before stop, cancel prevents both.
final class SleepTimerTests: XCTestCase {

    func testRemainingDerivesFromEndAtNotFromTicks() {
        var fakeNow = Date(timeIntervalSince1970: 1_000)
        let timer = SleepTimer(
            callbacks: .init(fadeOut: { _ in }, stopAll: {}),
            now: { fakeNow }
        )
        timer.start(totalSec: 30, fadeOutSec: 5)
        XCTAssertEqual(timer.remaining(), 30)

        // Time passes with no tick in between — e.g. app was backgrounded.
        fakeNow = fakeNow.addingTimeInterval(10)
        XCTAssertEqual(timer.remaining(), 20)

        fakeNow = fakeNow.addingTimeInterval(100)
        XCTAssertEqual(timer.remaining(), 0)
    }

    func testFadeOutFiresBeforeStopAll() {
        let fadeFired = expectation(description: "fadeOut")
        let stopFired = expectation(description: "stopAll")
        var fadeSeconds: TimeInterval?
        var fadeCameFirst = false

        let timer = SleepTimer(callbacks: .init(
            fadeOut: { seconds in
                fadeSeconds = seconds
                fadeFired.fulfill()
            },
            stopAll: {
                fadeCameFirst = fadeSeconds != nil
                stopFired.fulfill()
            }
        ))
        timer.start(totalSec: 0.3, fadeOutSec: 0.2)

        wait(for: [fadeFired, stopFired], timeout: 2, enforceOrder: true)
        XCTAssertEqual(fadeSeconds, 0.2)
        XCTAssertTrue(fadeCameFirst)
        XCTAssertFalse(timer.isRunning)
    }

    func testCancelPreventsCallbacks() {
        let timer = SleepTimer(callbacks: .init(
            fadeOut: { _ in XCTFail("fadeOut fired after cancel") },
            stopAll: { XCTFail("stopAll fired after cancel") }
        ))
        timer.start(totalSec: 0.2, fadeOutSec: 0.1)
        timer.cancel()
        XCTAssertFalse(timer.isRunning)
        XCTAssertEqual(timer.remaining(), 0)

        // Give the (cancelled) work items time to have fired if the cancel leaked.
        let quiet = expectation(description: "no callbacks")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { quiet.fulfill() }
        wait(for: [quiet], timeout: 2)
    }

    func testRestartSupersedesPreviousSchedule() {
        var stopCount = 0
        let stopped = expectation(description: "stopAll once")
        let timer = SleepTimer(callbacks: .init(
            fadeOut: { _ in },
            stopAll: {
                stopCount += 1
                stopped.fulfill()
            }
        ))
        timer.start(totalSec: 0.15, fadeOutSec: 0.05)
        timer.start(totalSec: 0.3, fadeOutSec: 0.05) // restart replaces schedule

        wait(for: [stopped], timeout: 2)
        XCTAssertEqual(stopCount, 1)
    }
}
