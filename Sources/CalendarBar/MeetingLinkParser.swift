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
        var candidates: [URL] = []
        if let explicitURL {
            candidates.append(explicitURL)
        }
        candidates.append(contentsOf: links(in: location))
        candidates.append(contentsOf: links(in: notes))
        return candidates.first(where: isMeetingURL)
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

    private static func links(in text: String?) -> [URL] {
        guard let text, !text.isEmpty,
              let detector = try? NSDataDetector(
                types: NSTextCheckingResult.CheckingType.link.rawValue
              ) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, options: [], range: range).compactMap(\.url)
    }
}
