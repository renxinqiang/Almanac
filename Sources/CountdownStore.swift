import Foundation

/// 倒数日：支持一次性日期、每年重复（纪念日/生日）、每月重复（发薪日/还款日）。
struct CountdownItem: Identifiable, Codable, Equatable {
    enum RepeatRule: String, Codable, CaseIterable, Identifiable {
        case once    // 一次性
        case monthly // 每月（如发薪日）
        case yearly  // 每年（如纪念日）

        var id: String { rawValue }
        var label: String {
            switch self {
            case .once: return "一次性"
            case .monthly: return "每月重复"
            case .yearly: return "每年重复"
            }
        }
    }

    let id: UUID
    var title: String
    var rule: RepeatRule
    var year: Int
    var month: Int
    var day: Int

    init(id: UUID = UUID(), title: String, rule: RepeatRule, year: Int, month: Int, day: Int) {
        self.id = id
        self.title = title
        self.rule = rule
        self.year = year
        self.month = month
        self.day = day
    }

    /// 距离下一次目标还有几天；一次性事件已过时返回负数。
    func daysRemaining(from today: DayKey) -> Int {
        today.days(until: nextOccurrence(from: today))
    }

    func nextOccurrence(from today: DayKey) -> DayKey {
        switch rule {
        case .once:
            let clamped = min(day, CalendarGrid.daysInMonth(year: year, month: month))
            return DayKey(year: year, month: month, day: clamped)

        case .monthly:
            let thisDay = min(day, CalendarGrid.daysInMonth(year: today.year, month: today.month))
            let thisMonth = DayKey(year: today.year, month: today.month, day: thisDay)
            if thisMonth >= today { return thisMonth }
            let nextYM = YearMonth(year: today.year, month: today.month).shifted(by: 1)
            let nextDay = min(day, CalendarGrid.daysInMonth(year: nextYM.year, month: nextYM.month))
            return DayKey(year: nextYM.year, month: nextYM.month, day: nextDay)

        case .yearly:
            let thisDay = min(day, CalendarGrid.daysInMonth(year: today.year, month: month))
            let thisYear = DayKey(year: today.year, month: month, day: thisDay)
            if thisYear >= today { return thisYear }
            let nextYear = today.year + 1
            let nextDay = min(day, CalendarGrid.daysInMonth(year: nextYear, month: month))
            return DayKey(year: nextYear, month: month, day: nextDay)
        }
    }

    var scheduleSummary: String {
        switch rule {
        case .once: return "\(year)年\(month)月\(day)日"
        case .monthly: return "每月 \(day) 日"
        case .yearly: return "每年 \(month)月\(day)日"
        }
    }

    func statusLabel(from today: DayKey) -> String {
        let diff = daysRemaining(from: today)
        if diff == 0 { return "今天" }
        if diff > 0 { return "还有 \(diff) 天" }
        return "已过 \(-diff) 天"
    }
}

@MainActor
final class CountdownStore: ObservableObject {
    static let shared = CountdownStore()

    @Published var items: [CountdownItem] = [] {
        didSet { save() }
    }

    private let key = "almanac.countdowns"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([CountdownItem].self, from: data) {
            items = decoded
        }
    }

    func add(_ item: CountdownItem) {
        items.append(item)
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    func sorted(from today: DayKey) -> [CountdownItem] {
        items.sorted { a, b in
            let da = a.daysRemaining(from: today)
            let db = b.daysRemaining(from: today)
            // 未来事件排在前面且越近越靠前；已过期的放后面。
            if (da >= 0) != (db >= 0) { return da >= 0 }
            if da >= 0 { return da < db }
            return da > db
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
