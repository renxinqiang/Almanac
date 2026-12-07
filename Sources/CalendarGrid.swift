import Foundation

/// 仅表示公历“哪一天”，不带时分秒，避免时区和夏令时带来的偏移。
struct DayKey: Hashable, Comparable, Codable {
    let year: Int
    let month: Int
    let day: Int

    static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// 格式如 "2026-12-07"，用来查 holiday-cn 的日期表。
    var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    var date: Date {
        var c = DateComponents(year: year, month: month, day: day)
        c.calendar = Calendar(identifier: .gregorian)
        return c.date!
    }

    /// 星期一 = 1 … 星期日 = 7。
    var isoWeekday: Int {
        let w = Calendar(identifier: .gregorian).component(.weekday, from: date)
        return w == 1 ? 7 : w - 1
    }

    var weekdayName: String {
        ["一", "二", "三", "四", "五", "六", "日"][isoWeekday - 1]
    }

    var isWeekend: Bool { isoWeekday >= 6 }

    func adding(days: Int) -> DayKey {
        let next = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: date)!
        return DayKey(from: next)
    }

    func days(until other: DayKey) -> Int {
        Calendar(identifier: .gregorian).dateComponents([.day], from: date, to: other.date).day ?? 0
    }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(from date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = c.year!
        self.month = c.month!
        self.day = c.day!
    }

    static var today: DayKey { DayKey(from: Date()) }
}

struct YearMonth: Equatable {
    var year: Int
    var month: Int

    func shifted(by months: Int) -> YearMonth {
        let total = year * 12 + (month - 1) + months
        let y = total >= 0 ? total / 12 : (total - 11) / 12
        let m = total - y * 12 + 1
        return YearMonth(year: y, month: m)
    }

    static var current: YearMonth {
        let t = DayKey.today
        return YearMonth(year: t.year, month: t.month)
    }
}

struct GridCell: Identifiable, Equatable {
    let day: DayKey
    let inMonth: Bool
    var id: String { day.isoString }
}

enum DayBadge: Equatable {
    case off  // 法定放假「休」
    case work // 调休补班「班」
}

struct DayDisplayInfo: Equatable {
    let lunar: LunarDate
    let solarTerm: String?
    let festival: String?
    let holiday: HolidayDay?

    /// 日历格子第二行文字：节日 > 节气 > 农历（初一显示月份）。
    var subtitle: String {
        if let festival { return festival }
        if let solarTerm { return solarTerm }
        return lunar.shortName
    }

    var isSpecialSubtitle: Bool {
        festival != nil || solarTerm != nil
    }

    var badge: DayBadge? {
        guard let holiday else { return nil }
        return holiday.isOffDay ? .off : .work
    }

    var detailText: String {
        var parts = ["农历\(lunar.monthName)\(lunar.dayName)"]
        if let solarTerm { parts.append(solarTerm) }
        if let festival, festival != solarTerm { parts.append(festival) }
        if let holiday {
            parts.append(holiday.isOffDay ? "\(holiday.name)放假" : "\(holiday.name)调休补班")
        }
        return parts.joined(separator: " · ")
    }
}

enum CalendarGrid {
    /// 生成月历网格（周一为每周第一天，固定 42 格 / 6 行，翻月时高度不跳动）。
    static func cells(for ym: YearMonth) -> [GridCell] {
        let first = DayKey(year: ym.year, month: ym.month, day: 1)
        let leading = first.isoWeekday - 1
        let start = first.adding(days: -leading)
        return (0..<42).map { offset in
            let d = start.adding(days: offset)
            return GridCell(day: d, inMonth: d.year == ym.year && d.month == ym.month)
        }
    }

    static func displayInfo(for day: DayKey, holiday: HolidayDay?) -> DayDisplayInfo {
        DayDisplayInfo(
            lunar: Lunar.lunar(year: day.year, month: day.month, day: day.day),
            solarTerm: Lunar.solarTerm(year: day.year, month: day.month, day: day.day),
            festival: Lunar.festival(year: day.year, month: day.month, day: day.day),
            holiday: holiday
        )
    }

    static func daysInMonth(year: Int, month: Int) -> Int {
        var c = DateComponents(year: year, month: month, day: 1)
        c.calendar = Calendar(identifier: .gregorian)
        guard let d = c.date, let range = Calendar(identifier: .gregorian).range(of: .day, in: .month, for: d) else {
            return 30
        }
        return range.count
    }
}
