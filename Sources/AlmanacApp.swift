import SwiftUI

@main
struct AlmanacApp: App {
    @StateObject private var holidays = Holidays.shared
    @StateObject private var events = EventStore.shared
    @StateObject private var countdowns = CountdownStore.shared
    @StateObject private var settings = AlmanacSettings.shared

    var body: some Scene {
        MenuBarExtra {
            AlmanacPopover()
                .environmentObject(holidays)
                .environmentObject(events)
                .environmentObject(countdowns)
                .environmentObject(settings)
        } label: {
            let title = MenuBarFormatter.barTitle(
                today: events.today,
                now: events.now,
                nextMeeting: events.upcomingMeeting,
                showLunar: settings.showLunarInBar,
                showMeetingCountdown: settings.showMeetingInBar
            )
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text(title)
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
