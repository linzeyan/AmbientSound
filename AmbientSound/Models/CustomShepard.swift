import Foundation

/// A user-defined endlessly descending tone.
///
/// Two parameters rather than the drone's three: the number of octaves the
/// window spans is fixed at seven, because the generator holds one oscillator
/// per octave and a variable count would put an array in the render block.
struct CustomShepard: Identifiable, Codable, Equatable {
    /// Seconds for the tone to fall by one octave. Below about six the descent
    /// stops being a background and becomes the classic demonstration — an
    /// illusion the ear keeps chasing, which is the opposite of restful.
    static let paceRange: ClosedRange<Double> = 6...40
    /// Bottom edge of the spectral window; the top sits seven octaves above,
    /// so 80 Hz already reaches past 10 kHz.
    static let lowestRange: ClosedRange<Double> = 20...80

    static let defaultPaceSeconds = 15.0
    static let defaultLowestHz = 32.7      // C1

    let id: String
    var name: String
    var glyph: String
    var paceSeconds: Double
    var lowestHz: Double
    let createdAt: Date

    init(id: String = UUID().uuidString,
         name: String = "",
         glyph: String = "",
         paceSeconds: Double = CustomShepard.defaultPaceSeconds,
         lowestHz: Double = CustomShepard.defaultLowestHz,
         createdAt: Date = Date()) {
        self.id = id
        self.paceSeconds = paceSeconds
        self.lowestHz = lowestHz
        self.createdAt = createdAt
        self.name = name
        self.glyph = glyph.isEmpty ? "降" : glyph
        // generatedName reads the fields above, so it can only run once they
        // are all assigned.
        if self.name.isEmpty { self.name = generatedName }
    }

    /// Card title the editor offers until the user types their own.
    var generatedName: String {
        "\(Int(paceSeconds)) \("秒".localized) \("無盡下降".localized)"
    }
}
