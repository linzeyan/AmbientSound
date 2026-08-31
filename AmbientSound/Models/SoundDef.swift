import Foundation

enum SoundType: String, Codable {
    case file
    case synth
    /// User-defined tone synthesized live from `SoundDef.tone`.
    case tone
    /// User-defined ambient pad synthesized live from `SoundDef.drone`.
    case drone
    /// User-defined descending tone synthesized live from `SoundDef.shepard`.
    case shepard
}

/// Mirrors moonseal's SoundDef: a stable string id is the identity used by
/// favorites/recents/stories, so it must never change across launches.
struct SoundDef: Identifiable, Equatable {
    let id: String
    let name: String
    let type: SoundType
    /// Bundle resource name (without extension) for `.file` sounds.
    let fileName: String?
    /// Single character shown on the card, rendered in Songti for the
    /// ink-wash look (replaces moonseal's iconKey).
    let glyph: String
    /// Set for user-imported sounds (file lives in the app container);
    /// builtin `.file` sounds resolve `fileName` in the bundle instead.
    var fileURL: URL? = nil
    /// Synthesis parameters for `.tone` sounds; nil for every other type.
    var tone: CustomTone? = nil
    /// Synthesis parameters for `.drone` sounds; nil for every other type.
    var drone: CustomDrone? = nil
    /// Synthesis parameters for `.shepard` sounds; nil for every other type.
    var shepard: CustomShepard? = nil

    static let builtin: [SoundDef] = [
        SoundDef(id: "ocean", name: "海浪", type: .file, fileName: "ocean", glyph: "海"),
        SoundDef(id: "rain", name: "雨聲", type: .file, fileName: "rain", glyph: "雨"),
        SoundDef(id: "fireplace", name: "壁爐", type: .file, fileName: "fireplace", glyph: "爐"),
        SoundDef(id: "wind", name: "風聲", type: .file, fileName: "wind", glyph: "風"),
        SoundDef(id: "birds", name: "鳥鳴", type: .file, fileName: "birds", glyph: "鳥"),
        SoundDef(id: "stream", name: "溪流", type: .file, fileName: "stream", glyph: "溪"),
        SoundDef(id: "thunder", name: "雷聲", type: .file, fileName: "thunder", glyph: "雷"),
        SoundDef(id: "crickets", name: "蟲鳴", type: .file, fileName: "crickets", glyph: "蟲"),
        SoundDef(id: "dripping-water", name: "滴水", type: .file, fileName: "dripping-water", glyph: "滴"),
        SoundDef(id: "zen-bell", name: "禪鐘", type: .file, fileName: "zen-bell", glyph: "禪"),
        SoundDef(id: "clock", name: "時鐘", type: .file, fileName: "clock", glyph: "鐘"),
        SoundDef(id: "book-page", name: "翻書", type: .file, fileName: "book-page", glyph: "書"),
        SoundDef(id: "keyboard", name: "鍵盤", type: .file, fileName: "keyboard", glyph: "鍵"),
        SoundDef(id: "hair-dryer", name: "吹風機", type: .file, fileName: "hair-dryer", glyph: "吹"),
        SoundDef(id: "white", name: "白噪音", type: .synth, fileName: nil, glyph: "白"),
        SoundDef(id: "pink", name: "粉紅噪音", type: .synth, fileName: nil, glyph: "粉"),
        SoundDef(id: "brown", name: "棕色噪音", type: .synth, fileName: nil, glyph: "棕"),
    ]

    private static let index = Dictionary(uniqueKeysWithValues: builtin.map { ($0.id, $0) })

    static func byId(_ id: String) -> SoundDef? {
        index[id]
    }
}
