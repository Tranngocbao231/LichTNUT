#if DEBUG
import SwiftUI
import WidgetKit

/// Lịch mẫu để chụp thử giao diện trên iPhone giả lập. Không có trong bản cài (Release).
/// Chạy với tham số `-demo YES`, thêm `-demoTab exams`, `-scheduleScope month`, `-theme dark`, `-demoToggle YES`,
/// `-demoWidgets 1` (tới 3) để xem các widget.
@MainActor
enum Demo {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "demo") }

    static var tab: AppTab { AppTab(rawValue: UserDefaults.standard.string(forKey: "demoTab") ?? "") ?? .schedule }

    static var widgetPage: Int { isOn ? UserDefaults.standard.integer(forKey: "demoWidgets") : 0 }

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

/// Các widget đặt cạnh nhau, đúng cỡ trên iPhone 12.
struct WidgetGallery: View {
    let page: Int

    private var entry: ScheduleEntry {
        ScheduleEntry(date: VN.date(VN.calendar.startOfDay(for: Date()), minutes: 8 * 60), snapshot: Demo.snapshot)
    }

    var body: some View {
        VStack(spacing: 12) {
            switch page {
            case 1:
                HStack(spacing: 22) { tile(.classes, .systemSmall); tile(.exams, .systemSmall) }
                tile(.classes, .systemMedium)
                tile(.week, .systemMedium)
                tile(.exams, .systemMedium)
            case 2:
                tile(.classes, .systemLarge)
                tile(.week, .systemLarge)
            default:
                tile(.exams, .systemLarge)
                HStack(spacing: 22) {
                    tile(.classes, .systemSmall, ScheduleEntry(date: Date(), snapshot: nil))
                    tile(.week, .systemSmall, isFlat: true)
                }
                tile(.week, .systemMedium, isFlat: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color.gray.ignoresSafeArea() }
    }

    private func tile(_ kind: WidgetKind, _ family: WidgetFamily, _ other: ScheduleEntry? = nil, isFlat: Bool = false) -> some View {
        let shown = other ?? entry
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return WidgetContent(entry: shown, kind: kind, family: family, isFlat: isFlat)
            .padding(16)
            .frame(width: family == .systemSmall ? 158 : 338, height: family == .systemLarge ? 354 : 158)
            .background { WidgetBackdrop(tint: WidgetContent.tint(shown, kind, family), hasStreak: kind == .week) }
            .containerShape(shape)
            .clipShape(shape)
    }
}
#endif
