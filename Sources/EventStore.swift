import EventKit
import Foundation
import SwiftUI

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarTitle: String
    let colorHex: UInt32
    let meetingURL: URL?

    var color: Color {
        Color(
            red: Double((colorHex >> 16) & 0xFF) / 255,
            green: Double((colorHex >> 8) & 0xFF) / 255,
            blue: Double(colorHex & 0xFF) / 255
        )
    }

    func timeRangeText() -> String {
        if isAllDay { return "全天" }
        return "\(Self.timeFormatter.string(from: startDate))–\(Self.timeFormatter.string(from: endDate))"
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}

/// 菜单栏文案与会议倒计时格式化，纯函数方便单元测试。
enum MenuBarFormatter {
    static func countdownLabel(
        for event: CalendarEvent?,
        now: Date,
        windowMinutes: Int = 60
    ) -> String? {
        guard let event, !event.isAllDay else { return nil }
        let seconds = event.startDate.timeIntervalSince(now)
        let title = compactTitle(event.title, limit: 8)
        if seconds <= 0 {
            // 开会中：开始后 10 分钟内提醒入会，之后不再占菜单栏。
            guard now < event.endDate, -seconds <= 10 * 60 else { return nil }
            return "会议中 \(title)"
        }
        let minutes = Int(ceil(seconds / 60))
        guard minutes <= windowMinutes else { return nil }
        return "\(minutes)分钟后 \(title)"
    }

    static func barTitle(
        today: DayKey,
        now: Date,
        nextMeeting: CalendarEvent?,
        showLunar: Bool,
        showMeetingCountdown: Bool
    ) -> String {
        var parts = ["\(today.month)月\(today.day)日 周\(today.weekdayName)"]
        if showLunar {
            let l = Lunar.lunar(year: today.year, month: today.month, day: today.day)
            parts.append(l.shortName)
        }
        if showMeetingCountdown, let countdown = countdownLabel(for: nextMeeting, now: now) {
            parts.append("· \(countdown)")
        }
        return parts.joined(separator: " ")
    }

    private static func compactTitle(_ raw: String, limit: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit)) + "…"
    }
}

/// 用 EventKit 读取系统日历事件，供月历圆点、当日日程和会议倒计时使用。
@MainActor
final class EventStore: ObservableObject {
    static let shared = EventStore()

    enum AccessState: Equatable {
        case notDetermined
        case authorized
        case denied
    }

    @Published private(set) var access: AccessState = .notDetermined
    @Published private(set) var monthEvents: [DayKey: [CalendarEvent]] = [:]
    @Published private(set) var upcomingMeeting: CalendarEvent?
    @Published private(set) var now: Date = Date()
    @Published private(set) var today: DayKey = .today

    private let ekStore = EKEventStore()
    private var visibleMonth: YearMonth = .current
    private var timer: Timer?

    private init() {
        refreshAccessState()
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: ekStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }

        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func refreshAccessState() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            access = .authorized
            reload()
        case .notDetermined:
            access = .notDetermined
        default:
            access = .denied
        }
    }

    func requestAccess() {
        Task {
            let granted = (try? await ekStore.requestFullAccessToEvents()) ?? false
            access = granted ? .authorized : .denied
            if granted { reload() }
        }
    }

    func setVisibleMonth(_ ym: YearMonth) {
        visibleMonth = ym
        if access == .authorized { reloadMonth() }
    }

    func events(on day: DayKey) -> [CalendarEvent] {
        monthEvents[day] ?? []
    }

    func tick() {
        now = Date()
        let currentDay = DayKey(from: now)
        if currentDay != today {
            today = currentDay
            if access == .authorized { reload() }
        } else if access == .authorized {
            reloadUpcoming()
        }
    }

    func reload() {
        guard access == .authorized else { return }
        reloadMonth()
        reloadUpcoming()
    }

    private func reloadMonth() {
        let cells = CalendarGrid.cells(for: visibleMonth)
        guard let first = cells.first?.day, let last = cells.last?.day else { return }
        let start = first.date
        let end = last.adding(days: 1).date

        let predicate = ekStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = ekStore.events(matching: predicate)

        var grouped: [DayKey: [CalendarEvent]] = [:]
        let cal = Calendar(identifier: .gregorian)
        for ev in ekEvents {
            guard let startDate = ev.startDate, let endDate = ev.endDate else { continue }
            let item = convert(ev, startDate: startDate, endDate: endDate)
            // 跨天日程在每一天都展示（最多展开 42 天）
            let startDay = DayKey(from: startDate, calendar: cal)
            let adjustedEnd = ev.isAllDay ? endDate : endDate.addingTimeInterval(-1)
            let endDay = max(startDay, DayKey(from: adjustedEnd, calendar: cal))
            var cursor = max(startDay, first)
            let limit = min(endDay, last)
            while cursor <= limit {
                grouped[cursor, default: []].append(item)
                cursor = cursor.adding(days: 1)
            }
        }
        for key in grouped.keys {
            grouped[key]?.sort { a, b in
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return a.startDate < b.startDate
            }
        }
        monthEvents = grouped
    }

    private func reloadUpcoming() {
        let start = now.addingTimeInterval(-10 * 60)
        let end = now.addingTimeInterval(24 * 60 * 60)
        let predicate = ekStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        let candidates = ekStore.events(matching: predicate)
            .compactMap { ev -> CalendarEvent? in
                guard let s = ev.startDate, let e = ev.endDate, !ev.isAllDay, e > now else { return nil }
                return convert(ev, startDate: s, endDate: e)
            }
            .sorted { $0.startDate < $1.startDate }

        // 优先找 60 分钟内开始（或刚开 10 分钟内）的日程，有会议链接的更优先。
        let near = candidates.filter { $0.startDate.timeIntervalSince(now) <= 60 * 60 }
        upcomingMeeting = near.first(where: { $0.meetingURL != nil }) ?? near.first ?? candidates.first
    }

    private func convert(_ ev: EKEvent, startDate: Date, endDate: Date) -> CalendarEvent {
        let url = Meetings.link(in: [ev.url?.absoluteString, ev.location, ev.notes])
        let baseID = ev.eventIdentifier ?? UUID().uuidString
        return CalendarEvent(
            id: "\(baseID)_\(Int(startDate.timeIntervalSince1970))",
            title: ev.title?.isEmpty == false ? ev.title : "无标题日程",
            startDate: startDate,
            endDate: endDate,
            isAllDay: ev.isAllDay,
            calendarTitle: ev.calendar.title,
            colorHex: Self.hex(from: ev.calendar.cgColor),
            meetingURL: url
        )
    }

    private static func hex(from cgColor: CGColor?) -> UInt32 {
        guard let cgColor,
              let srgb = cgColor.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let c = srgb.components, c.count >= 3 else {
            return 0x0A84FF
        }
        let r = UInt32(max(0, min(1, c[0])) * 255)
        let g = UInt32(max(0, min(1, c[1])) * 255)
        let b = UInt32(max(0, min(1, c[2])) * 255)
        return (r << 16) | (g << 8) | b
    }
}
