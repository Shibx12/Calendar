import Foundation

enum L10n {
    private static let resourceBundle: Bundle = {
        if Bundle.main.path(forResource: "en", ofType: "lproj") != nil {
            return .main
        }
        return .module
    }()

    /// Every label goes through `text(_:)`, often dozens of times per render,
    /// so the bundle lookup is resolved once per language order.
    private final class BundleCache: @unchecked Sendable {
        private let lock = NSLock()
        private var languages: [String]?
        private var bundle: Bundle?

        func bundle(for languages: [String], resolve: () -> Bundle) -> Bundle {
            lock.lock()
            defer { lock.unlock() }
            if let cached = bundle, self.languages == languages { return cached }
            let resolved = resolve()
            self.languages = languages
            bundle = resolved
            return resolved
        }
    }

    private static let bundleCache = BundleCache()

    /// Read the system language order, ignoring retired per-app overrides.
    /// Only this one key is read; copying the whole global domain is costly.
    private static var systemLanguages: [String] {
        CFPreferencesCopyValue(
            "AppleLanguages" as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? [String] ?? Locale.preferredLanguages
    }

    private static var currentBundle: Bundle {
        let languages = systemLanguages
        return bundleCache.bundle(for: languages) {
            guard let language = Bundle.preferredLocalizations(
                from: resourceBundle.localizations, forPreferences: languages
            ).first, let bundle = localizedBundle(for: language) else {
                return resourceBundle
            }
            return bundle
        }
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
        .autoupdatingCurrent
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
