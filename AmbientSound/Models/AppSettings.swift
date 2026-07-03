import Foundation

enum Appearance: String, Codable {
    case system
    case light
    case dark
}

enum AppLanguage: String, Codable {
    case system
    case zhHant = "zh-Hant"
    case en

    /// Code passed to L10n; nil follows the device language.
    var localeCode: String? {
        self == .system ? nil : rawValue
    }
}

/// moonseal Settings (spec §7.2) plus iOS-only appearance/language options.
/// Master volume 0.7 and 30 s timer fade-out are the documented defaults.
struct AppSettings: Codable, Equatable {
    var defaultTimerMin: Int?
    var fadeOutOnTimerSec: TimeInterval = 30
    var masterVolume: Float = 0.7
    var appearance: Appearance = .system
    var language: AppLanguage = .system
    var iCloudSyncEnabled = false

    // decodeIfPresent everywhere so settings saved by older builds (fewer
    // fields) keep their values instead of failing whole-struct decode.
    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultTimerMin = try container.decodeIfPresent(Int.self, forKey: .defaultTimerMin)
        fadeOutOnTimerSec = try container.decodeIfPresent(TimeInterval.self, forKey: .fadeOutOnTimerSec) ?? 30
        masterVolume = try container.decodeIfPresent(Float.self, forKey: .masterVolume) ?? 0.7
        appearance = try container.decodeIfPresent(Appearance.self, forKey: .appearance) ?? .system
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        iCloudSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .iCloudSyncEnabled) ?? false
    }
}
