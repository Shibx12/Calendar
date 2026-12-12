import Foundation
import XCTest
@testable import CalendarBar

@MainActor
final class PreferencesTests: XCTestCase {
    func testLookAheadDefaultsToTwentyFourHours() {
        let suiteName = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = Preferences(defaults: defaults)

        XCTAssertEqual(preferences.lookAheadHours, 24)
        XCTAssertTrue(preferences.showsCurrentEvent)
        XCTAssertTrue(preferences.showsAllDayEvents)
    }

    func testAllDayEventVisibilityPersists() {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        preferences.showsAllDayEvents = false
        XCTAssertFalse(Preferences(defaults: defaults).showsAllDayEvents)
        preferences.showsAllDayEvents = true
        XCTAssertTrue(Preferences(defaults: defaults).showsAllDayEvents)
    }

    func testCurrentEventVisibilityPersists() {
        let suiteName = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = Preferences(defaults: defaults)
        preferences.showsCurrentEvent = false

        XCTAssertFalse(Preferences(defaults: defaults).showsCurrentEvent)
    }

    func testDisplayRangePersists() {
        let suiteName = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = Preferences(defaults: defaults)
        preferences.displayRangeDays = 2

        let restored = Preferences(defaults: defaults)
        XCTAssertEqual(restored.displayRangeDays, 2)
        XCTAssertEqual(restored.lookAheadHours, 48)
    }

    func testDisplayDaysConvertToSharedRangeAndClamp() {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        for days in 0...14 {
            preferences.displayRangeDays = days
            XCTAssertEqual(preferences.lookAheadHours, days * 24)
            XCTAssertEqual(Preferences(defaults: defaults).displayRangeDays, days)
        }
        preferences.displayRangeDays = -1
        XCTAssertEqual(preferences.lookAheadHours, 0)
        preferences.displayRangeDays = 100
        XCTAssertEqual(preferences.lookAheadHours, 14 * 24)
    }

    func testLegacyPartialDayRoundsUpToWholeDay() {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(25, forKey: "lookAheadHours")
        let preferences = Preferences(defaults: defaults)
        XCTAssertEqual(preferences.displayRangeDays, 2)
        XCTAssertEqual(preferences.lookAheadHours, 48)
    }

    func testRetiredAppearanceAndLanguageOverridesAreRemoved() throws {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("dark", forKey: "appearance")
        defaults.set("zh-Hans", forKey: "appLanguage")
        defaults.set(["zh-Hans"], forKey: "AppleLanguages")

        _ = Preferences(defaults: defaults)

        let domain = try XCTUnwrap(defaults.persistentDomain(forName: suite))
        XCTAssertNil(domain["appearance"])
        XCTAssertNil(domain["appLanguage"])
        XCTAssertNil(domain["AppleLanguages"])
        let data = try XCTUnwrap(defaults.data(forKey: "appSettings.v1"))
        let stored = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(stored["appearance"])
        XCTAssertNil(stored["appLanguage"])
    }

    func testMergedRangePreservesExistingVersionedLookAhead() throws {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let oldSettings: [String: Any] = [
            "schemaVersion": 1, "selectedCalendarIDs": ["work"],
            "lookAheadHours": 72, "upcomingWhileCurrentHours": 24,
            "showsCurrentEvent": false, "appearance": "dark", "appLanguage": "en"
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: oldSettings), forKey: "appSettings.v1")

        let preferences = Preferences(defaults: defaults)
        XCTAssertTrue(preferences.showsAllDayEvents)
        XCTAssertEqual(preferences.lookAheadHours, 72)
        XCTAssertEqual(preferences.selectedCalendarIDs, ["work"])
        XCTAssertFalse(preferences.showsCurrentEvent)
        XCTAssertEqual(Preferences(defaults: defaults).lookAheadHours, 72)
    }

    func testLegacyKeysMigrateIntoVersionedSettings() {
        let suiteName = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["work"], forKey: "selectedCalendarIDs")
        defaults.set(48, forKey: "lookAheadHours")
        defaults.set(false, forKey: "showsCurrentEvent")

        let preferences = Preferences(defaults: defaults)

        XCTAssertEqual(preferences.selectedCalendarIDs, ["work"])
        XCTAssertEqual(preferences.lookAheadHours, 48)
        XCTAssertFalse(preferences.showsCurrentEvent)
        XCTAssertNotNil(defaults.data(forKey: "appSettings.v1"))
    }

    func testTogglingFromImplicitAllSelectionDeselectsOnlyThatCalendar() {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        XCTAssertTrue(preferences.isCalendarSelected("home"))

        preferences.toggleCalendar("home", availableIDs: ["home", "work", "school"])

        XCTAssertEqual(preferences.selectedCalendarIDs, ["work", "school"])
        XCTAssertFalse(preferences.isCalendarSelected("home"))
        preferences.toggleCalendar("home", availableIDs: ["home", "work", "school"])
        XCTAssertEqual(preferences.selectedCalendarIDs, ["home", "work", "school"])
    }

    func testLastSelectedCalendarCannotBeDeselected() {
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        preferences.selectedCalendarIDs = ["work"]

        preferences.toggleCalendar("work", availableIDs: ["home", "work"])

        XCTAssertEqual(preferences.selectedCalendarIDs, ["work"])
    }
}
