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

struct ScheduleEntry: TimelineEntry {
    let date: Date
    /// nil khi chưa đăng nhập.
    let snapshot: Snapshot?

    static var sample: ScheduleEntry {
        let morning = VN.date(VN.calendar.startOfDay(for: Date()), minutes: 6 * 60 + 30)
        return ScheduleEntry(date: morning, snapshot: .sample(now: morning))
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

struct WidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [Color(red: 0.08, green: 0.13, blue: 0.28), Color(red: 0.17, green: 0.10, blue: 0.28)]
                : [Color(red: 0.86, green: 0.93, blue: 1.00), Color(red: 0.95, green: 0.90, blue: 1.00)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct EmptyMessage: View {
    let icon: String
    let text: String

    var body: some View {
        // Widget màn hình khoá thấp hơn nên chỉ đủ chỗ cho chữ.
        ViewThatFits {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2)
                Text(text).font(.caption).multilineTextAlignment(.center)
            }
            Text(text).font(.caption).multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SignedOutMessage: View {
    var body: some View {
        EmptyMessage(icon: "person.crop.circle.badge.questionmark", text: "Mở app Lịch TNUT vài giây để widget lấy lịch")
    }
}

// MARK: - Lịch học

struct ClassWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ClassWidget", provider: ScheduleProvider()) { entry in
            ClassWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("Lịch học")
        .description("Buổi học đang diễn ra và sắp tới.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct ClassWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            let items = snapshot.upcomingClasses(from: entry.date)
            switch family {
            case .accessoryInline: inline(items.first)
            case .accessoryRectangular: rectangular(items.first)
            case .systemSmall: small(items.first)
            case .systemLarge: list(items, limit: 5)
            default: list(items, limit: 2)
            }
        } else if family == .accessoryInline {
            Text("Chưa có lịch, mở Lịch TNUT")
        } else {
            SignedOutMessage()
        }
    }

    private func dayText(_ item: ClassSession) -> String {
        item.start <= entry.date ? "Đang học" : VN.relativeDay(item.start, now: entry.date)
    }

    @ViewBuilder
    private func inline(_ item: ClassSession?) -> some View {
        if let item {
            Text("\(item.startText) \(VN.shortWeekday(item.start)) \(item.subject)")
        } else {
            Text("Không có lịch học")
        }
    }

    @ViewBuilder
    private func rectangular(_ item: ClassSession?) -> some View {
        if let item {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(dayText(item)) · \(item.startText)").font(.caption2)
                Text(item.subject).font(.headline).lineLimit(1)
                Text(item.room.isEmpty ? item.periodText : "Phòng \(item.room)").font(.caption).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("Không có lịch học")
        }
    }

    @ViewBuilder
    private func small(_ item: ClassSession?) -> some View {
        if let item {
            VStack(alignment: .leading, spacing: 4) {
                Text(dayText(item)).font(.caption.bold()).foregroundStyle(Color.subject(item.subject))
                Text(item.startText).font(.title2.bold()).minimumScaleFactor(0.7).lineLimit(1)
                Text(item.subject).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if !item.room.isEmpty {
                    Label(item.room, systemImage: "mappin.and.ellipse").font(.caption).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            EmptyMessage(icon: "checkmark.circle", text: "Không có lịch học sắp tới")
        }
    }

    @ViewBuilder
    private func list(_ all: [ClassSession], limit: Int) -> some View {
        if all.isEmpty {
            EmptyMessage(icon: "checkmark.circle", text: "Không có lịch học sắp tới")
        } else {
            let items = Array(all.prefix(limit))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index == 0 || !VN.calendar.isDate(item.start, inSameDayAs: items[index - 1].start) {
                        Text(VN.relativeDay(item.start, now: entry.date))
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                    }
                    row(item)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func row(_ item: ClassSession) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(Color.subject(item.subject)).frame(width: 4, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.subject).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(item.room.isEmpty ? item.timeText : "\(item.timeText) · \(item.room)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if item.start <= entry.date {
                Text("Đang học").font(.caption2.bold()).foregroundStyle(.green)
            }
        }
    }
}

// MARK: - Thời khoá biểu tuần

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: ScheduleProvider()) { entry in
            WeekWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("Thời khoá biểu tuần")
        .description("Cả tuần học từ thứ Hai đến Chủ nhật.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct WeekWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            let start = snapshot.displayWeek(from: entry.date)
            let days = (0..<7).map { VN.addDays($0, to: start) }
            VStack(alignment: .leading, spacing: 4) {
                Text("Tuần \(VN.format(start, "dd/MM")) – \(VN.format(days[6], "dd/MM"))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                if family == .systemLarge {
                    ForEach(days, id: \.self) { day in
                        dayRow(day, items: classes(snapshot, day))
                    }
                } else {
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(days, id: \.self) { day in
                            dayColumn(day, items: classes(snapshot, day))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            SignedOutMessage()
        }
    }

    private func classes(_ snapshot: Snapshot, _ day: Date) -> [ClassSession] {
        snapshot.classes(on: day).filter { !$0.isCancelled }
    }

    private func isToday(_ day: Date) -> Bool { VN.calendar.isDate(day, inSameDayAs: entry.date) }

    private func dayRow(_ day: Date, items: [ClassSession]) -> some View {
        HStack(spacing: 6) {
            VStack(spacing: 0) {
                Text(VN.shortWeekday(day)).font(.caption.bold())
                Text(VN.format(day, "d")).font(.caption2)
            }
            .frame(width: 26)
            .foregroundStyle(isToday(day) ? Color.accentColor : Color.primary)

            if items.isEmpty {
                Text("—").font(.caption).foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }
            ForEach(items.prefix(3)) { item in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.subject).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    Text(item.room.isEmpty ? item.startText : "\(item.startText) · \(item.room)")
                        .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Color.subject(item.subject).opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
            }
            if items.count > 3 {
                Text("+\(items.count - 3)").font(.caption2.bold())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dayColumn(_ day: Date, items: [ClassSession]) -> some View {
        VStack(spacing: 3) {
            Text(VN.shortWeekday(day)).font(.caption2.bold())
            Text(VN.format(day, "d")).font(.caption2)
            ForEach(items.prefix(3)) { item in
                Text(item.hasExactTime ? VN.time(item.start) : "T\(item.firstPeriod)")
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .background(Color.subject(item.subject).opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
            }
            if items.count > 3 {
                Text("+\(items.count - 3)").font(.system(size: 9))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(isToday(day) ? Color.accentColor : Color.primary)
    }
}

// MARK: - Lịch thi

struct ExamWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExamWidget", provider: ScheduleProvider()) { entry in
            ExamWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("Lịch thi")
        .description("Các môn sắp thi và số ngày còn lại.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct ExamWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            let items = snapshot.upcomingExams(from: entry.date)
            if let first = items.first {
                switch family {
                case .accessoryRectangular: rectangular(first)
                case .systemSmall: small(first)
                case .systemLarge: list(Array(items.prefix(7)))
                default: list(Array(items.prefix(3)))
                }
            } else {
                EmptyMessage(icon: "checkmark.seal", text: "Chưa có lịch thi")
            }
        } else {
            SignedOutMessage()
        }
    }

    private func countdown(_ exam: Exam) -> String {
        exam.start.map { VN.countdown(to: $0, now: entry.date) } ?? ""
    }

    private func dateText(_ exam: Exam) -> String {
        guard let start = exam.start else { return "" }
        return "\(VN.shortWeekday(start)) \(VN.format(start, "dd/MM")) · \(exam.timeText)"
    }

    private func rectangular(_ exam: Exam) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Thi: \(countdown(exam))").font(.caption2)
            Text(exam.subject).font(.headline).lineLimit(1)
            Text(exam.room.isEmpty ? dateText(exam) : "\(dateText(exam)) · \(exam.room)").font(.caption).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func small(_ exam: Exam) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lịch thi").font(.caption.bold()).foregroundStyle(.secondary)
            Text(countdown(exam)).font(.title3.bold()).foregroundStyle(.red).lineLimit(1).minimumScaleFactor(0.7)
            Text(exam.subject).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Text(dateText(exam)).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            if !exam.room.isEmpty { Text("Phòng \(exam.room)").font(.caption).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(_ items: [Exam]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Lịch thi").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(items) { exam in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(exam.subject).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(exam.room.isEmpty ? dateText(exam) : "\(dateText(exam)) · \(exam.room)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(countdown(exam)).font(.caption.bold()).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
