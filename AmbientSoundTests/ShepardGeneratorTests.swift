import XCTest
@testable import AmbientSound

final class ShepardGeneratorTests: XCTestCase {
    private let rate = 48_000.0

    func testStaysWithinFullScale() {
        let samples = render(CustomShepard(), seconds: 20)

        XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 0, 1.0)
    }

    func testProducesAudibleOutput() {
        XCTAssertGreaterThan(rms(render(CustomShepard(), seconds: 5)), 0.05)
    }

    /// The illusion only holds while the loudness does. If the partials'
    /// weights did not sum to a constant, the tone would visibly swell and
    /// thin as they crossed the window, and the ear would hear that envelope
    /// instead of an endless fall.
    func testLoudnessHoldsSteadyWhileThePitchFalls() {
        // A pace of 6 s puts a wrap every 6 s, so 45 s covers several.
        let samples = render(CustomShepard(paceSeconds: 6), seconds: 45)

        let block = Int(rate / 2)
        var levels: [Float] = []
        var start = 0
        while start + block <= samples.count {
            levels.append(rms(Array(samples[start..<(start + block)])))
            start += block
        }
        let swing = (levels.max() ?? 0) / max(levels.min() ?? 1, 0.000_01)

        XCTAssertLessThan(swing, 1.1, "level moved by more than 10 %")
    }

    /// A partial wraps from the bottom of the window back to the top on every
    /// lap. The window is a Hann, so it is silent at that instant and the jump
    /// is inaudible — with any window that did not reach zero at both edges,
    /// this is where the click would be.
    ///
    /// Measured against the signal's own motion rather than a fixed level: the
    /// steepest ordinary step scales with the root (0.027 at 20 Hz, 0.107 at
    /// 80 Hz), so an absolute threshold would either be unreachable at the
    /// bottom of the range or already exceeded at the top.
    func testWrappingIsNoAbrupterThanOrdinaryMotion() {
        let pace = 6.0
        for lowest in [CustomShepard.lowestRange.lowerBound,
                       CustomShepard.defaultLowestHz,
                       CustomShepard.lowestRange.upperBound] {
            // Partial *i* reaches the bottom edge at `i * pace`, so a wrap
            // falls on every multiple of the pace and 7 s–11 s holds none.
            let samples = render(CustomShepard(paceSeconds: pace, lowestHz: lowest),
                                 seconds: 14)
            let ordinary = largestStep(in: samples, from: 7, to: 11)
            let atWrap = largestStep(in: samples, from: 11.5, to: 12.5)

            XCTAssertLessThan(atWrap, ordinary * 1.5, "root \(lowest)")
        }
    }

    /// Every reachable combination has to stay inside full scale, not just the
    /// default one.
    func testExtremeSettingsStayWithinFullScale() {
        for pace in [CustomShepard.paceRange.lowerBound, CustomShepard.paceRange.upperBound] {
            for lowest in [CustomShepard.lowestRange.lowerBound,
                           CustomShepard.lowestRange.upperBound] {
                let samples = render(CustomShepard(paceSeconds: pace, lowestHz: lowest),
                                     seconds: 10)

                XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 0, 1.0,
                                         "pace \(pace) lowest \(lowest)")
            }
        }
    }

    // MARK: - Helpers

    private func render(_ shepard: CustomShepard, seconds: Double) -> [Float] {
        var generator = ShepardGenerator(shepard: shepard, sampleRate: rate)
        var output: [Float] = []
        output.reserveCapacity(Int(rate * seconds))
        for _ in 0..<Int(rate * seconds) {
            output.append(generator.nextFrame().left)
        }
        return output
    }

    private func largestStep(in samples: [Float], from: Double, to: Double) -> Float {
        var largest: Float = 0
        for index in (Int(from * rate) + 1)..<Int(to * rate) {
            largest = max(largest, abs(samples[index] - samples[index - 1]))
        }
        return largest
    }

    private func rms(_ samples: [Float]) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }
}
