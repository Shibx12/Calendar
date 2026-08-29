import AppKit
import OSLog

@MainActor
final class EventActionHandler {
    private let logger = Logger(subsystem: "com.benjamin.CalendarBar", category: "event-actions")

    func openEvent(_ event: CalendarEvent) {
        if let url = AppleCalendarLink.eventURL(for: event), NSWorkspace.shared.open(url) {
            return
        }
        if let fallbackURL = AppleCalendarLink.dayURL(for: event) {
            NSWorkspace.shared.open(fallbackURL)
        }
    }

    func joinMeeting(_ url: URL) {
        guard MeetingLinkParser.isMeetingURL(url) else {
            logger.error("Rejected non-meeting URL")
            return
        }
        guard NSWorkspace.shared.open(url) else {
            logger.error("Unable to open meeting URL for host \(url.host ?? "custom-scheme", privacy: .public)")
            return
        }
        logger.info("Opened meeting URL for host \(url.host ?? "custom-scheme", privacy: .public)")
    }
}
