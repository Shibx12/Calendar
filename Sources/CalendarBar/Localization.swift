import Foundation

enum L10n {
    private static let resourceBundle: Bundle = {
        if Bundle.main.path(forResource: "en", ofType: "lproj") != nil {
            return .main
        }
        return .module
    }()

    private static var currentBundle: Bundle {
        guard let identifier = AppLanguage.stored(in: .standard).localizationIdentifier,
              let bundle = localizedBundle(for: identifier) else {
            return resourceBundle
        }
        return bundle
    }

    /// SwiftPM normalizes localization directory names to lowercase in some
    /// native build layouts (for example, `zh-hans.lproj` on CI), while Xcode
    /// preserves `zh-Hans.lproj`. Support both on case-sensitive volumes.
    private static func localizedBundle(for language: String) -> Bundle? {
        for resourceName in [language, language.lowercased()] {
            guard let path = resourceBundle.path(
                forResource: resourceName,
                ofType: "lproj"
            ) else { continue }

            if let bundle = Bundle(path: path) {
                return bundle
            }
        }
        return nil
    }

    static func text(_ key: String) -> String {
        currentBundle.localizedString(forKey: key, value: key, table: nil)
    }

    static var locale: Locale {
        Locale(identifier: currentBundle.preferredLocalizations.first ?? "en")
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(
            format: text(key),
            locale: locale,
            arguments: arguments
        )
    }

    static func text(_ key: String, language: String) -> String {
        guard let bundle = localizedBundle(for: language) else {
            return key
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
