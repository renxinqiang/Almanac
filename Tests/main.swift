// 验证农历/节气/除夕、调休 JSON、会议链接提取、倒数日边界与菜单栏文案。
import Foundation

var failures = 0
func check(_ ok: Bool, _ message: String) {
    print(ok ? "  ok   \(message)" : "  FAIL \(message)")
    if !ok { failures += 1 }
}

print("Lunar & Solar Terms")
let cny = Lunar.lunar(year: 2026, month: 2, day: 17)
check(cny.ganzhi == "丙午" && cny.zodiac == "马", "2026 春节为丙午马年（实得：\(cny.ganzhi)\(cny.zodiac)）")
check(cny.month == 1 && cny.day == 1 && cny.shortName == "正月", "2026-02-17 为正月初一")
check(Lunar.festival(year: 2026, month: 2, day: 17) == "春节", "识别春节")
check(Lunar.festival(year: 2026, month: 2, day: 16) == "除夕", "识别除夕")
check(Lunar.festival(year: 2026, month: 9, day: 25) == "中秋", "识别 2026 中秋")
check(Lunar.solarTerm(year: 2026, month: 2, day: 18) == "雨水", "识别 2026 雨水（修正表）")
check(Lunar.solarTerm(year: 2026, month: 4, day: 5) == "清明", "识别 2026 清明")
check(Lunar.solarTerm(year: 2026, month: 12, day: 7) == "大雪", "识别 2026 大雪")

print("CalendarGrid")
let cells = CalendarGrid.cells(for: YearMonth(year: 2026, month: 12))
check(cells.count == 42, "月历固定 42 格")
check(cells.first?.day.isoWeekday == 1, "第一格是星期一")
check(cells.filter(\.inMonth).count == 31, "12 月共 31 天")
check(YearMonth(year: 2026, month: 1).shifted(by: -1) == YearMonth(year: 2025, month: 12), "跨年向前翻月")
check(YearMonth(year: 2026, month: 12).shifted(by: 1) == YearMonth(year: 2027, month: 1), "跨年向后翻月")

print("Holiday JSON")
let data2026 = try Data(contentsOf: URL(fileURLWithPath: "Resources/holidays/2026.json"))
let y2026 = try JSONDecoder().decode(HolidayYear.self, from: data2026)
let map2026 = Dictionary(uniqueKeysWithValues: y2026.days.map { ($0.date, $0) })
check(map2026["2026-02-14"]?.isOffDay == false, "2026-02-14 春节调休补班")
check(map2026["2026-02-17"]?.isOffDay == true, "2026-02-17 春节放假")
let data2027 = try Data(contentsOf: URL(fileURLWithPath: "Resources/holidays/2027.json"))
let y2027 = try JSONDecoder().decode(HolidayYear.self, from: data2027)
check(!y2027.days.isEmpty, "2027 节假日 JSON 可正常解析")

print("Meetings")
check(Meetings.link(in: ["请点击 https://meeting.tencent.com/dm/abc123 入会"])?.host == "meeting.tencent.com", "提取腾讯会议链接")
check(Meetings.link(in: [nil, "飞书 https://vc.feishu.cn/j/999"])?.host == "vc.feishu.cn", "提取飞书会议链接")
check(Meetings.link(in: ["https://us02web.zoom.us/j/123456"])?.host == "us02web.zoom.us", "提取 Zoom 子域名链接")
check(Meetings.link(in: ["文档 https://example.com/doc"]) == nil, "忽略普通网页链接")

print("Countdowns")
let dec7 = DayKey(year: 2026, month: 12, day: 7)
let payday15 = CountdownItem(title: "发薪日", rule: .monthly, year: 2026, month: 12, day: 15)
check(payday15.daysRemaining(from: dec7) == 8, "每月 15 日从 12/7 算还有 8 天")
check(payday15.daysRemaining(from: DayKey(year: 2026, month: 12, day: 15)) == 0, "发薪日当天返回 0")
check(payday15.nextOccurrence(from: DayKey(year: 2026, month: 12, day: 20)) == DayKey(year: 2027, month: 1, day: 15), "跨年滚动到下月发薪日")
let payday31 = CountdownItem(title: "月底账单", rule: .monthly, year: 2026, month: 1, day: 31)
check(payday31.nextOccurrence(from: DayKey(year: 2026, month: 2, day: 1)) == DayKey(year: 2026, month: 2, day: 28), "小月 31 日自动贴合 2 月 28 日")
let anni = CountdownItem(title: "纪念日", rule: .yearly, year: 2020, month: 5, day: 20)
check(anni.nextOccurrence(from: dec7) == DayKey(year: 2027, month: 5, day: 20), "每年重复滚到明年")
let past = CountdownItem(title: "发布日", rule: .once, year: 2026, month: 12, day: 1)
check(past.daysRemaining(from: dec7) == -6 && past.statusLabel(from: dec7) == "已过 6 天", "一次性日期过期提示")

print("MenuBarFormatter")
let now = Date(timeIntervalSince1970: 1_796_630_400)
let soon = CalendarEvent(
    id: "1", title: "产品周会讨论", startDate: now.addingTimeInterval(12 * 60),
    endDate: now.addingTimeInterval(42 * 60), isAllDay: false, calendarTitle: "工作",
    colorHex: 0x0A84FF, meetingURL: URL(string: "https://meeting.tencent.com/dm/1")
)
check(MenuBarFormatter.countdownLabel(for: soon, now: now) == "12分钟后 产品周会讨论", "12 分钟后会议倒计时")
let ongoing = CalendarEvent(
    id: "2", title: "需求评审", startDate: now.addingTimeInterval(-3 * 60),
    endDate: now.addingTimeInterval(27 * 60), isAllDay: false, calendarTitle: "工作",
    colorHex: 0x0A84FF, meetingURL: nil
)
check(MenuBarFormatter.countdownLabel(for: ongoing, now: now) == "会议中 需求评审", "开始 3 分钟内提示会议中")
let far = CalendarEvent(
    id: "3", title: "晚间同步", startDate: now.addingTimeInterval(90 * 60),
    endDate: now.addingTimeInterval(120 * 60), isAllDay: false, calendarTitle: "工作",
    colorHex: 0x0A84FF, meetingURL: nil
)
check(MenuBarFormatter.countdownLabel(for: far, now: now) == nil, "超过 60 分钟不占菜单栏")

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
