import Foundation

struct LunarDate: Equatable {
    let cycleYear: Int // 六十甲子中的第几年，1…60
    let month: Int
    let day: Int
    let isLeapMonth: Bool

    var ganzhi: String { Lunar.ganzhi(cycleYear) }
    var zodiac: String { Lunar.zodiac(cycleYear) }
    var monthName: String { (isLeapMonth ? "闰" : "") + Lunar.monthNames[month - 1] + "月" }
    var dayName: String { Lunar.dayNames[day - 1] }
    /// 日历格子里用：初一显示月份，其余显示日子。
    var shortName: String { day == 1 ? monthName : dayName }
}

/// 农历、节气、传统节日。农历换算用系统的中国历法，节气用寿星公式（2001–2099）。
enum Lunar {
    static let chinese: Calendar = {
        var c = Calendar(identifier: .chinese)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return c
    }()

    static let monthNames = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
    static let dayNames: [String] = {
        let digits = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        return (1...30).map { d in
            switch d {
            case 10: return "初十"
            case 20: return "二十"
            case 30: return "三十"
            default: return ["初", "十", "廿"][(d - 1) / 10] + digits[(d - 1) % 10]
            }
        }
    }()

    private static let stems = Array("甲乙丙丁戊己庚辛壬癸")
    private static let branches = Array("子丑寅卯辰巳午未申酉戌亥")
    private static let animals = Array("鼠牛虎兔龙蛇马羊猴鸡狗猪")

    static func ganzhi(_ cycleYear: Int) -> String {
        "\(stems[(cycleYear - 1) % 10])\(branches[(cycleYear - 1) % 12])"
    }

    static func zodiac(_ cycleYear: Int) -> String { String(animals[(cycleYear - 1) % 12]) }

    /// `day` 是公历的年月日，按北京时间当天中午换算，避开零点边界。
    static func lunar(year: Int, month: Int, day: Int) -> LunarDate {
        var parts = DateComponents(year: year, month: month, day: day, hour: 12)
        parts.timeZone = chinese.timeZone
        let date = Calendar(identifier: .gregorian).date(from: parts)!
        let c = chinese.dateComponents([.year, .month, .day], from: date)
        return LunarDate(cycleYear: c.year!, month: c.month!, day: c.day!, isLeapMonth: c.isLeapMonth ?? false)
    }

    // MARK: 节日

    private static let lunarFestivals: [String: String] = [
        "1-1": "春节", "1-15": "元宵", "2-2": "龙抬头", "5-5": "端午", "7-7": "七夕",
        "7-15": "中元", "8-15": "中秋", "9-9": "重阳", "12-8": "腊八", "12-23": "小年",
    ]

    private static let solarFestivals: [String: String] = [
        "1-1": "元旦", "2-14": "情人节", "3-8": "妇女节", "3-12": "植树节", "4-1": "愚人节",
        "5-1": "劳动节", "5-4": "青年节", "6-1": "儿童节", "7-1": "建党节", "8-1": "建军节",
        "9-10": "教师节", "10-1": "国庆节", "12-24": "平安夜", "12-25": "圣诞节",
    ]

    /// 农历节日优先，其次公历节日。
    static func festival(year: Int, month: Int, day: Int) -> String? {
        let l = lunar(year: year, month: month, day: day)
        if !l.isLeapMonth, let name = lunarFestivals["\(l.month)-\(l.day)"] { return name }
        if l.month == 12, !l.isLeapMonth, l.day >= 29 {
            // 除夕：第二天就是正月初一
            var parts = DateComponents(year: year, month: month, day: day + 1)
            parts.calendar = Calendar(identifier: .gregorian)
            if let next = parts.date {
                let g = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: next)
                let n = lunar(year: g.year!, month: g.month!, day: g.day!)
                if n.month == 1, n.day == 1, !n.isLeapMonth { return "除夕" }
            }
        }
        return solarFestivals["\(month)-\(day)"]
    }

    // MARK: 节气

    static let termNames = [
        "小寒", "大寒", "立春", "雨水", "惊蛰", "春分", "清明", "谷雨", "立夏", "小满", "芒种", "夏至",
        "小暑", "大暑", "立秋", "处暑", "白露", "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至",
    ]

    // 21 世纪寿星公式的 C 值：日期 = [Y×0.2422 + C] − L
    private static let termC: [Double] = [
        5.4055, 20.12, 3.87, 18.73, 5.63, 20.646, 4.81, 20.1, 5.52, 21.04, 5.678, 21.37,
        7.108, 22.83, 7.5, 23.13, 7.646, 23.042, 8.318, 23.438, 7.438, 22.36, 7.18, 21.94,
    ]

    // 公式算出来差一天的年份（年份×100 + 节气序号 → 修正天数）
    private static let termFix: [Int: Int] = [
        2019_00: -1, 2082_01: 1, 2026_03: -1, 2084_05: 1, 2008_08: 1,
        2016_12: 1, 2002_14: 1, 2089_19: 1, 2089_20: 1, 2021_23: -1,
    ]

    /// 第 `index` 个节气（0 = 小寒）落在 `year` 年的几号，月份是 index / 2 + 1。
    static func termDay(year: Int, index: Int) -> Int? {
        guard (2001...2099).contains(year), (0..<24).contains(index) else { return nil }
        let y = year % 100
        let leap = index < 4 ? (y - 1) / 4 : y / 4
        return Int(Double(y) * 0.2422 + termC[index]) - leap + (termFix[year * 100 + index] ?? 0)
    }

    static func solarTerm(year: Int, month: Int, day: Int) -> String? {
        for index in [(month - 1) * 2, (month - 1) * 2 + 1] where termDay(year: year, index: index) == day {
            return termNames[index]
        }
        return nil
    }
}
