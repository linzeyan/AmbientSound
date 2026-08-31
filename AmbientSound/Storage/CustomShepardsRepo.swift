import Foundation

/// User-defined descending tones. Same UserDefaults JSON-array pattern as
/// `CustomDronesRepo`, and like it stores nothing but parameters — the record
/// *is* the sound, so there is no file to transfer alongside it.
final class CustomShepardsRepo {
    static let storageKey = "customShepards.v1"
    static let maxNameLength = 50

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Oldest first, so cards keep a stable position on the grid.
    func listAll() -> [CustomShepard] {
        (defaults.loadJSON([CustomShepard].self, forKey: CustomShepardsRepo.storageKey) ?? [])
            .map(Self.sanitized)
            .sorted { $0.createdAt < $1.createdAt }
    }

    func byId(_ id: String) -> CustomShepard? {
        listAll().first { $0.id == id }
    }

    func soundDef(id: String) -> SoundDef? {
        byId(id).map(soundDef(for:))
    }

    func soundDef(for shepard: CustomShepard) -> SoundDef {
        SoundDef(id: shepard.id, name: shepard.name, type: .shepard, fileName: nil,
                 glyph: shepard.glyph, shepard: shepard)
    }

    @discardableResult
    func add(_ shepard: CustomShepard) -> CustomShepard {
        let sanitized = Self.sanitized(shepard)
        var all = listAll()
        all.append(sanitized)
        defaults.saveJSON(all, forKey: CustomShepardsRepo.storageKey)
        return sanitized
    }

    func update(_ shepard: CustomShepard) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == shepard.id }) else { return }
        all[index] = Self.sanitized(shepard)
        defaults.saveJSON(all, forKey: CustomShepardsRepo.storageKey)
    }

    func delete(id: String) {
        var all = listAll()
        all.removeAll { $0.id == id }
        defaults.saveJSON(all, forKey: CustomShepardsRepo.storageKey)
    }

    /// Records arrive from cloud sync as well as from the editor. Clamping on
    /// read *and* write keeps an out-of-range value from another device (or a
    /// future version) out of the render block, where a zero pace would divide
    /// by zero and a zero root would collapse the window onto silence.
    static func sanitized(_ shepard: CustomShepard) -> CustomShepard {
        var result = shepard
        result.paceSeconds = min(max(shepard.paceSeconds, CustomShepard.paceRange.lowerBound),
                                 CustomShepard.paceRange.upperBound)
        result.lowestHz = min(max(shepard.lowestHz, CustomShepard.lowestRange.lowerBound),
                              CustomShepard.lowestRange.upperBound)
        result.name = String(shepard.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(maxNameLength))
        result.glyph = String(shepard.glyph.trimmingCharacters(in: .whitespaces).prefix(1))
        if result.name.isEmpty { result.name = result.generatedName }
        if result.glyph.isEmpty { result.glyph = "降" }
        return result
    }
}
