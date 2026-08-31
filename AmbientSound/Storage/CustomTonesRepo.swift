import Foundation

/// User-defined synthesized tones. Same UserDefaults JSON-array pattern as the
/// other repos, but with no companion file store: a tone is pure parameters,
/// so the KVS record is the whole sound and nothing has to be downloaded
/// before it can play.
final class CustomTonesRepo {
    static let storageKey = "customTones.v1"
    static let maxNameLength = 50

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Oldest first, so cards keep a stable position on the grid.
    func listAll() -> [CustomTone] {
        (defaults.loadJSON([CustomTone].self, forKey: CustomTonesRepo.storageKey) ?? [])
            .map(Self.sanitized)
            .sorted { $0.createdAt < $1.createdAt }
    }

    func byId(_ id: String) -> CustomTone? {
        listAll().first { $0.id == id }
    }

    func soundDef(id: String) -> SoundDef? {
        byId(id).map(soundDef(for:))
    }

    func soundDef(for tone: CustomTone) -> SoundDef {
        SoundDef(id: tone.id, name: tone.name, type: .tone, fileName: nil,
                 glyph: tone.glyph, tone: tone)
    }

    @discardableResult
    func add(_ tone: CustomTone) -> CustomTone {
        let sanitized = Self.sanitized(tone)
        var all = listAll()
        all.append(sanitized)
        defaults.saveJSON(all, forKey: CustomTonesRepo.storageKey)
        return sanitized
    }

    func update(_ tone: CustomTone) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == tone.id }) else { return }
        all[index] = Self.sanitized(tone)
        defaults.saveJSON(all, forKey: CustomTonesRepo.storageKey)
    }

    func delete(id: String) {
        var all = listAll()
        all.removeAll { $0.id == id }
        defaults.saveJSON(all, forKey: CustomTonesRepo.storageKey)
    }

    /// Records arrive from cloud sync as well as from the editor, i.e. they
    /// are external input. Clamping on read *and* write means an out-of-range
    /// frequency from another device (or a future version) can never reach the
    /// render block — a 0 Hz or 40 kHz carrier there is silence at best.
    static func sanitized(_ tone: CustomTone) -> CustomTone {
        var result = tone
        result.carrierHz = min(max(tone.carrierHz, CustomTone.carrierRange.lowerBound),
                               CustomTone.carrierRange.upperBound)
        result.beatHz = min(max(tone.beatHz, CustomTone.beatRange.lowerBound),
                            CustomTone.beatRange.upperBound)
        result.name = String(tone.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(maxNameLength))
        result.glyph = String(tone.glyph.trimmingCharacters(in: .whitespaces).prefix(1))
        if result.name.isEmpty { result.name = result.generatedName }
        if result.glyph.isEmpty { result.glyph = result.mode.defaultGlyph }
        return result
    }
}
