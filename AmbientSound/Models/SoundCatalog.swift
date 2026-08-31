import Foundation

/// Everything the app can play: the builtins, the user's imported files, and
/// their synthesized tones.
///
/// Resolution lives here rather than being re-assembled at each call site —
/// before this, adding a source meant hunting down every
/// `SoundDef.byId(x) ?? repo.soundDef(id: x)` chain across the stores, the
/// library, the mix editor and the Shortcuts entity query, and missing one
/// showed up as a sound that silently refuses to play.
///
/// The repos re-read UserDefaults on every call. That is deliberate: cloud
/// sync rewrites those keys behind the UI, so a stale cache is worse than the
/// lookup, and at this data volume the decode is trivial. Callers that need it
/// inside a view body should still hold the result in `@State`.
enum SoundCatalog {
    static var all: [SoundDef] {
        let sounds = CustomSoundsRepo()
        let tones = CustomTonesRepo()
        let drones = CustomDronesRepo()
        let shepards = CustomShepardsRepo()
        return SoundDef.builtin
            + sounds.listAll().map(sounds.soundDef(for:))
            + tones.listAll().map(tones.soundDef(for:))
            + drones.listAll().map(drones.soundDef(for:))
            + shepards.listAll().map(shepards.soundDef(for:))
    }

    /// Builtins first, then the custom repos; ids are UUIDs there, so the
    /// order only decides cost. nil means the sound was deleted — callers
    /// treat that as "hide the row" rather than an error.
    static func byId(_ id: String) -> SoundDef? {
        SoundDef.byId(id)
            ?? CustomSoundsRepo().soundDef(id: id)
            ?? CustomTonesRepo().soundDef(id: id)
            ?? CustomDronesRepo().soundDef(id: id)
            ?? CustomShepardsRepo().soundDef(id: id)
    }
}
