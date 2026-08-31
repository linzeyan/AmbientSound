import Foundation

/// User-defined ambient pads. Same UserDefaults JSON-array pattern as
/// `CustomTonesRepo`, and like it stores nothing but parameters — the record
/// *is* the sound, so there is no file to transfer alongside it.
final class CustomDronesRepo {
    static let storageKey = "customDrones.v1"
    static let maxNameLength = 50

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Oldest first, so cards keep a stable position on the grid.
    func listAll() -> [CustomDrone] {
        (defaults.loadJSON([CustomDrone].self, forKey: CustomDronesRepo.storageKey) ?? [])
            .map(Self.sanitized)
            .sorted { $0.createdAt < $1.createdAt }
    }

    func byId(_ id: String) -> CustomDrone? {
        listAll().first { $0.id == id }
    }

    func soundDef(id: String) -> SoundDef? {
        byId(id).map(soundDef(for:))
    }

    func soundDef(for drone: CustomDrone) -> SoundDef {
        SoundDef(id: drone.id, name: drone.name, type: .drone, fileName: nil,
                 glyph: drone.glyph, drone: drone)
    }

    @discardableResult
    func add(_ drone: CustomDrone) -> CustomDrone {
        let sanitized = Self.sanitized(drone)
        var all = listAll()
        all.append(sanitized)
        defaults.saveJSON(all, forKey: CustomDronesRepo.storageKey)
        return sanitized
    }

    func update(_ drone: CustomDrone) {
        var all = listAll()
        guard let index = all.firstIndex(where: { $0.id == drone.id }) else { return }
        all[index] = Self.sanitized(drone)
        defaults.saveJSON(all, forKey: CustomDronesRepo.storageKey)
    }

    func delete(id: String) {
        var all = listAll()
        all.removeAll { $0.id == id }
        defaults.saveJSON(all, forKey: CustomDronesRepo.storageKey)
    }

    /// Records arrive from cloud sync as well as from the editor. Clamping on
    /// read *and* write keeps an out-of-range value from another device (or a
    /// future version) out of the render block, where a zero drift period
    /// would divide by zero and a zero root would render silence.
    static func sanitized(_ drone: CustomDrone) -> CustomDrone {
        var result = drone
        result.rootHz = min(max(drone.rootHz, CustomDrone.rootRange.lowerBound),
                            CustomDrone.rootRange.upperBound)
        result.driftSeconds = min(max(drone.driftSeconds, CustomDrone.driftRange.lowerBound),
                                  CustomDrone.driftRange.upperBound)
        result.brightness = min(max(drone.brightness, CustomDrone.brightnessRange.lowerBound),
                                CustomDrone.brightnessRange.upperBound)
        result.name = String(drone.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(maxNameLength))
        result.glyph = String(drone.glyph.trimmingCharacters(in: .whitespaces).prefix(1))
        if result.name.isEmpty { result.name = result.generatedName }
        if result.glyph.isEmpty { result.glyph = "空" }
        return result
    }
}
