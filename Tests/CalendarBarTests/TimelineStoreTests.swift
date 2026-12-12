import Foundation
import XCTest
@testable import CalendarBar

private actor StubCalendarRepository: CalendarRepository {
    let snapshot: CalendarSnapshot
    private(set) var requestedSelection: Set<String> = []
    private(set) var requestedDayCount = 0

    init(snapshot: CalendarSnapshot) {
        self.snapshot = snapshot
    }

    func authorizationStatus() -> CalendarAccess { .granted }
    func requestAccess() -> CalendarAccess { .granted }

    func fetchTimeline(
        now: Date,
        selectedCalendarIDs: Set<String>,
        dayCount: Int
    ) -> CalendarSnapshot {
        requestedSelection = selectedCalendarIDs
        requestedDayCount = dayCount
        return snapshot
    }
}

private struct FixedDateProvider: DateProvider {
    let value: Date
    func now() -> Date { value }
}

@MainActor
final class TimelineStoreTests: XCTestCase {
    func testRefreshPublishesRepositorySnapshot() async {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "meeting",
            title: "Team meeting",
            startDate: now.addingTimeInterval(600),
            endDate: now.addingTimeInterval(2_400)
        )
        let snapshot = CalendarSnapshot(
            calendars: [
                CalendarChoice(id: "work", title: "Work", color: .accent, source: "iCloud")
            ],
            events: [event]
        )
        let repository = StubCalendarRepository(snapshot: snapshot)
        let suiteName = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let preferences = Preferences(defaults: defaults)
        preferences.selectedCalendarIDs = ["work"]
        let store = TimelineStore(
            repository: repository,
            preferences: preferences,
            dateProvider: FixedDateProvider(value: now)
        )

        store.refresh()
        while store.isRefreshing {
            try? await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertEqual(store.access, .granted)
        XCTAssertEqual(store.calendars, snapshot.calendars)
        XCTAssertEqual(store.weekEvents, [event])
        let requestedSelection = await repository.requestedSelection
        XCTAssertEqual(requestedSelection, ["work"])
        let requestedDays = await repository.requestedDayCount
        XCTAssertEqual(requestedDays, 15)
    }
    func testAllDayVisibilityUpdatesMenuWithoutRefetching() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(id: "all-day", title: "Event",
                                  startDate: now.addingTimeInterval(3_600),
                                  endDate: now.addingTimeInterval(90_000), isAllDay: true)
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        let store = TimelineStore(
            repository: StubCalendarRepository(snapshot: CalendarSnapshot(calendars: [], events: [event])),
            preferences: preferences, dateProvider: FixedDateProvider(value: now)
        )
        store.refresh()
        while store.isRefreshing { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(store.statusText, "Event")
        preferences.showsAllDayEvents = false
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(store.menuEvents.isEmpty)
        XCTAssertEqual(store.weekEvents, [event])
        preferences.showsAllDayEvents = true
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(store.menuEvents, [event])
    }

    func testDisplayRangeUpdatesDropdownAndMenuBarTogether() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let current = CalendarEvent(id: "current", title: "Current", startDate: now.addingTimeInterval(-600), endDate: now.addingTimeInterval(600))
        let upcoming = CalendarEvent(id: "upcoming", title: "Upcoming", startDate: now.addingTimeInterval(13 * 24 * 3600), endDate: now.addingTimeInterval((13 * 24 + 1) * 3600))
        let suite = "CalendarBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        let store = TimelineStore(
            repository: StubCalendarRepository(snapshot: CalendarSnapshot(calendars: [], events: [current, upcoming])),
            preferences: preferences, dateProvider: FixedDateProvider(value: now)
        )
        store.refresh()
        while store.isRefreshing { try await Task.sleep(for: .milliseconds(10)) }

        for rangeDays in [0, 14, 7, 0] {
            preferences.displayRangeDays = rangeDays
            try await Task.sleep(for: .milliseconds(30))
            XCTAssertEqual(store.displayRangeEnd, now.addingTimeInterval(TimeInterval(rangeDays * 24 * 3600)))
            let expected = rangeDays == 14 ? ["current", "upcoming"] : ["current"]
            XCTAssertEqual(store.menuEvents.map(\.id), expected)
            let calendar = Calendar.autoupdatingCurrent
            let days = Set(store.weekEvents.map { calendar.startOfDay(for: $0.startDate) }).sorted()
            let dropdown = days.flatMap {
                PopoverEventSelector.events(on: $0, from: store.weekEvents, now: now, until: store.displayRangeEnd, calendar: calendar)
            }
            XCTAssertEqual(dropdown.map(\.id), expected)
        }
    }

}
