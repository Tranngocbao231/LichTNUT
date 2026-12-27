#if DEBUG
import SwiftUI

/// Lịch mẫu để chụp thử giao diện trên iPhone giả lập. Không có trong bản cài (Release).
/// Chạy với tham số `-demo YES`, thêm `-demoTab exams`, `-scheduleScope month`, `-theme dark`, `-demoToggle YES`.
@MainActor
enum Demo {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "demo") }

    static var tab: AppTab { AppTab(rawValue: UserDefaults.standard.string(forKey: "demoTab") ?? "") ?? .schedule }

    static var session: PortalSession? {
        // Không hỏi quyền thông báo, để hộp thoại không che màn hình.
        UserDefaults.standard.set(false, forKey: "remindersEnabled")
        return PortalSession(json: ["access_token": "demo", "FullName": "Nguyễn Văn Mẫu", "userName": "K215520114001"])
    }

    static var snapshot: Snapshot {
        let now = Date()
        let monday = VN.startOfWeek(now)
        var result = Snapshot.sample(now: now)
        let subjects = [(0, "Xác suất thống kê", 1), (2, "Sức bền vật liệu", 4), (3, "Kỹ thuật điện tử", 1), (6, "Đồ án cơ khí", 7)]
        for week in -30...8 where week < -18 || week > -3 {
            for (offset, name, period) in subjects {
                let day = VN.addDays(7 * week + offset, to: monday)
                let start = VN.date(day, minutes: 6 * 60 + 30 + (period - 1) * 55)
                result.classes.append(ClassSession(
                    id: "hk-\(week)-\(offset)", subject: name, code: "", room: "A6-30\(offset)", lecturer: "Nguyễn Văn An",
                    group: "01", firstPeriod: period, periodCount: 3, start: start, end: start.addingTimeInterval(165 * 60),
                    hasExactTime: true, isCancelled: false, isMakeup: false))
            }
        }
        result.classes = PortalParser.merge(result.classes)
        return result
    }

    /// Tự đổi nền sau 3 giây, để chụp được lúc nền mới đang lan ra.
    static func run() async {
        guard isOn, UserDefaults.standard.bool(forKey: "demoToggle") else { return }
        try? await Task.sleep(for: .seconds(3))
        Theme.toggle(from: nil)
    }
}
#endif
