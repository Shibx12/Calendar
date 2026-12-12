import Foundation

@MainActor
final class Preferences: ObservableObject {
    static let allowedDisplayDays = 0...14
    private enum Key {
        static let selectedCalendarIDs = "selectedCalendarIDs"
        static let lookAheadHours = "lookAheadHours"
        static let showsCurrentEvent = "showsCurrentEvent"
        static let settings = "appSettings.v1"
    }

    private let defaults: UserDefaults

    private struct StoredSettings: Codable {
        var schemaVersion = 1
        var selectedCalendarIDs: Set<String>
        var lookAheadHours: Int
        var showsCurrentEvent: Bool
        var showsAllDayEvents: Bool?
    }

    @Published var selectedCalendarIDs: Set<String> {
        didSet { persist() }
    }

    @Published var lookAheadHours: Int {
        didSet { persist() }
    }

    var displayRangeDays: Int {
        get { min(max((lookAheadHours + 23) / 24, Self.allowedDisplayDays.lowerBound), Self.allowedDisplayDays.upperBound) }
        set { lookAheadHours = min(max(newValue, Self.allowedDisplayDays.lowerBound), Self.allowedDisplayDays.upperBound) * 24 }
    }

    @Published var showsCurrentEvent: Bool {
        didSet { persist() }
    }

    @Published var showsAllDayEvents: Bool {
        didSet { persist() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let settings = Self.loadSettings(from: defaults)
        selectedCalendarIDs = settings.selectedCalendarIDs
        let storedHours = min(max(settings.lookAheadHours, 0), Self.allowedDisplayDays.upperBound * 24)
        lookAheadHours = ((storedHours + 23) / 24) * 24
        showsCurrentEvent = settings.showsCurrentEvent
        showsAllDayEvents = settings.showsAllDayEvents ?? true
        // Retire the app's former overrides without changing global preferences.
        defaults.removeObject(forKey: "appearance")
        defaults.removeObject(forKey: "appLanguage")
        defaults.removeObject(forKey: "AppleLanguages")
        persist()
    }

    /// An empty selection means every calendar is shown.
    func isCalendarSelected(_ id: String) -> Bool {
        selectedCalendarIDs.isEmpty || selectedCalendarIDs.contains(id)
    }

    /// Toggles one calendar. The implicit "all calendars" selection is made
    /// explicit first, and the last selected calendar cannot be turned off.
    func toggleCalendar(_ id: String, availableIDs: [String]) {
        var selection = selectedCalendarIDs.isEmpty ? Set(availableIDs) : selectedCalendarIDs
        if selection.contains(id) {
            guard selection.count > 1 else { return }
            selection.remove(id)
        } else {
            selection.insert(id)
        }
        // One assignment means one persist and one refresh.
        selectedCalendarIDs = selection
    }

    private func persist() {
        let settings = StoredSettings(
            selectedCalendarIDs: selectedCalendarIDs,
            lookAheadHours: lookAheadHours,
            showsCurrentEvent: showsCurrentEvent,
            showsAllDayEvents: showsAllDayEvents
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
        return StoredSettings(
            selectedCalendarIDs: Set(defaults.stringArray(forKey: Key.selectedCalendarIDs) ?? []),
            lookAheadHours: lookAhead == 0 ? 24 : lookAhead,
            showsCurrentEvent: defaults.object(forKey: Key.showsCurrentEvent) == nil
                ? true
                : defaults.bool(forKey: Key.showsCurrentEvent)
        )
    }
}
