import Foundation
import XCTest
@testable import CalendarBar

private actor StubCalendarRepository: CalendarRepository {
    let snapshot: CalendarSnapshot
    private(set) var requestedSelection: Set<String> = []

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
    }
}
