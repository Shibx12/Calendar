import XCTest
@testable import CalendarBar

final class TimelineFormatterTests: XCTestCase {
    func testMinutesRoundUpToNextWholeMinute() {
        XCTAssertEqual(TimelineFormatter.minutes(from: 1), 1)
        XCTAssertEqual(TimelineFormatter.minutes(from: 60), 1)
        XCTAssertEqual(TimelineFormatter.minutes(from: 61), 2)
    }

    func testCompactDurationUsesHoursWhenUseful() {
        XCTAssertEqual(TimelineFormatter.compactDuration(0), "now")
        XCTAssertEqual(TimelineFormatter.compactDuration(87 * 60), "1h 27m")
        XCTAssertEqual(TimelineFormatter.compactDuration(120 * 60), "2h")
    }

    func testNegativeDurationsDoNotProduceNegativeMinutes() {
        XCTAssertEqual(TimelineFormatter.compactDuration(-5), "now")
    }

    func testMenuBarDurationMatchesRequestedWording() {
        XCTAssertEqual(TimelineFormatter.menuBarDuration(87 * 60), "87m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(88 * 60), "88m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(60), "1m")
    }

    func testMenuBarDurationSwitchesToHoursAfterNinetyMinutes() {
        XCTAssertEqual(TimelineFormatter.menuBarDuration(90 * 60), "90m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(91 * 60), "1h 31m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(123 * 60), "2h 3m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(121 * 60), "2h 1m")
        XCTAssertEqual(TimelineFormatter.menuBarDuration(120 * 60), "2h")
    }

    func testAllDayMenuBarLabelUsesOnlyItsTitle() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "all-day",
            title: "全天计划",
            startDate: now.addingTimeInterval(-8 * 3_600),
            endDate: now.addingTimeInterval(16 * 3_600),
            isAllDay: true
        )

        XCTAssertEqual(TimelineFormatter.relativeLabel(for: event, now: now), "全天计划")
    }

    func testUpcomingAllDayLabelUsesOnlyItsTitle() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "tomorrow", title: "Dunkin charles river",
            startDate: now.addingTimeInterval(3_600 + 27 * 60),
            endDate: now.addingTimeInterval(25 * 3_600), isAllDay: true
        )
        XCTAssertEqual(TimelineFormatter.relativeLabel(for: event, now: now),
                       "Dunkin charles river")
    }

    func testAllDayLabelSchedulesOnlyEventBoundaries() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        for start in [now.addingTimeInterval(-3_600), now.addingTimeInterval(80)] {
            let event = CalendarEvent(id: "all-day", title: "Event", startDate: start,
                                      endDate: now.addingTimeInterval(3_620), isAllDay: true)
            XCTAssertEqual(StatusUpdatePlanner.nextUpdateDate(events: [event], menuEvents: [event],
                                                              now: now, lookAheadHours: 24),
                           start > now ? start : event.endDate)
        }
    }

    func testFutureAllDaySchedulesDisplayRangeEntry() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(id: "future", title: "Event",
                                  startDate: now.addingTimeInterval(90_000),
                                  endDate: now.addingTimeInterval(180_000), isAllDay: true)
        XCTAssertEqual(StatusUpdatePlanner.nextUpdateDate(events: [event], menuEvents: [],
                                                          now: now, lookAheadHours: 24),
                       now.addingTimeInterval(3_600.5))
    }

    func testSingleMenuBarEventAllowsFortyTitleCharacters() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "single",
            title: "123456789012345678901234567890123456789012345",
            startDate: now,
            endDate: now.addingTimeInterval(3_600),
            isAllDay: true
        )

        let limit = TimelineFormatter.menuBarTitleLimit(eventCount: 1)

        XCTAssertEqual(limit, 40)
        XCTAssertEqual(
            TimelineFormatter.relativeLabel(for: event, now: now, titleLimit: limit),
            "123456789012345678901234567890123456789…"
        )
    }

    func testMultipleMenuBarEventsLimitEachTitleToTwentyFiveCharacters() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "multiple",
            title: "123456789012345678901234567890",
            startDate: now,
            endDate: now.addingTimeInterval(3_600),
            isAllDay: true
        )

        let limit = TimelineFormatter.menuBarTitleLimit(eventCount: 2)

        XCTAssertEqual(limit, 25)
        XCTAssertEqual(
            TimelineFormatter.relativeLabel(for: event, now: now, titleLimit: limit),
            "123456789012345678901234…"
        )
    }

    func testStatusUpdatePlannerUsesNextVisibleMinuteBoundary() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let event = CalendarEvent(
            id: "upcoming",
            title: "散步",
            startDate: now.addingTimeInterval(87 * 60 + 20),
            endDate: now.addingTimeInterval(2 * 3_600)
        )

        let nextDate = StatusUpdatePlanner.nextUpdateDate(
            events: [event],
            menuEvents: [event],
            now: now,
            lookAheadHours: 24
        )

        XCTAssertEqual(nextDate, now.addingTimeInterval(20))
    }
}
