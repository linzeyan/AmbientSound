import Foundation

/// A frequency users ask for by name, offered as a one-tap chip in the tone
/// editor so nobody has to remember that "528" is the one they wanted.
///
/// Labels are strictly descriptive — "528 Hz", "Delta 2 Hz". The Solfeggio set
/// in particular travels with a great deal of therapeutic folklore attached,
/// and repeating any of it would be both untrue and a review risk under App
/// Store guideline 1.4.1. Naming the frequency is a fact; naming its supposed
/// effect is not.
struct TonePreset: Identifiable, Equatable {
    /// Band name for beat presets ("Delta"); empty for plain carriers.
    let name: String
    let hertz: Double

    var id: String { "\(name)-\(hertz)" }

    var label: String {
        let frequency = "\(CustomTone.formatHz(hertz)) Hz"
        return name.isEmpty ? frequency : "\(name) \(frequency)"
    }

    /// Carrier frequencies: the nine Solfeggio tones, plus 432 Hz — not a
    /// Solfeggio frequency but the alternative concert pitch people pair with
    /// them, so it sits in the same list in ascending order.
    static let carriers: [TonePreset] = [
        TonePreset(name: "", hertz: 174),
        TonePreset(name: "", hertz: 285),
        TonePreset(name: "", hertz: 396),
        TonePreset(name: "", hertz: 417),
        TonePreset(name: "", hertz: 432),
        TonePreset(name: "", hertz: 528),
        TonePreset(name: "", hertz: 639),
        TonePreset(name: "", hertz: 741),
        TonePreset(name: "", hertz: 852),
        TonePreset(name: "", hertz: 963),
    ]

    /// One representative value per EEG band. The bands are ranges (delta is
    /// 0.5–4 Hz, and so on); these are the values people actually ask for, and
    /// the slider still covers everything in between.
    static let beats: [TonePreset] = [
        TonePreset(name: "Delta", hertz: 2),
        TonePreset(name: "Theta", hertz: 6),
        TonePreset(name: "Alpha", hertz: 10),
        TonePreset(name: "Beta", hertz: 20),
        TonePreset(name: "Gamma", hertz: 40),
    ]
}
