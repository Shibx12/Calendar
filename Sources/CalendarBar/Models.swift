import Foundation

enum AppLayout {
    static let popoverWidth: CGFloat = 300
    static let pageFooterHeight: CGFloat = 34
}

struct EventColor: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    static let accent = EventColor(red: 0, green: 0.48, blue: 1, alpha: 1)
}

struct CalendarEvent: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarID: String
    let calendarItemIdentifier: String
    let calendarTitle: String
    let calendarColor: EventColor
    let location: String?
    let meetingURL: URL?
    let calendarAlarmDates: [Date]

    init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarID: String = "test-calendar",
        calendarItemIdentifier: String? = nil,
        calendarTitle: String = "Calendar",
        calendarColor: EventColor = .accent,
        location: String? = nil,
        meetingURL: URL? = nil,
        calendarAlarmDates: [Date] = []
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarID = calendarID
        self.calendarItemIdentifier = calendarItemIdentifier ?? id
        self.calendarTitle = calendarTitle
        self.calendarColor = calendarColor
        self.location = location
        self.meetingURL = meetingURL
        self.calendarAlarmDates = calendarAlarmDates
    }

    /// Chronological order shared by the repository and the selectors.
    static func startsBefore(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.startDate == rhs.startDate { return lhs.endDate < rhs.endDate }
        return lhs.startDate < rhs.startDate
    }
}

enum AppleCalendarLink {
    /// `yyyyMMdd'T'HHmmss'Z'` in UTC. A value-type format style avoids
    /// building a DateFormatter on every click.
    private static let occurrenceFormat = Date.ISO8601FormatStyle(
        dateSeparator: .omitted,
        timeSeparator: .omitted
    )

    static func eventURL(for event: CalendarEvent) -> URL? {
        guard !event.calendarItemIdentifier.isEmpty else { return nil }

        var components = URLComponents()
        components.scheme = "ical"
        components.host = "ekevent"
        components.path = "/\(event.startDate.formatted(occurrenceFormat))/\(event.calendarItemIdentifier)"
        components.queryItems = [
            URLQueryItem(name: "method", value: "show"),
            URLQueryItem(name: "options", value: "more")
        ]
        return components.url
    }

    static func dayURL(for event: CalendarEvent) -> URL? {
        URL(string: "calshow:\(event.startDate.timeIntervalSinceReferenceDate)")
    }
}

struct CalendarChoice: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let color: EventColor
    let source: String
}

struct CalendarSnapshot: Equatable, Sendable {
    let calendars: [CalendarChoice]
    let events: [CalendarEvent]
}

struct DayEvents: Identifiable, Equatable, Sendable {
    let day: Date
    let events: [CalendarEvent]
    var id: Date { day }
}

enum CalendarAccess: Equatable, Sendable {
    case unknown
    case denied
    case granted
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }

    func menuBarTruncated(to limit: Int) -> String {
        guard count > limit else { return self }
        return String(prefix(max(1, limit - 1))) + "…"
    }
}

enum TimelineFormatter {
    static func menuBarTitleLimit(eventCount: Int) -> Int {
        eventCount > 1 ? 25 : 40
    }

    static func minutes(from interval: TimeInterval) -> Int {
        max(0, Int(ceil(interval / 60)))
    }

    static func compactDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = minutes(from: interval)
        if totalMinutes < 1 { return L10n.text("duration.now") }
        if totalMinutes < 60 {
            return L10n.format("duration.minutes", Int64(totalMinutes))
        }

        let hours = totalMinutes / 60
        let remaining = totalMinutes % 60
        if remaining == 0 {
            return L10n.format("duration.hours", Int64(hours))
        }
        return L10n.format(
            "duration.hours_minutes",
            Int64(hours),
            Int64(remaining)
        )
    }

    static func menuBarDuration(_ interval: TimeInterval) -> String {
        let value = minutes(from: interval)
        if value > 90 {
            let hours = value / 60
            let remainingMinutes = value % 60
            guard remainingMinutes > 0 else {
                return L10n.format("duration.hours", Int64(hours))
            }
            return L10n.format(
                "duration.hours_minutes",
                Int64(hours),
                Int64(remainingMinutes)
            )
        }
        return L10n.format("duration.minutes", Int64(value))
    }

    static func relativeLabel(
        for event: CalendarEvent,
        now: Date,
        titleLimit: Int = 40
    ) -> String {
        let title = event.title.menuBarTruncated(to: titleLimit)
        if event.isAllDay { return title }
        if event.startDate <= now, event.endDate > now {
            return L10n.format(
                "event.remaining_format",
                title,
                menuBarDuration(event.endDate.timeIntervalSince(now))
            )
        }
        return L10n.format(
            "event.upcoming_format",
            title,
            menuBarDuration(event.startDate.timeIntervalSince(now))
        )
    }
}
