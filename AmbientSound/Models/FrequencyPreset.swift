import Foundation

/// A frequency users ask for by name, offered as a one-tap chip in the tone
/// editor so nobody has to remember that "528" is the one they wanted.
///
/// Labels are strictly descriptive — "528 Hz", "Delta 2 Hz". The Solfeggio set
/// in particular travels with a great deal of therapeutic folklore attached,
/// and repeating any of it would be both untrue and a review risk under App
/// Store guideline 1.4.1. Naming the frequency is a fact; naming its supposed
/// effect is not.
struct FrequencyPreset: Identifiable, Equatable {
    /// Band name for beat presets ("Delta"); empty for plain carriers.
    let name: String
    let hertz: Double

    var id: String { "\(name)-\(hertz)" }

    var label: String {
        let frequency = "\(CustomTone.formatHz(hertz)) Hz"
        return name.isEmpty ? frequency : "\(name) \(frequency)"
    }

    /// Root notes for a drone. Named by pitch rather than by number, because a
    /// pad's root is heard as a note in a way a Solfeggio carrier is not.
    static let droneRoots: [FrequencyPreset] = [
        FrequencyPreset(name: "B0", hertz: 30.9),
        FrequencyPreset(name: "C1", hertz: 32.7),
        FrequencyPreset(name: "G1", hertz: 49),
        FrequencyPreset(name: "C2", hertz: 65.4),
        FrequencyPreset(name: "E2", hertz: 82.4),
        FrequencyPreset(name: "G2", hertz: 98),
        FrequencyPreset(name: "A2", hertz: 110),
        FrequencyPreset(name: "C3", hertz: 130.8),
    ]

    /// Carrier frequencies: the nine Solfeggio tones, plus 432 Hz — not a
    /// Solfeggio frequency but the alternative concert pitch people pair with
    /// them, so it sits in the same list in ascending order.
    static let carriers: [FrequencyPreset] = [
        FrequencyPreset(name: "", hertz: 174),
        FrequencyPreset(name: "", hertz: 285),
        FrequencyPreset(name: "", hertz: 396),
        FrequencyPreset(name: "", hertz: 417),
        FrequencyPreset(name: "", hertz: 432),
        FrequencyPreset(name: "", hertz: 528),
        FrequencyPreset(name: "", hertz: 639),
        FrequencyPreset(name: "", hertz: 741),
        FrequencyPreset(name: "", hertz: 852),
        FrequencyPreset(name: "", hertz: 963),
    ]

    /// One representative value per EEG band. The bands are ranges (delta is
    /// 0.5–4 Hz, and so on); these are the values people actually ask for, and
    /// the slider still covers everything in between.
    static let beats: [FrequencyPreset] = [
        FrequencyPreset(name: "Delta", hertz: 2),
        FrequencyPreset(name: "Theta", hertz: 6),
        FrequencyPreset(name: "Alpha", hertz: 10),
        FrequencyPreset(name: "Beta", hertz: 20),
        FrequencyPreset(name: "Gamma", hertz: 40),
    ]
}
