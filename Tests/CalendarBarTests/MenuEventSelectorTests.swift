import XCTest
@testable import CalendarBar

final class MenuEventSelectorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    func testAllDayCurrentAndUpcomingUseRequestedOrder() {
        let allDay = event(
            id: "all-day",
            start: now.addingTimeInterval(-8 * 3_600),
            end: now.addingTimeInterval(16 * 3_600),
            isAllDay: true
        )
        let current = event(
            id: "current",
            start: now.addingTimeInterval(-20 * 60),
            end: now.addingTimeInterval(40 * 60)
        )
        let upcoming = event(
            id: "upcoming",
            start: now.addingTimeInterval(60 * 60),
            end: now.addingTimeInterval(2 * 3_600)
        )

        let selection = MenuEventSelector.select(
            from: [upcoming, current, allDay],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: true
        )

        XCTAssertEqual(selection.map(\.id), ["all-day", "current", "upcoming"])
    }

    func testAllDayAndUpcomingRemainWhenCurrentEventsAreHidden() {
        let allDay = event(
            id: "all-day",
            start: now.addingTimeInterval(-8 * 3_600),
            end: now.addingTimeInterval(16 * 3_600),
            isAllDay: true
        )
        let current = event(
            id: "current",
            start: now.addingTimeInterval(-20 * 60),
            end: now.addingTimeInterval(40 * 60)
        )
        let upcoming = event(
            id: "upcoming",
            start: now.addingTimeInterval(60 * 60),
            end: now.addingTimeInterval(2 * 3_600)
        )

        let selection = MenuEventSelector.select(
            from: [current, upcoming, allDay],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: false
        )

        XCTAssertEqual(selection.map(\.id), ["all-day", "upcoming"])
    }

    func testFutureAllDayEventAppearsWithinDisplayRange() {
        let tomorrow = event(
            id: "tomorrow",
            start: now.addingTimeInterval(8 * 3_600),
            end: now.addingTimeInterval(32 * 3_600),
            isAllDay: true
        )

        let selection = MenuEventSelector.select(
            from: [tomorrow],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: true
        )

        XCTAssertEqual(selection.map(\.id), ["tomorrow"])
    }

    func testUpcomingEventUsesSameRangeWhileCurrentEventIsDisplayed() {
        let current = event(
            id: "current",
            start: now.addingTimeInterval(-20 * 60),
            end: now.addingTimeInterval(40 * 60)
        )
        let upcoming = event(
            id: "upcoming",
            start: now.addingTimeInterval(6 * 3_600),
            end: now.addingTimeInterval(7 * 3_600)
        )

        let selection = MenuEventSelector.select(
            from: [current, upcoming],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: true
        )

        XCTAssertEqual(selection.map(\.id), ["current", "upcoming"])
    }

    func testUpcomingEventAppearsAfterCurrentEventEnds() {
        let current = event(
            id: "ended-current",
            start: now.addingTimeInterval(-2 * 3_600),
            end: now.addingTimeInterval(-60)
        )
        let upcoming = event(
            id: "upcoming",
            start: now.addingTimeInterval(6 * 3_600),
            end: now.addingTimeInterval(7 * 3_600)
        )

        let selection = MenuEventSelector.select(
            from: [current, upcoming],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: true
        )

        XCTAssertEqual(selection.map(\.id), ["upcoming"])
    }

    func testMultipleOverlappingCurrentEventsAreAllIncluded() {
        let first = event(
            id: "first-current",
            start: now.addingTimeInterval(-40 * 60),
            end: now.addingTimeInterval(20 * 60)
        )
        let second = event(
            id: "second-current",
            start: now.addingTimeInterval(-10 * 60),
            end: now.addingTimeInterval(50 * 60)
        )
        let upcoming = event(
            id: "upcoming",
            start: now.addingTimeInterval(2 * 3_600),
            end: now.addingTimeInterval(3 * 3_600)
        )

        let selection = MenuEventSelector.select(
            from: [second, upcoming, first],
            now: now,
            lookAheadHours: 24,
            includesCurrentTimedEvent: true
        )

        XCTAssertEqual(
            selection.map(\.id),
            ["first-current", "second-current", "upcoming"]
        )
    }

    func testAllDayToggleHidesCurrentAndFutureAllDayEvents() {
        let events = [
            event(id: "today", start: now.addingTimeInterval(-3_600), end: now.addingTimeInterval(3_600), isAllDay: true),
            event(id: "tomorrow", start: now.addingTimeInterval(7_200), end: now.addingTimeInterval(90_000), isAllDay: true),
            event(id: "timed", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1_200))
        ]
        XCTAssertEqual(MenuEventSelector.select(from: events, now: now, lookAheadHours: 24,
                                               includesCurrentTimedEvent: true, includesAllDayEvents: false).map(\.id),
                       ["timed"])
    }

    func testAllDaySelectionExcludesEndedEventsAndRangeEndpoint() {
        let events = [
            event(id: "ended", start: now.addingTimeInterval(-86_400), end: now, isAllDay: true),
            event(id: "boundary", start: now.addingTimeInterval(86_400), end: now.addingTimeInterval(172_800), isAllDay: true)
        ]
        XCTAssertTrue(MenuEventSelector.select(from: events, now: now, lookAheadHours: 24,
                                               includesCurrentTimedEvent: true).isEmpty)
        XCTAssertEqual(MenuEventSelector.select(from: events, now: now, lookAheadHours: 48,
                                               includesCurrentTimedEvent: true).map(\.id), ["boundary"])
    }

    private func event(
        id: String,
        start: Date,
        end: Date,
        isAllDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: id,
            title: id,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        )
    }
}
