import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AlmanacSettings: ObservableObject {
    static let shared = AlmanacSettings()

    @Published var showLunarInBar: Bool {
        didSet { UserDefaults.standard.set(showLunarInBar, forKey: "showLunarInBar") }
    }
    @Published var showMeetingInBar: Bool {
        didSet { UserDefaults.standard.set(showMeetingInBar, forKey: "showMeetingInBar") }
    }

    private init() {
        UserDefaults.standard.register(defaults: [
            "showLunarInBar": false,
            "showMeetingInBar": true,
        ])
        showLunarInBar = UserDefaults.standard.bool(forKey: "showLunarInBar")
        showMeetingInBar = UserDefaults.standard.bool(forKey: "showMeetingInBar")
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Almanac: launch at login failed: \(error)")
            }
        }
    }
}

struct AlmanacPopover: View {
    @EnvironmentObject private var holidays: Holidays
    @EnvironmentObject private var events: EventStore
    @EnvironmentObject private var countdowns: CountdownStore
    @EnvironmentObject private var settings: AlmanacSettings

    enum Tab: String, CaseIterable {
        case schedule = "日程"
        case countdown = "倒数日"
    }

    @State private var visibleMonth: YearMonth = .current
    @State private var selectedDay: DayKey = .today
    @State private var tab: Tab = .schedule
    @State private var addingCountdown = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        VStack(spacing: 10) {
            header
            calendarGrid
            Divider()
            selectedDaySummary
            if let meeting = events.upcomingMeeting,
               let label = MenuBarFormatter.countdownLabel(for: meeting, now: events.now),
               let url = meeting.meetingURL {
                upcomingMeetingBanner(meeting: meeting, label: label, url: url)
            }
            tabSection
            Divider()
            footer
        }
        .padding(12)
        .frame(width: 344)
        .onAppear {
            events.tick()
            events.setVisibleMonth(visibleMonth)
            holidays.refresh(around: visibleMonth.year)
        }
        .onChange(of: visibleMonth) { _, ym in
            events.setVisibleMonth(ym)
        }
    }

    // MARK: 头部年月切换

    private var header: some View {
        let mid = Lunar.lunar(year: visibleMonth.year, month: visibleMonth.month, day: 15)
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(String(visibleMonth.year))年\(visibleMonth.month)月")
                    .font(.system(size: 16, weight: .semibold))
                Text("\(mid.ganzhi)\(mid.zodiac)年")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help("上个月")

            Button("今天") { jumpToToday() }
                .controlSize(.small)

            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help("下个月")
        }
    }

    // MARK: 月历网格

    private var calendarGrid: some View {
        let cells = CalendarGrid.cells(for: visibleMonth)
        return VStack(spacing: 4) {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(weekdays.indices, id: \.self) { idx in
                    Text(weekdays[idx])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(idx >= 5 ? .secondary : .primary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(cells) { cell in
                    let info = CalendarGrid.displayInfo(for: cell.day, holiday: holidays.day(cell.day.isoString))
                    let hasEvents = !events.events(on: cell.day).isEmpty
                    DayCellView(
                        cell: cell,
                        info: info,
                        isToday: cell.day == events.today,
                        isSelected: cell.day == selectedDay,
                        hasEvents: hasEvents
                    ) {
                        selectedDay = cell.day
                        if !cell.inMonth {
                            visibleMonth = YearMonth(year: cell.day.year, month: cell.day.month)
                        }
                    }
                }
            }
        }
    }

    // MARK: 选中日详情

    private var selectedDaySummary: some View {
        let info = CalendarGrid.displayInfo(for: selectedDay, holiday: holidays.day(selectedDay.isoString))
        let diff = events.today.days(until: selectedDay)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(selectedDay.month)月\(selectedDay.day)日 星期\(selectedDay.weekdayName)")
                    .font(.system(size: 13, weight: .semibold))
                Text(info.detailText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if diff != 0 {
                Text(diff > 0 ? "\(diff)天后" : "\(-diff)天前")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: 即将开始的会议快捷条

    private func upcomingMeetingBanner(meeting: CalendarEvent, label: String, url: URL) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "video.fill")
                .foregroundStyle(.white)
                .font(.system(size: 12))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 1) {
                Text(meeting.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("一键入会") { NSWorkspace.shared.open(url) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.10)))
    }

    // MARK: 日程 / 倒数日切换区

    private var tabSection: some View {
        let dayEvents = events.events(on: selectedDay)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("", selection: $tab) {
                    Text("日程\(dayEvents.isEmpty ? "" : " (\(dayEvents.count))")").tag(Tab.schedule)
                    Text("倒数日\(countdowns.items.isEmpty ? "" : " (\(countdowns.items.count))")").tag(Tab.countdown)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if tab == .countdown {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { addingCountdown.toggle() }
                    } label: {
                        Image(systemName: addingCountdown ? "xmark" : "plus")
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .help(addingCountdown ? "收起" : "添加倒数日")
                }
            }

            if tab == .schedule {
                scheduleList(dayEvents)
            } else {
                countdownList
            }
        }
    }

    @ViewBuilder
    private func scheduleList(_ dayEvents: [CalendarEvent]) -> some View {
        switch events.access {
        case .notDetermined:
            HStack {
                Text("授权后可查看日程并显示会议倒计时")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("授权日历") { events.requestAccess() }
                    .controlSize(.small)
            }
            .padding(.vertical, 6)

        case .denied:
            HStack {
                Text("未开启日历权限")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("打开系统设置") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            .padding(.vertical, 6)

        case .authorized:
            if dayEvents.isEmpty {
                Text("当天没有日程")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 14)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(dayEvents) { ev in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(ev.color)
                                    .frame(width: 3, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.title)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(1)
                                    Text("\(ev.timeRangeText()) · \(ev.calendarTitle)")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let url = ev.meetingURL {
                                    Button("入会") { NSWorkspace.shared.open(url) }
                                        .controlSize(.mini)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .frame(maxHeight: 150)
            }
        }
    }

    private var countdownList: some View {
        let sorted = countdowns.sorted(from: events.today)
        return VStack(alignment: .leading, spacing: 8) {
            if addingCountdown {
                AddCountdownForm(defaultDay: selectedDay) { item in
                    countdowns.add(item)
                    addingCountdown = false
                } onCancel: {
                    addingCountdown = false
                }
            }

            if sorted.isEmpty && !addingCountdown {
                VStack(spacing: 8) {
                    Text("还没有倒数日，点右上角 + 添加，或快速创建：")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Button("+ 发薪日（每月15日）") {
                            countdowns.add(CountdownItem(title: "发薪日", rule: .monthly,
                                                         year: events.today.year, month: events.today.month, day: 15))
                        }
                        .controlSize(.small)
                        Button("+ 元旦") {
                            countdowns.add(CountdownItem(title: "元旦", rule: .yearly,
                                                         year: events.today.year, month: 1, day: 1))
                        }
                        .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else if !sorted.isEmpty {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(sorted) { item in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(1)
                                    Text(item.scheduleSummary)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(item.statusLabel(from: events.today))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(item.daysRemaining(from: events.today) == 0 ? Color.accentColor : .primary)
                                    .monospacedDigit()
                                Button {
                                    countdowns.remove(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                                .help("删除")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
                        }
                    }
                }
                .frame(maxHeight: 150)
            }
        }
    }

    // MARK: 底部栏

    private var footer: some View {
        HStack {
            Menu {
                Toggle("菜单栏显示农历", isOn: $settings.showLunarInBar)
                Toggle("菜单栏显示会议倒计时", isOn: $settings.showMeetingInBar)
                Toggle("登录时自动打开", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.launchAtLogin = $0 }
                ))
                Divider()
                Button("刷新法定节假日数据") { holidays.refresh(around: visibleMonth.year) }
                if events.access == .authorized {
                    Button("刷新系统日程") { events.reload() }
                }
            } label: {
                Label("设置", systemImage: "gearshape")
                    .font(.system(size: 12))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()

            Button("退出") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func shiftMonth(_ delta: Int) {
        visibleMonth = visibleMonth.shifted(by: delta)
    }

    private func jumpToToday() {
        let t = events.today
        visibleMonth = YearMonth(year: t.year, month: t.month)
        selectedDay = t
    }
}

// MARK: 日历单元格

private struct DayCellView: View {
    let cell: GridCell
    let info: DayDisplayInfo
    let isToday: Bool
    let isSelected: Bool
    let hasEvents: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 1) {
                    Text("\(cell.day.day)")
                        .font(.system(size: 13, weight: isToday || isSelected ? .semibold : .regular))
                        .foregroundStyle(primaryColor)
                        .monospacedDigit()

                    Text(info.subtitle)
                        .font(.system(size: 9))
                        .lineLimit(1)
                        .foregroundStyle(subtitleColor)

                    Circle()
                        .fill(hasEvents ? (isSelected ? Color.white.opacity(0.9) : Color.accentColor) : Color.clear)
                        .frame(width: 3.5, height: 3.5)
                        .padding(.top, 1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)

                if let badge = info.badge {
                    Text(badge == .off ? "休" : "班")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(isSelected ? .white : (badge == .off ? .green : .orange))
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
            }
            .background(background)
            .opacity(cell.inMonth ? 1 : 0.35)
        }
        .buttonStyle(.plain)
    }

    private var primaryColor: Color {
        if isSelected { return .white }
        if isToday { return .accentColor }
        return cell.day.isWeekend ? .secondary : .primary
    }

    private var subtitleColor: Color {
        if isSelected { return .white.opacity(0.88) }
        if info.isSpecialSubtitle { return .red.opacity(0.85) }
        return .secondary
    }

    @ViewBuilder
    private var background: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 7).fill(Color.accentColor)
        } else if isToday {
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.accentColor.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.accentColor.opacity(0.5), lineWidth: 1))
        } else {
            RoundedRectangle(cornerRadius: 7).fill(Color.clear)
        }
    }
}

// MARK: 内联添加倒数日表单

private struct AddCountdownForm: View {
    @State private var title = ""
    @State private var rule: CountdownItem.RepeatRule = .once
    @State private var date: Date

    let onSave: (CountdownItem) -> Void
    let onCancel: () -> Void

    init(defaultDay: DayKey, onSave: @escaping (CountdownItem) -> Void, onCancel: @escaping () -> Void) {
        _date = State(initialValue: defaultDay.date)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("名称（如：发薪日、结婚纪念日）", text: $title)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

            HStack(spacing: 8) {
                Picker("重复", selection: $rule) {
                    ForEach(CountdownItem.RepeatRule.allCases) { r in
                        Text(r.label).tag(r)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .controlSize(.small)
            }

            HStack {
                Spacer()
                Button("取消", action: onCancel)
                    .controlSize(.small)
                Button("保存") {
                    let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !clean.isEmpty else { return }
                    let key = DayKey(from: date)
                    onSave(CountdownItem(title: clean, rule: rule, year: key.year, month: key.month, day: key.day))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}
