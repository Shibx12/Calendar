import Foundation

enum MeetingLinkParser {
    private static let meetingHosts = [
        "zoom.us",
        "teams.microsoft.com",
        "teams.live.com",
        "meet.google.com",
        "webex.com",
        "whereby.com",
        "around.co",
        "gotomeeting.com",
        "bluejeans.com",
        "ringcentral.com",
        "chime.aws",
        "8x8.vc",
        "meet.jit.si",
        "facetime.apple.com",
        "meeting.tencent.com",
        "tencentmeeting.com",
        "voovmeeting.com",
        "vc.feishu.cn",
        "meetings.feishu.cn",
        "meeting.dingtalk.com"
    ]

    private static let meetingSchemes = [
        "zoommtg",
        "msteams"
    ]

    static func firstMeetingURL(
        explicitURL: URL?,
        location: String?,
        notes: String?
    ) -> URL? {
        if let explicitURL, isMeetingURL(explicitURL) {
            return explicitURL
        }
        return firstMeetingLink(in: location) ?? firstMeetingLink(in: notes)
    }

    static func isMeetingURL(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        if meetingSchemes.contains(scheme) {
            return true
        }
        guard scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else {
            return false
        }
        return meetingHosts.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    /// Compiling a detector is expensive and this runs for every event on
    /// every refresh. Matching on a shared instance is thread-safe.
    private static let linkDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    /// Every accepted URL contains one of these lowercase ASCII markers, so
    /// text without any of them cannot hold a meeting link.
    private static let markers: [[UInt8]] = (meetingHosts + meetingSchemes.map { "\($0):" })
        .map { Array($0.utf8) }

    /// Most notes contain no meeting link at all, and invitation notes can be
    /// long. An ASCII byte scan is about 20x cheaper than the data detector
    /// (measured on a 2 KB note), so the detector only runs on text that could
    /// match, and stops at the first meeting link.
    private static func firstMeetingLink(in text: String?) -> URL? {
        guard let text, !text.isEmpty, mightContainMeetingLink(text),
              let detector = linkDetector else {
            return nil
        }
        var result: URL?
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        detector.enumerateMatches(in: text, options: [], range: range) { match, _, stop in
            guard let url = match?.url, isMeetingURL(url) else { return }
            result = url
            stop.pointee = true
        }
        return result
    }

    /// Case-insensitive for ASCII, which covers every marker. Foundation's
    /// case-insensitive `range(of:)` is slower than the detector itself.
    static func mightContainMeetingLink(_ text: String) -> Bool {
        let bytes = text.utf8.map { $0 >= 65 && $0 <= 90 ? $0 | 0x20 : $0 }
        return markers.contains { contains(bytes, $0) }
    }

    private static func contains(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard let first = needle.first, needle.count <= haystack.count else { return false }
        let last = haystack.count - needle.count
        var index = 0
        while index <= last {
            if haystack[index] == first {
                var offset = 1
                while offset < needle.count, haystack[index + offset] == needle[offset] {
                    offset += 1
                }
                if offset == needle.count { return true }
            }
            index += 1
        }
        return false
    }
}
