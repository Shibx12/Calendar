import AppKit
@preconcurrency import EventKit
import Foundation

protocol CalendarRepository: Sendable {
    func authorizationStatus() async -> CalendarAccess
    func requestAccess() async -> CalendarAccess
    func fetchTimeline(
        now: Date,
        selectedCalendarIDs: Set<String>,
        dayCount: Int
    ) async throws -> CalendarSnapshot
}

actor EventKitCalendarRepository: CalendarRepository {
    private let store: EKEventStore

    init(store: EKEventStore = EKEventStore()) {
        self.store = store
    }

    func authorizationStatus() -> CalendarAccess {
        Self.mapAuthorizationStatus(EKEventStore.authorizationStatus(for: .event))
    }

    func requestAccess() async -> CalendarAccess {
        let granted: Bool
        if #available(macOS 14.0, *) {
            granted = (try? await store.requestFullAccessToEvents()) == true
        } else {
            granted = await withCheckedContinuation { continuation in
                store.requestAccess(to: .event) { allowed, _ in
                    continuation.resume(returning: allowed)
                }
            }
        }
        return granted ? .granted : .denied
    }

    func fetchTimeline(
        now: Date,
        selectedCalendarIDs: Set<String>,
        dayCount: Int
    ) throws -> CalendarSnapshot {
        let eventCalendars = store.calendars(for: .event)
        let choices = eventCalendars
            .map(Self.makeChoice)
            .sorted { lhs, rhs in
                if lhs.source == rhs.source {
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
                return lhs.source < rhs.source
            }

        let availableIDs = Set(eventCalendars.map(\.calendarIdentifier))
        let storedAvailable = selectedCalendarIDs.intersection(availableIDs)
        let effectiveIDs = storedAvailable.isEmpty ? availableIDs : storedAvailable
        let selectedCalendars = eventCalendars.filter {
            effectiveIDs.contains($0.calendarIdentifier)
        }

        let calendar = Calendar.autoupdatingCurrent
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: dayCount, to: start)
            ?? now.addingTimeInterval(TimeInterval(dayCount) * 86_400)
        let predicate = store.predicateForEvents(
            withStart: start,
            end: end,
            calendars: selectedCalendars
        )
        let events = store.events(matching: predicate)
            .map(Self.makeEvent)
            .sorted { lhs, rhs in
                if lhs.startDate == rhs.startDate { return lhs.endDate < rhs.endDate }
                return lhs.startDate < rhs.startDate
            }
        return CalendarSnapshot(calendars: choices, events: events)
    }

    private static func makeEvent(_ event: EKEvent) -> CalendarEvent {
        let title = event.title?
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? L10n.text("event.untitled")
        let location = event.location?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        return CalendarEvent(
            id: event.eventIdentifier
                ?? "\(event.calendar.calendarIdentifier)-\(event.startDate.timeIntervalSince1970)-\(title)",
            title: title,
            startDate: event.startDate,
            endDate: event.endDate,
            isAllDay: event.isAllDay,
            calendarID: event.calendar.calendarIdentifier,
            calendarItemIdentifier: event.calendarItemIdentifier,
            calendarTitle: event.calendar.title,
            calendarColor: EventColor(nsColor: NSColor(cgColor: event.calendar.cgColor)),
            location: location,
            meetingURL: MeetingLinkParser.firstMeetingURL(
                explicitURL: event.url,
                location: location,
                notes: event.notes
            ),
            calendarAlarmDates: (event.alarms ?? []).compactMap { alarm in
                guard alarm.structuredLocation == nil else { return nil }
                return alarm.absoluteDate
                    ?? event.startDate.addingTimeInterval(alarm.relativeOffset)
            }
        )
    }

    private static func makeChoice(_ calendar: EKCalendar) -> CalendarChoice {
        CalendarChoice(
            id: calendar.calendarIdentifier,
            title: calendar.title,
            color: EventColor(nsColor: NSColor(cgColor: calendar.cgColor)),
            source: calendar.source.title
        )
    }

    private static func mapAuthorizationStatus(_ status: EKAuthorizationStatus) -> CalendarAccess {
        switch status {
        case .authorized, .fullAccess:
            return .granted
        case .notDetermined:
            return .unknown
        case .denied, .restricted, .writeOnly:
            return .denied
        @unknown default:
            return .denied
        }
    }
}

extension EventColor {
    init(nsColor: NSColor?) {
        let color = (nsColor ?? .controlAccentColor).usingColorSpace(.sRGB)
            ?? .controlAccentColor
        self.init(
            red: Double(color.redComponent),
            green: Double(color.greenComponent),
            blue: Double(color.blueComponent),
            alpha: Double(color.alphaComponent)
        )
    }

    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(red),
            green: CGFloat(green),
            blue: CGFloat(blue),
            alpha: CGFloat(alpha)
        )
    }
}
