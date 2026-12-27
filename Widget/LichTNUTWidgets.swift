import SwiftUI
import WidgetKit

@main
struct LichTNUTWidgets: WidgetBundle {
    var body: some Widget {
        ClassWidget()
        WeekWidget()
        ExamWidget()
    }
}

enum WidgetData {
    /// Lấy bản mới từ ứng dụng nếu nó đang chạy, không thì dùng bản đã lưu.
    static func latest() async -> Snapshot? {
        guard let payload = await SnapshotLink.fetch(key: SnapshotLink.key()) else { return SnapshotStore.load() }
        guard let snapshot = payload.snapshot else {
            SnapshotStore.clear()
            return nil
        }
        try? SnapshotStore.savePrivately(snapshot)
        return snapshot
    }
}

/// Widget dùng lịch đã lưu trên máy, nên chạy được khi không có mạng.
struct ScheduleProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScheduleEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleEntry) -> Void) {
        completion(context.isPreview ? .sample : ScheduleEntry(date: Date(), snapshot: SnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleEntry>) -> Void) {
        Task {
            let snapshot = await WidgetData.latest()
            let now = Date()
            let dates = snapshot?.refreshDates(from: now) ?? [now]
            // Chưa đọc được lịch thì thử lại sớm, không đợi tới hôm sau.
            let next = snapshot == nil
                ? now.addingTimeInterval(30 * 60)
                : VN.addDays(1, to: VN.calendar.startOfDay(for: now))
            let entries = dates.map { ScheduleEntry(date: $0, snapshot: snapshot) }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}

// MARK: - Lịch học

struct ClassWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ClassWidget", provider: ScheduleProvider()) { entry in
            WidgetCanvas(entry: entry, kind: .classes)
        }
        .configurationDisplayName("Lịch học")
        .description("Buổi học đang diễn ra và sắp tới.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Thời khoá biểu tuần

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: ScheduleProvider()) { entry in
            WidgetCanvas(entry: entry, kind: .week)
        }
        .configurationDisplayName("Thời khoá biểu tuần")
        .description("Cả tuần học từ thứ Hai đến Chủ nhật.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Lịch thi

struct ExamWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExamWidget", provider: ScheduleProvider()) { entry in
            WidgetCanvas(entry: entry, kind: .exams)
        }
        .configurationDisplayName("Lịch thi")
        .description("Các môn sắp thi và số ngày còn lại.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}
