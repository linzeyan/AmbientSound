import Foundation

final class SettingsRepo {
    private let defaults: UserDefaults
    private let key = "settings.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> AppSettings {
        defaults.loadJSON(AppSettings.self, forKey: key) ?? AppSettings()
    }

    func save(_ settings: AppSettings) {
        defaults.saveJSON(settings, forKey: key)
    }
}
