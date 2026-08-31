import Foundation

/// A user-defined ambient pad.
///
/// Kept separate from `CustomTone` rather than added as a fourth `ToneMode`:
/// the parameters mean different things (a root note, not a carrier; a drift
/// period, not a beat rate), so sharing the type would leave every field
/// meaningful in only half the cases, and the editor a pile of conditionals.
struct CustomDrone: Identifiable, Codable, Equatable {
    /// Roughly B0 to D4. Below this the fundamental is inaudible on any
    /// device; above it the sound stops being a bed and starts being a note.
    static let rootRange: ClosedRange<Double> = 30...300
    /// Seconds per swell of the lowest partial. Faster than ~2 s stops being a
    /// drift and becomes a tremolo; slower than a minute reads as static.
    static let driftRange: ClosedRange<Double> = 2...60
    /// Slider value, dark to bright. The generator turns it into a partial
    /// rolloff exponent — where *higher* means darker — so the stored number
    /// follows what the slider says rather than what the maths wants.
    static let brightnessRange: ClosedRange<Double> = 0.5...2.0

    static let defaultRootHz = 65.4        // C2
    static let defaultDriftSeconds = 12.5
    static let defaultBrightness = 1.5     // the 1/n partial series

    let id: String
    var name: String
    var glyph: String
    var rootHz: Double
    var driftSeconds: Double
    var brightness: Double
    let createdAt: Date

    init(id: String = UUID().uuidString,
         name: String = "",
         glyph: String = "",
         rootHz: Double = CustomDrone.defaultRootHz,
         driftSeconds: Double = CustomDrone.defaultDriftSeconds,
         brightness: Double = CustomDrone.defaultBrightness,
         createdAt: Date = Date()) {
        self.id = id
        self.rootHz = rootHz
        self.driftSeconds = driftSeconds
        self.brightness = brightness
        self.createdAt = createdAt
        self.name = name
        self.glyph = glyph.isEmpty ? "空" : glyph
        // generatedName reads the fields above, so it can only run once they
        // are all assigned.
        if self.name.isEmpty { self.name = generatedName }
    }

    /// The builtin card: the pad before anyone tunes it. Sharing the id with
    /// `SoundDef.droneId` means the engine needs no special case for it.
    static let builtin = CustomDrone(id: SoundDef.droneId, name: "空音", glyph: "空")

    /// Card title the editor offers until the user types their own.
    var generatedName: String {
        "\(CustomTone.formatHz(rootHz)) Hz \("空音".localized)"
    }
}
