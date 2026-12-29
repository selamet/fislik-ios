import UIKit
import UserNotifications

/// Local notifications posted by the app itself (uploads finished, reminders).
@MainActor
enum LocalNotifier {
    private static var finishedInBatch = 0

    /// Batches "N fiş yüklendi" until the queue drains; only posts when the app is not active.
    static func uploadFinished(remaining: Int) {
        finishedInBatch += 1
        guard remaining == 0 else { return }
        let count = finishedInBatch
        finishedInBatch = 0
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = "Fişlik"
        content.body = "\(count) fiş yüklendi ve analize gönderildi · \(Period.current.title)"
        content.sound = .default
        content.userInfo = ["type": "uploads_finished"]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "uploads-\(Date().timeIntervalSince1970)", content: content, trigger: nil))
    }

    // MARK: Reminders

    /// Months covered ahead, so a user who does not open the app for a while
    /// still hears about the month end.
    static let monthsAhead = 3
    /// Every identifier `sync` may use, plus the ones versions up to 1.5 used.
    private static let reminderIds = (0..<monthsAhead).flatMap { m in (1...3).map { "month-end-\(m)-\($0)" } }
        + ["month-end-1", "month-end-2", "month-end-3", "weekly"]

    struct Reminder: Equatable {
        let id: String
        let period: Period
        let date: Date
    }

    /// Month-end reminders still ahead of `now`: the last 3 days of each
    /// month at 18:00, without the months already sent.
    static func monthEndReminders(now: Date, sent: Set<Period>) -> [Reminder] {
        let cal = Calendar.fislik
        return (0..<monthsAhead).flatMap { offset -> [Reminder] in
            let period = Period(date: now).adding(offset)
            guard !sent.contains(period),
                  let first = cal.date(from: DateComponents(year: period.year, month: period.month, day: 1)),
                  let days = cal.range(of: .day, in: .month, for: first)?.count else { return [] }
            return (1...3).compactMap { n in
                let day = DateComponents(year: period.year, month: period.month, day: days - 3 + n, hour: 18)
                guard let date = cal.date(from: day), date > now else { return nil }
                return Reminder(id: "month-end-\(offset)-\(n)", period: period, date: date)
            }
        }
    }

    /// Replaces the pending reminders with what the current preferences, role
    /// and month state call for. Cheap enough to call whenever one changes.
    static func syncReminders(for user: User?) {
        cancelReminders()
        guard user?.role == .client, CompanyStore.shared.active?.role != .uploader else { return }
        let prefs = NotificationPrefs.current
        let center = UNUserNotificationCenter.current()
        if prefs.monthEndReminder {
            let submission = ReceiptStore.shared.state(.current).submission
            let sent = submission?.lastSentAt != nil && submission?.canSend == false
            for reminder in monthEndReminders(now: Date(), sent: sent ? [.current] : []) {
                let content = UNMutableNotificationContent()
                content.title = "Ay sonu yaklaşıyor"
                content.body = submission?.hasAccountant == false
                    ? "\(reminder.period.title) fişlerini tamamla, eksik fiş kalmasın."
                    : "\(reminder.period.title) fişlerini muhasebecine göndermeyi unutma."
                content.sound = .default
                content.userInfo = ["type": "month_end_reminder", "payload": ["period": reminder.period.raw]]
                let parts = Calendar.fislik.dateComponents([.year, .month, .day, .hour], from: reminder.date)
                center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
        if prefs.weeklyDigest {
            let content = UNMutableNotificationContent()
            content.title = "Haftalık hatırlatma"
            content.body = "Geçen haftadan yüklemediğin fiş kaldıysa şimdi ekle."
            content.userInfo = ["type": "weekly_digest"]
            let monday = DateComponents(hour: 9, weekday: 2)
            center.add(UNNotificationRequest(identifier: "weekly", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: monday, repeats: true)))
        }
    }

    static func cancelReminders() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: reminderIds)
    }
}
