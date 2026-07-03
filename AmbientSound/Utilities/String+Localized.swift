import Foundation

/// Resolves strings from a selectable .lproj bundle so the in-app language
/// setting takes effect immediately, without relaunching. `.main` follows the
/// device language (standard chain).
enum L10n {
    private(set) static var bundle: Bundle = .main

    /// `nil` follows the system; otherwise a language code like "en".
    static func setLanguage(_ code: String?) {
        if let code,
           let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let languageBundle = Bundle(path: path) {
            bundle = languageBundle
        } else {
            bundle = .main
        }
    }
}

/// All user-facing runtime strings go through these lookups. The zh-Hant
/// literal is the key (development language), so a missing entry falls back
/// to Traditional Chinese itself — this also makes user-authored content
/// (custom story text) safe to pass through.
extension String {
    var localized: String {
        L10n.bundle.localizedString(forKey: self, value: self, table: nil)
    }

    func localized(_ args: CVarArg...) -> String {
        String(format: localized, arguments: args)
    }
}
