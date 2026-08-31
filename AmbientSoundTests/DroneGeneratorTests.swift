import XCTest
@testable import AmbientSound

final class DroneGeneratorTests: XCTestCase {
    private let rate = 48_000.0

    /// Five partials summed can exceed full scale if the output gain is wrong,
    /// and the drone is meant to sit *under* other sounds in a mix.
    func testStaysWithinFullScale() {
        let (left, right) = render(seconds: 20)

        XCTAssertLessThanOrEqual((left + right).map(abs).max() ?? 0, 1.0)
    }

    func testProducesAudibleOutput() {
        let (left, _) = render(seconds: 5)

        XCTAssertGreaterThan(rms(left), 0.05)
    }

    /// The character of the pad is the beating between each detuned pair. If
    /// the two oscillators ever collapsed onto the same frequency the sound
    /// would still play — it would just go dead and static.
    func testAmplitudeBeatsOverTime() {
        let (left, _) = render(seconds: 30)

        let block = Int(rate / 2)
        var levels: [Float] = []
        var start = 0
        while start + block <= left.count {
            levels.append(rms(Array(left[start..<(start + block)])))
            start += block
        }
        let swing = (levels.max() ?? 0) / max(levels.min() ?? 1, 0.000_01)

        XCTAssertGreaterThan(swing, 1.15)
    }

    /// Both oscillators of every pair reach both ears, but weighted 0.6/0.4
    /// per side — identical channels would collapse the pad to a point.
    func testChannelsDiffer() {
        let (left, right) = render(seconds: 5)

        XCTAssertNotEqual(left, right)
    }

    /// The builtin card carries its own parameters, so the engine needs no
    /// special case for it — and a nil payload would fall through to the
    /// buffer path and render as white noise.
    func testBuiltinDroneCarriesItsParameters() {
        let builtin = SoundDef.byId(SoundDef.droneId)

        XCTAssertEqual(builtin?.type, .drone)
        XCTAssertEqual(builtin?.drone, CustomDrone.builtin)
        XCTAssertNil(builtin?.fileName)
    }

    /// Brightness re-balances the partials; it must not double as a volume
    /// control, or the slider would be unusable.
    func testBrightnessDoesNotChangeLoudness() {
        let dark = rms(render(CustomDrone(brightness: CustomDrone.brightnessRange.lowerBound),
                              seconds: 10))
        let bright = rms(render(CustomDrone(brightness: CustomDrone.brightnessRange.upperBound),
                                seconds: 10))

        XCTAssertEqual(dark, bright, accuracy: dark * 0.15)
    }

    /// Every reachable combination has to stay inside full scale, not just the
    /// default one — the gain is derived from brightness.
    func testExtremeSettingsStayWithinFullScale() {
        for brightness in [CustomDrone.brightnessRange.lowerBound,
                           CustomDrone.brightnessRange.upperBound] {
            for root in [CustomDrone.rootRange.lowerBound, CustomDrone.rootRange.upperBound] {
                for drift in [CustomDrone.driftRange.lowerBound,
                              CustomDrone.driftRange.upperBound] {
                    let drone = CustomDrone(rootHz: root, driftSeconds: drift,
                                            brightness: brightness)
                    let samples = render(drone, seconds: 8)

                    XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 0, 1.0,
                                             "root \(root) drift \(drift) bright \(brightness)")
                }
            }
        }
    }

    // MARK: - Helpers

    private func render(_ drone: CustomDrone, seconds: Double) -> [Float] {
        var generator = DroneGenerator(drone: drone, sampleRate: rate)
        var output: [Float] = []
        for _ in 0..<Int(rate * seconds) {
            output.append(generator.nextFrame().left)
        }
        return output
    }

    private func render(seconds: Double) -> (left: [Float], right: [Float]) {
        var generator = DroneGenerator(drone: CustomDrone(), sampleRate: rate)
        var left: [Float] = []
        var right: [Float] = []
        for _ in 0..<Int(rate * seconds) {
            let frame = generator.nextFrame()
            left.append(frame.left)
            right.append(frame.right)
        }
        return (left, right)
    }

    private func rms(_ samples: [Float]) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }
}
