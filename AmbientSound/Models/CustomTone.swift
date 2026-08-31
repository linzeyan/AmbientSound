import Foundation

/// How a tone is rendered.
///
/// The distinction matters physically, not cosmetically: a rate below the
/// ~20 Hz hearing floor (3.2 Hz, say) cannot be synthesized as a plain sine —
/// no ear hears it and no phone or headphone can reproduce it. Binaural and
/// isochronic are the two ways to make such a rate perceivable at all, by
/// riding it on an audible carrier.
enum ToneMode: String, Codable, CaseIterable, Identifiable {
    /// A single sine sent to both ears.
    case pure
    /// Carrier ± beat/2 split across the ears; the beat is produced by the
    /// listener, not the speaker, so headphones are mandatory.
    case binaural
    /// Carrier gated on and off at the beat rate. Audible on speakers.
    case isochronic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pure: return "純音"
        case .binaural: return "雙耳節拍"
        case .isochronic: return "等時脈衝"
        }
    }

    var usesBeat: Bool { self != .pure }

    /// Single character for the card, so the three modes stay distinguishable
    /// on the grid without reading the name.
    var defaultGlyph: String {
        switch self {
        case .pure: return "音"
        case .binaural: return "耳"
        case .isochronic: return "脈"
        }
    }
}

/// A user-defined synthesized tone. Unlike `CustomSound` there is no audio
/// file — these few numbers *are* the sound, so the record syncs whole through
/// the KVS with nothing to transfer alongside it.
struct CustomTone: Identifiable, Codable, Equatable {
    /// Above the ~20 Hz hearing floor, below where a sustained sine turns
    /// shrill. Phone speakers roll off hard under ~300 Hz, so the low end is
    /// really a headphone range — the editor says so.
    static let carrierRange: ClosedRange<Double> = 20...2000
    /// Delta through gamma. Past ~40 Hz a beat stops being heard as a pulse
    /// and starts fusing into a rough timbre.
    static let beatRange: ClosedRange<Double> = 0.5...40

    static let defaultCarrierHz: Double = 200
    static let defaultBeatHz: Double = 4

    let id: String
    var name: String
    var glyph: String
    var mode: ToneMode
    /// The audible sine carrying the tone, Hz.
    var carrierHz: Double
    /// Beat / pulse rate, Hz. Ignored when `mode` is `.pure`.
    var beatHz: Double
    let createdAt: Date

    init(id: String = UUID().uuidString,
         name: String = "",
         glyph: String = "",
         mode: ToneMode = .pure,
         carrierHz: Double = CustomTone.defaultCarrierHz,
         beatHz: Double = CustomTone.defaultBeatHz,
         createdAt: Date = Date()) {
        self.id = id
        self.mode = mode
        self.carrierHz = carrierHz
        self.beatHz = beatHz
        self.createdAt = createdAt
        self.name = name
        self.glyph = glyph.isEmpty ? mode.defaultGlyph : glyph
        // generatedName reads the fields above, so it can only run once they
        // are all assigned.
        if self.name.isEmpty { self.name = generatedName }
    }

    /// Binaural puts half the beat in each ear; the other modes send the same
    /// carrier to both. The floor keeps a large beat from driving the low ear
    /// to or below 0 Hz.
    var channelFrequencies: (left: Double, right: Double) {
        guard mode == .binaural else { return (carrierHz, carrierHz) }
        let half = beatHz / 2
        return (max(1, carrierHz - half), carrierHz + half)
    }

    /// Card title the editor offers until the user types their own.
    var generatedName: String {
        let carrier = "\(Self.formatHz(carrierHz)) Hz"
        guard mode.usesBeat else { return carrier }
        return "\(carrier) \(Self.formatHz(beatHz)) Hz \(mode.label.localized)"
    }

    /// One decimal at most: 100.0 → "100", 3.25 → "3.2". Enough resolution for
    /// both ranges, and it keeps generated names short.
    static func formatHz(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? String(Int(rounded))
            : String(format: "%.1f", rounded)
    }
}
