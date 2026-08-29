import Foundation

enum AppAppearance: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: L10n.text("appearance.system")
        case .light: L10n.text("appearance.light")
        case .dark: L10n.text("appearance.dark")
        }
    }
}

enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    static let defaultsKey = "appLanguage"
    static let systemDefaultsKey = "AppleLanguages"

    var id: Self { self }

    var localizationIdentifier: String? {
        self == .system ? nil : rawValue
    }

    static func stored(in defaults: UserDefaults) -> AppLanguage {
        guard let identifier = defaults.string(forKey: defaultsKey) else {
            return .system
        }
        if identifier.hasPrefix("zh-Hans") { return .simplifiedChinese }
        if identifier.hasPrefix("en") { return .english }
        return .system
    }

    func persist(in defaults: UserDefaults) {
        if let localizationIdentifier {
            defaults.set(rawValue, forKey: Self.defaultsKey)
            defaults.set([localizationIdentifier], forKey: Self.systemDefaultsKey)
        } else {
            defaults.removeObject(forKey: Self.defaultsKey)
            defaults.removeObject(forKey: Self.systemDefaultsKey)
        }
    }

    var title: String {
        switch self {
        case .system: L10n.text("language.system")
        case .english: L10n.text("language.english")
        case .simplifiedChinese: L10n.text("language.simplified_chinese")
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    private enum Key {
        static let selectedCalendarIDs = "selectedCalendarIDs"
        static let lookAheadHours = "lookAheadHours"
        static let upcomingWhileCurrentHours = "upcomingWhileCurrentHours"
        static let showsCurrentEvent = "showsCurrentEvent"
        static let appearance = "appearance"
        static let settings = "appSettings.v1"
    }

    private let defaults: UserDefaults

    private struct StoredSettings: Codable {
        var schemaVersion = 1
        var selectedCalendarIDs: Set<String>
        var lookAheadHours: Int
        var upcomingWhileCurrentHours: Int
        var showsCurrentEvent: Bool
        var appearance: AppAppearance
        var appLanguage: AppLanguage
    }

    @Published var selectedCalendarIDs: Set<String> {
        didSet { persist() }
    }

    @Published var lookAheadHours: Int {
        didSet { persist() }
    }

    @Published var upcomingWhileCurrentHours: Int {
        didSet { persist() }
    }

    @Published var showsCurrentEvent: Bool {
        didSet { persist() }
    }

    @Published var appearance: AppAppearance {
        didSet { persist() }
    }

    @Published var appLanguage: AppLanguage {
        didSet {
            appLanguage.persist(in: defaults)
            persist()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let settings = Self.loadSettings(from: defaults)
        selectedCalendarIDs = settings.selectedCalendarIDs
        lookAheadHours = min(max(settings.lookAheadHours, 1), 72)
        upcomingWhileCurrentHours = min(max(settings.upcomingWhileCurrentHours, 1), 72)
        showsCurrentEvent = settings.showsCurrentEvent
        appearance = settings.appearance
        appLanguage = settings.appLanguage
        persist()
    }

    func toggleCalendar(_ id: String) {
        if selectedCalendarIDs.contains(id) {
            selectedCalendarIDs.remove(id)
        } else {
            selectedCalendarIDs.insert(id)
        }
    }

    func selectAll(_ ids: [String]) {
        selectedCalendarIDs = Set(ids)
    }

    private func persist() {
        let settings = StoredSettings(
            selectedCalendarIDs: selectedCalendarIDs,
            lookAheadHours: lookAheadHours,
            upcomingWhileCurrentHours: upcomingWhileCurrentHours,
            showsCurrentEvent: showsCurrentEvent,
            appearance: appearance,
            appLanguage: appLanguage
        )
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Key.settings)
        }
    }

    private static func loadSettings(from defaults: UserDefaults) -> StoredSettings {
        if let data = defaults.data(forKey: Key.settings),
           let settings = try? JSONDecoder().decode(StoredSettings.self, from: data),
           settings.schemaVersion == 1 {
            return settings
        }
        let lookAhead = defaults.integer(forKey: Key.lookAheadHours)
        let upcoming = defaults.integer(forKey: Key.upcomingWhileCurrentHours)
        return StoredSettings(
            selectedCalendarIDs: Set(defaults.stringArray(forKey: Key.selectedCalendarIDs) ?? []),
            lookAheadHours: lookAhead == 0 ? 24 : lookAhead,
            upcomingWhileCurrentHours: upcoming == 0 ? 5 : upcoming,
            showsCurrentEvent: defaults.object(forKey: Key.showsCurrentEvent) == nil
                ? true
                : defaults.bool(forKey: Key.showsCurrentEvent),
            appearance: defaults.string(forKey: Key.appearance)
                .flatMap(AppAppearance.init(rawValue:)) ?? .system,
            appLanguage: AppLanguage.stored(in: defaults)
        )
    }
}
