import Foundation

/// An endlessly descending tone (Shepard-Risset glissando).
///
/// Octave-spaced partials all glide down together through a *fixed* spectral
/// window: each fades in at the top, crosses the window, and fades out at the
/// bottom, where it silently wraps back to the top. Nothing ever arrives
/// anywhere, so the pitch is heard as falling forever.
///
/// The window is the whole illusion, and it has to reach exactly zero at both
/// edges — a partial still carrying level when it wrapped would click on every
/// lap.
struct ShepardGenerator: SampleGenerator {
    /// Octaves the window spans upward from the root. Fixed rather than a
    /// parameter: there is one oscillator per octave, and a variable count
    /// would mean an array in the render block.
    fileprivate static let octaves = 7

    /// Shared by every partial: they are evenly spaced across the window and
    /// descend together, so partial *i* is simply `i/7` further up than the
    /// one below it.
    private var position = 1.0
    private let positionStep: Double

    private var partial0: Partial
    private var partial1: Partial
    private var partial2: Partial
    private var partial3: Partial
    private var partial4: Partial
    private var partial5: Partial
    private var partial6: Partial
    private let outputGain: Float

    init(shepard: CustomShepard, sampleRate: Double) {
        let count = Self.octaves
        // A partial crosses the whole window in `octaves * paceSeconds`, so
        // its position moves that much slower than one octave's worth.
        positionStep = 1 / (Double(count) * shepard.paceSeconds * sampleRate)

        func partial(_ index: Int) -> Partial {
            Partial(index: index, count: count,
                    lowestHz: shepard.lowestHz, sampleRate: sampleRate)
        }
        partial0 = partial(0)
        partial1 = partial(1)
        partial2 = partial(2)
        partial3 = partial(3)
        partial4 = partial(4)
        partial5 = partial(5)
        partial6 = partial(6)

        // Normalized by the root-sum-of-squares for the same reason as the
        // drone: partials at different frequencies add in power, not in
        // amplitude. The Hann weights over evenly spaced positions sum to a
        // constant — which is exactly why the tone holds its loudness while
        // the pitch falls — so a single static gain is right at every moment.
        outputGain = Float(0.30 / (0.375 * Double(count)).squareRoot())
    }

    mutating func nextFrame() -> (left: Float, right: Float) {
        position -= positionStep
        if position < 0 {
            position += 1
        }
        let base = position

        let sum = partial0.next(base: base) + partial1.next(base: base)
            + partial2.next(base: base) + partial3.next(base: base)
            + partial4.next(base: base) + partial5.next(base: base)
            + partial6.next(base: base)
        let sample = sum * outputGain
        return (sample, sample)
    }
}

/// One sine whose frequency is read off the window rather than stored: it is
/// wherever the group's shared position puts it. Phase still has to be carried,
/// because it is the integral of a frequency that never stops changing.
private struct Partial {
    private var phase = 0.0
    private let offset: Double
    private let lowestHz: Double
    private let sampleRate: Double

    init(index: Int, count: Int, lowestHz: Double, sampleRate: Double) {
        offset = Double(index) / Double(count)
        self.lowestHz = lowestHz
        self.sampleRate = sampleRate
    }

    mutating func next(base: Double) -> Float {
        var position = base + offset
        if position >= 1 {
            position -= 1
        }
        // Hann window in log-frequency: zero at both edges, so a partial is
        // silent at the instant it wraps.
        let weight = 0.5 - 0.5 * cos(2 * .pi * position)
        let hertz = lowestHz * pow(2, position * Double(ShepardGenerator.octaves))

        phase += 2 * .pi * hertz / sampleRate
        if phase > 2 * .pi {
            phase -= 2 * .pi
        }
        return Float(weight * sin(phase))
    }
}
