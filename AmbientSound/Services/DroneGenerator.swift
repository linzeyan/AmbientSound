import Foundation

/// A sustained ambient pad: a stack of sine partials, each one a *pair* of
/// oscillators a fraction of a hertz apart.
///
/// The beating between each pair is what keeps the sound alive — their sum
/// swells and thins on its own — and because every partial beats at a
/// different rate, the texture never lines up into a pulse. A single sine per
/// partial would sound like an organ stop held forever.
///
/// Nothing here imitates a real instrument, so unlike a synthesized ocean
/// there is no recording a listener silently compares it against.
struct DroneGenerator: SampleGenerator {
    /// Octaves and fifths only. The 5th partial is a major third, which would
    /// commit the pad to a key — a drone that implies a chord stops being a
    /// bed for other sounds and starts being music you listen to.
    private static let ratios: [Double] = [1, 2, 3, 4, 6]

    /// Detune multipliers per partial, deliberately not a simple progression:
    /// no two partials may beat at rates that are a neat ratio of each other,
    /// or the swells would periodically align into an audible pulse. The
    /// user's drift setting scales all five together.
    private static let detuneScale: [Double] = [1.0, 1.63, 2.38, 3.38, 5.13]

    private var partial1: DetunedPair
    private var partial2: DetunedPair
    private var partial3: DetunedPair
    private var partial4: DetunedPair
    private var partial6: DetunedPair
    private let outputGain: Float

    init(drone: CustomDrone, sampleRate: Double) {
        // Slider semantics are inverted from the maths: the stored value rises
        // toward "bright", the exponent rises toward "dark".
        let rolloff = 2.5 - drone.brightness
        let weights = Self.ratios.map { Float(1 / pow($0, rolloff)) }
        // Normalized by the root-sum-of-squares, not the plain sum: partials
        // sit at different frequencies, so their *powers* add rather than
        // their amplitudes. Normalizing by the sum protects the peak but
        // leaves the dark end of the brightness range 60 % louder, which turns
        // the timbre slider into a volume control. 0.30 lands the pad near the
        // established pink/brown noise level; even the brightest setting's
        // theoretical worst case (every partial in phase at once) stays under
        // 0.65 of full scale.
        let power = weights.reduce(0) { $0 + $1 * $1 }.squareRoot()
        outputGain = 0.30 / power

        let baseDetune = 1 / drone.driftSeconds
        func pair(_ index: Int) -> DetunedPair {
            DetunedPair(hertz: drone.rootHz * Self.ratios[index],
                        detune: baseDetune * Self.detuneScale[index],
                        weight: weights[index],
                        sampleRate: sampleRate)
        }
        partial1 = pair(0)
        partial2 = pair(1)
        partial3 = pair(2)
        partial4 = pair(3)
        partial6 = pair(4)
    }

    mutating func nextFrame() -> (left: Float, right: Float) {
        let one = partial1.next()
        let two = partial2.next()
        let three = partial3.next()
        let four = partial4.next()
        let six = partial6.next()
        return ((one.left + two.left + three.left + four.left + six.left) * outputGain,
                (one.right + two.right + three.right + four.right + six.right) * outputGain)
    }

    /// Two sines straddling one frequency. Separate stored properties rather
    /// than an array of these: an array would put a uniqueness check in the
    /// audio thread's inner loop for no benefit, since the count is fixed.
    private struct DetunedPair {
        private var lowPhase = 0.0
        private var highPhase: Double
        private let lowStep: Double
        private let highStep: Double
        private let weight: Float

        init(hertz: Double, detune: Double, weight: Float, sampleRate: Double) {
            lowStep = 2 * .pi * max(hertz - detune / 2, 1) / sampleRate
            highStep = 2 * .pi * (hertz + detune / 2) / sampleRate
            self.weight = weight
            // Offset the pair's starting phase so the partials don't all begin
            // at zero together, which would open the sound with a click.
            highPhase = Double(weight) * .pi
        }

        /// Both oscillators reach both ears, because their *sum* is the beat —
        /// splitting the pair across the channels would leave each ear with one
        /// static sine and no beat anywhere. Width comes from weighting them
        /// differently per side instead, which also puts the two ears at
        /// slightly different points in the same beat cycle.
        ///
        /// 0.6/0.4 rather than an even split: even weighting cancels to
        /// silence at the trough, which reads as a dropout in a sustained pad.
        mutating func next() -> (left: Float, right: Float) {
            let low = Float(sin(lowPhase))
            let high = Float(sin(highPhase))
            lowPhase = (lowPhase + lowStep).truncatingRemainder(dividingBy: 2 * .pi)
            highPhase = (highPhase + highStep).truncatingRemainder(dividingBy: 2 * .pi)
            return ((low * 0.6 + high * 0.4) * weight,
                    (low * 0.4 + high * 0.6) * weight)
        }
    }
}
