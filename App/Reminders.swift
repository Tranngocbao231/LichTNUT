import Foundation
import Observation
import UserNotifications

/// Đặt thông báo trên máy vào ngày trước mỗi ngày có lịch học. Không cần máy chủ.
@MainActor
@Observable
final class Reminders {
    static let shared = Reminders()

    private(set) var isEnabled: Bool
    /// Giờ nhắc, tính bằng phút từ 0 giờ. Mặc định 20:00.
    private(set) var minutes: Int
    private(set) var status = UNAuthorizationStatus.notDetermined
    private(set) var nextDate: Date?
    /// Tăng mỗi lần đặt lại, để lần đặt cũ đang chạy dở tự dừng.
    @ObservationIgnored private var generation = 0

    private init() {
        isEnabled = UserDefaults.standard.object(forKey: "remindersEnabled") as? Bool ?? true
        minutes = UserDefaults.standard.object(forKey: "reminderMinutes") as? Int ?? 20 * 60
    }

    func setEnabled(_ value: Bool) {
        isEnabled = value
        UserDefaults.standard.set(value, forKey: "remindersEnabled")
        Task { await prepare() }
    }

    func setMinutes(_ value: Int) {
        minutes = value
        UserDefaults.standard.set(value, forKey: "reminderMinutes")
        Task { await prepare() }
    }

    /// Xin quyền nếu chưa hỏi, rồi đặt thông báo theo lịch hiện có.
    func prepare() async {
        let center = UNUserNotificationCenter.current()
        if isEnabled, await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        await update(for: AppModel.shared.snapshot)
    }

    func update(for snapshot: Snapshot?) async {
        generation += 1
        let mine = generation
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings().authorizationStatus
        guard mine == generation else { return }
        status = current
        nextDate = nil
        center.removeAllPendingNotificationRequests()
        guard isEnabled, current == .authorized || current == .provisional, let snapshot else { return }

        let reminders = snapshot.reminders(minutes: minutes, now: Date())
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.subtitle = reminder.subtitle
            content.body = reminder.body
            content.sound = .default
            var parts = VN.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            parts.calendar = VN.calendar
            parts.timeZone = VN.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
            guard mine == generation else { return }
        }
        nextDate = reminders.first?.fireDate
    }

    /// Gửi thử sau 5 giây, để kiểm tra mà không phải chờ tới tối.
    func sendTest() async {
        let next = AppModel.shared.snapshot?.reminders(minutes: minutes, now: Date(), limit: 1).first
        let content = UNMutableNotificationContent()
        content.title = next.map { "Thử: \($0.title)" } ?? "Thử thông báo Lịch TNUT"
        content.subtitle = next?.subtitle ?? ""
        content.body = next?.body ?? "Thông báo đang hoạt động."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "thu", content: content, trigger: trigger))
    }
}

/// Vẫn hiện thông báo khi đang mở ứng dụng.
final class ForegroundNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundNotifications()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
