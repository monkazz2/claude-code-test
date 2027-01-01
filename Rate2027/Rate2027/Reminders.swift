import Foundation
import UserNotifications

/// One notification per unrated day, rebuilt whenever the app opens or closes.
/// A plain repeating notification couldn't skip days that are already rated.
@MainActor
enum Reminders {
    static let enabledKey = "remindersEnabled"
    static let minutesKey = "reminderMinutes"
    static let defaultMinutes = 21 * 60
    /// iOS keeps at most 64 pending notifications per app.
    private static let limit = 60
    /// Goes up with every reschedule, so an older one still in progress knows to stop.
    private static var generation = 0

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func reschedule(for store: JournalStore) async {
        generation += 1
        let current = generation
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: enabledKey) else { return }
        let minutes = defaults.object(forKey: minutesKey) as? Int ?? defaultMinutes

        let first: Int
        switch store.phase {
        case .before: first = 1
        case .during(let day): first = day.ordinal
        case .after: return
        }
        let days = DayID.all.dropFirst(first - 1).filter { store.entry(for: $0) == nil }.prefix(limit)
        for day in days {
            let content = UNMutableNotificationContent()
            content.title = "How was your day?"
            content.body = "Rate day \(day.ordinal) of 2027."
            content.sound = .default
            // No time zone set, so it fires at this local time wherever the phone is.
            let time = DateComponents(calendar: Calendar(identifier: .gregorian), year: DayID.year, month: day.month, day: day.day,
                                      hour: minutes / 60, minute: minutes % 60)
            let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: false)
            guard current == generation else { return }
            try? await center.add(UNNotificationRequest(identifier: day.iso, content: content, trigger: trigger))
        }
    }
}
