import Foundation

/// 从日程的链接、地点、备注里找会议入口。
enum Meetings {
    static let hosts = [
        "meeting.tencent.com", "voovmeeting.com", "zoom.us", "zoom.com.cn",
        "vc.feishu.cn", "meetings.feishu.cn", "vc.larksuite.com",
        "meeting.dingtalk.com", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com",
    ]

    private static let detector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func link(in texts: [String?]) -> URL? {
        for text in texts.compactMap({ $0 }) where !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                if let url = match.url, isMeeting(url) { return url }
            }
        }
        return nil
    }

    static func isMeeting(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
