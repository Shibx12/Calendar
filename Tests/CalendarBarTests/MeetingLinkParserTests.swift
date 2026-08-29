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
}
