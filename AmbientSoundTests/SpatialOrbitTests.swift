import XCTest
@testable import AmbientSound

final class SpatialOrbitTests: XCTestCase {
    private let step = 1.0 / 30
    private let period = 24.0
    private let depth: Float = 0.8

    /// The point of the effect is a *space*. Voices that started together
    /// would slide left and right as one block, which is a stereo wobble
    /// rather than anything spatial.
    func testVoicesStartInDifferentPlaces() {
        let pans = ["rain", "ocean", "fireplace"].map { id -> Float in
            var orbit = SpatialOrbit(id: id)
            return orbit.advance(seconds: step, period: period, depth: depth)
        }

        XCTAssertEqual(Set(pans).count, 3, "voices opened on top of each other")
    }

    /// And they must circle at *different* speeds, or they would hold their
    /// opening spread forever instead of drifting past each other.
    func testVoicesCircleAtDifferentSpeeds() {
        let rain = cycleSeconds(id: "rain")
        let ocean = cycleSeconds(id: "ocean")

        XCTAssertGreaterThan(abs(rain - ocean), 0.5)
        // Still recognisably the period the user asked for.
        for cycle in [rain, ocean] {
            XCTAssertEqual(cycle, period, accuracy: period * 0.25)
        }
    }

    /// Seeded from the id rather than a counter so a saved mix always spreads
    /// out the same way — `hashValue` is seeded per process and would
    /// re-scatter it on every launch.
    func testTheSameIdAlwaysStartsInTheSamePlace() {
        var first = SpatialOrbit(id: "rain")
        var second = SpatialOrbit(id: "rain")

        XCTAssertEqual(advance(&first, seconds: 5), advance(&second, seconds: 5))
    }

    /// A voice that only ever wandered a little either side of centre would
    /// not read as movement at all.
    func testSweepsTheFullWidthWithinACircle() {
        var orbit = SpatialOrbit(id: "rain")
        var pans: [Float] = []

        for _ in 0..<Int(period * 1.5 / step) {
            pans.append(orbit.advance(seconds: step, period: period, depth: depth))
        }

        XCTAssertGreaterThan(pans.max() ?? 0, depth * 0.99)
        XCTAssertLessThan(pans.min() ?? 0, -depth * 0.99)
    }

    func testNeverExceedsTheGivenDepth() {
        var orbit = SpatialOrbit(id: "fireplace")

        for _ in 0..<Int(600 / step) {
            let pan = orbit.advance(seconds: step, period: period, depth: depth)
            XCTAssertLessThanOrEqual(abs(pan), depth)
        }
    }

    /// The engine eases depth to zero to switch the effect off, so zero depth
    /// has to land exactly at centre — a residue would leave the mix tilted.
    func testZeroDepthCentresTheVoice() {
        var orbit = SpatialOrbit(id: "wind")

        XCTAssertEqual(orbit.advance(seconds: 7, period: period, depth: 0), 0)
    }

    /// Phase is carried rather than derived from the clock precisely so that
    /// dragging the period slider changes the speed and nothing else. Deriving
    /// the angle from absolute time would teleport the voice mid-drag.
    func testChangingThePeriodDoesNotJumpThePosition() {
        var orbit = SpatialOrbit(id: "rain")
        _ = advance(&orbit, seconds: 9)

        let before = orbit.advance(seconds: step, period: period, depth: depth)
        let after = orbit.advance(seconds: step, period: 8, depth: depth)

        XCTAssertEqual(before, after, accuracy: 0.05)
    }

    /// Seconds between upward zero crossings — one lap of this voice's circle.
    private func cycleSeconds(id: String) -> Double {
        var orbit = SpatialOrbit(id: id)
        var previous = orbit.advance(seconds: step, period: period, depth: depth)
        var crossings: [Int] = []

        for tick in 0..<Int(120 / step) {
            let pan = orbit.advance(seconds: step, period: period, depth: depth)
            if previous <= 0 && pan > 0 {
                crossings.append(tick)
            }
            previous = pan
        }

        XCTAssertGreaterThanOrEqual(crossings.count, 2, id)
        return Double(crossings[1] - crossings[0]) * step
    }

    private func advance(_ orbit: inout SpatialOrbit, seconds: Double) -> Float {
        var pan: Float = 0
        for _ in 0..<Int(seconds / step) {
            pan = orbit.advance(seconds: step, period: period, depth: depth)
        }
        return pan
    }
}
