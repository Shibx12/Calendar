import Foundation
import XCTest
@testable import CalendarBar

final class MeetingLinkParserTests: XCTestCase {
    func testFindsMeetingLinkInNotesAfterIgnoringOrdinaryURL() {
        let result = MeetingLinkParser.firstMeetingURL(
            explicitURL: URL(string: "https://example.com/agenda"),
            location: nil,
            notes: "Join at https://meet.google.com/abc-defg-hij"
        )

        XCTAssertEqual(result?.absoluteString, "https://meet.google.com/abc-defg-hij")
    }

    func testAcceptsVendorSubdomainsAndNativeSchemes() {
        XCTAssertTrue(MeetingLinkParser.isMeetingURL(URL(string: "https://us02web.zoom.us/j/123")!))
        XCTAssertTrue(MeetingLinkParser.isMeetingURL(URL(string: "msteams://teams.microsoft.com/l/meetup-join/123")!))
    }

    func testRejectsDeceptiveOrUnrelatedHosts() {
        XCTAssertFalse(MeetingLinkParser.isMeetingURL(URL(string: "https://zoom.us.example.com/j/123")!))
        XCTAssertFalse(MeetingLinkParser.isMeetingURL(URL(string: "https://example.com/meet")!))
    }

    func testExplicitMeetingURLWinsOverNotes() {
        let result = MeetingLinkParser.firstMeetingURL(
            explicitURL: URL(string: "https://zoom.us/j/1"),
            location: "https://teams.microsoft.com/l/2",
            notes: "https://meet.google.com/abc-defg-hij"
        )

        XCTAssertEqual(result?.absoluteString, "https://zoom.us/j/1")
    }

    func testLocationLinkWinsOverNotesLink() {
        let result = MeetingLinkParser.firstMeetingURL(
            explicitURL: nil,
            location: "Room 4 / https://teams.microsoft.com/l/meetup-join/2",
            notes: "Backup: https://meet.google.com/abc-defg-hij"
        )

        XCTAssertEqual(result?.absoluteString, "https://teams.microsoft.com/l/meetup-join/2")
    }

    func testFirstMeetingLinkIsChosenAmongSeveralLinks() {
        let result = MeetingLinkParser.firstMeetingURL(
            explicitURL: nil,
            location: nil,
            notes: "Docs https://example.com then HTTPS://US02WEB.ZOOM.US/j/9 or https://meet.google.com/x"
        )

        XCTAssertEqual(result?.host?.lowercased(), "us02web.zoom.us")
    }

    func testPrefilterSkipsTextWithoutMeetingMarkers() {
        XCTAssertFalse(MeetingLinkParser.mightContainMeetingLink("Agenda: https://example.com/doc"))
        XCTAssertTrue(MeetingLinkParser.mightContainMeetingLink("Dial in via ZOOM.US/j/123"))
        XCTAssertTrue(MeetingLinkParser.mightContainMeetingLink("zoommtg://zoom.us/join?confno=1"))
        XCTAssertNil(MeetingLinkParser.firstMeetingURL(
            explicitURL: nil,
            location: "Room 4",
            notes: "Agenda: https://example.com/doc"
        ))
    }
}
