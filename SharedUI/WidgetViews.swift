import SwiftUI
import WidgetKit

// Giao diện các widget. Nằm ở đây để ứng dụng bản chạy thử cũng vẽ được, dùng khi chụp ảnh kiểm tra.
// Widget không chạy hiệu ứng liên tục được, nên viền chạy và giọt nước ở đây đứng yên.

struct ScheduleEntry: TimelineEntry {
    let date: Date
    /// nil khi chưa đăng nhập.
    let snapshot: Snapshot?

    static var sample: ScheduleEntry {
        let morning = VN.date(VN.calendar.startOfDay(for: Date()), minutes: 6 * 60 + 30)
        return ScheduleEntry(date: morning, snapshot: .sample(now: morning))
    }
}

enum WidgetKind {
    case classes, week, exams
}

/// Đặt nền và chọn màu sáng tối cho widget theo ứng dụng.
struct WidgetCanvas: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var phoneScheme
    let entry: ScheduleEntry
    let kind: WidgetKind

    /// Màn hình khoá và chế độ một màu do iOS tự tô, nên giữ nguyên.
    private var scheme: ColorScheme {
        guard mode == .fullColor else { return phoneScheme }
        switch entry.snapshot?.theme {
        case "dark": return .dark
        case "light": return .light
        default: return phoneScheme
        }
    }

    var body: some View {
        WidgetContent(entry: entry, kind: kind, family: family, isFlat: mode != .fullColor)
            .environment(\.colorScheme, scheme)
            .containerBackground(for: .widget) {
                WidgetBackdrop(tint: WidgetContent.tint(entry, kind, family), hasStreak: kind == .week)
                    .environment(\.colorScheme, scheme)
            }
    }
}

struct WidgetContent: View {
    let entry: ScheduleEntry
    let kind: WidgetKind
    let family: WidgetFamily
    /// true khi iOS vẽ widget bằng một màu, lúc đó không được tô đặc phía sau chữ.
    let isFlat: Bool

    var body: some View {
        if let snapshot = entry.snapshot {
            switch kind {
            case .classes: ClassWidgetView(now: entry.date, snapshot: snapshot, family: family)
            case .week: WeekWidgetView(now: entry.date, snapshot: snapshot, family: family, isFlat: isFlat)
            case .exams: ExamWidgetView(now: entry.date, snapshot: snapshot, family: family)
            }
        } else if family == .accessoryInline {
            Text("Chưa có lịch, mở Lịch TNUT")
        } else {
            EmptyMessage(icon: "person.crop.circle.badge.questionmark", text: "Mở app Lịch TNUT vài giây để widget lấy lịch")
        }
    }

    /// Widget nhỏ là một tấm kính mang màu của môn, giống thẻ trong ứng dụng.
    static func tint(_ entry: ScheduleEntry, _ kind: WidgetKind, _ family: WidgetFamily) -> Color? {
        guard family == .systemSmall, let snapshot = entry.snapshot else { return nil }
        let subject = kind == .exams
            ? snapshot.upcomingExams(from: entry.date).first?.subject
            : snapshot.upcomingClasses(from: entry.date).first?.subject
        return subject.map { Color.subject($0) }
    }
}

// MARK: - Nền và ô kính

/// Cùng tông màu với nền của ứng dụng: sáng thì xanh và hồng nhạt, tối thì đen ửng xanh.
struct WidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var tint: Color?
    var hasStreak = false

    var body: some View {
        let isDark = scheme == .dark
        ZStack {
            if isDark {
                Color.black
                glow(Color(red: 0.015, green: 0.11, blue: 0.20), at: UnitPoint(x: 0, y: 0.6))
                glow(Color(red: 0.085, green: 0.07, blue: 0.28), at: UnitPoint(x: 0.6, y: 0.55))
                glow(Color(red: 0.20, green: 0.05, blue: 0.23), at: UnitPoint(x: 1, y: 0.65))
            } else {
                LinearGradient(
                    colors: [Color(red: 0.80, green: 0.91, blue: 1), Color(red: 0.86, green: 0.88, blue: 1), Color(red: 0.95, green: 0.90, blue: 1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                glow(Color(red: 0.74, green: 0.96, blue: 0.97), at: UnitPoint(x: 0, y: 0.6))
                glow(Color(red: 1, green: 0.84, blue: 0.93), at: UnitPoint(x: 1, y: 0.55))
            }
            GlassShine(shape: ContainerRelativeShape(), tint: tint).opacity(tint == nil ? 0.6 : 1)
            SoapRim(shape: ContainerRelativeShape())
            if hasStreak { LightStreak() }
        }
    }

    private func glow(_ color: Color, at center: UnitPoint) -> some View {
        EllipticalGradient(colors: [color, color.opacity(0)], center: center, startRadiusFraction: 0, endRadiusFraction: 0.7)
    }
}

/// Vệt sáng của khung lịch tuần, dừng ở góc trên bên phải.
private struct LightStreak: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isDark = scheme == .dark
        let middle = isDark ? Color(red: 0.18, green: 0.59, blue: 1) : Color(red: 0, green: 0.42, blue: 1)
        let head = isDark ? Color(red: 0.93, green: 0.97, blue: 1) : Color(red: 0.24, green: 0.75, blue: 1)
        let tail = Color(red: 0.49, green: 0.35, blue: 1)
        ContainerRelativeShape()
            .inset(by: 1)
            .strokeBorder(
                AngularGradient(
                    stops: [
                        .init(color: tail.opacity(0), location: 0),
                        .init(color: tail.opacity(0), location: 0.48),
                        .init(color: tail.opacity(0.7), location: 0.62),
                        .init(color: middle, location: 0.80),
                        .init(color: head, location: 0.93),
                        .init(color: head.opacity(0), location: 0.945),
                        .init(color: head.opacity(0), location: 1),
                    ],
                    center: .center),
                lineWidth: 2)
    }
}

private extension View {
    /// Ô kính nhỏ trong widget. Không dùng lớp mờ của hệ thống vì widget không vẽ được ổn định.
    func waterTile<S: InsettableShape>(_ shape: S, tint: Color? = nil) -> some View {
        modifier(WaterTile(shape: shape, tint: tint))
    }
}

private struct WaterTile<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let tint: Color?

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(scheme == .dark ? Color(red: 0.59, green: 0.69, blue: 1).opacity(0.07) : Color.white.opacity(0.32))
                    GlassShine(shape: shape, tint: tint)
                }
            }
            .overlay { SoapRim(shape: shape) }
    }
}

/// Nhãn nhỏ hình giọt nước.
private struct DropLabel: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundStyle(color.onGlass(scheme))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .waterTile(Capsule(), tint: color)
            .fixedSize()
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

// MARK: - Lịch học

struct ClassWidgetView: View {
    let now: Date
    let snapshot: Snapshot
    let family: WidgetFamily

    var body: some View {
        let items = snapshot.upcomingClasses(from: now)
        switch family {
        case .accessoryInline: inline(items.first)
        case .accessoryRectangular: rectangular(items.first)
        case .systemSmall: small(items.first)
        case .systemLarge: list(Array(items.prefix(5)))
        default: list(Array(items.prefix(2)))
        }
    }

    private func isNow(_ item: ClassSession) -> Bool { item.start <= now }

    private func dayText(_ item: ClassSession) -> String {
        isNow(item) ? "Đang học" : VN.relativeDay(item.start, now: now)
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
                DropLabel(text: dayText(item), color: isNow(item) ? .green : .accentColor)
                Text(item.startText).font(.title2.bold().monospacedDigit()).minimumScaleFactor(0.7).lineLimit(1)
                Text(item.subject).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if !item.room.isEmpty {
                    Label(item.room, systemImage: "mappin.and.ellipse").font(.caption).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            EmptyMessage(icon: "cup.and.saucer", text: "Không có lịch học sắp tới")
        }
    }

    @ViewBuilder
    private func list(_ items: [ClassSession]) -> some View {
        if items.isEmpty {
            EmptyMessage(icon: "cup.and.saucer", text: "Không có lịch học sắp tới")
        } else {
            VStack(spacing: 6) {
                ForEach(items) { row($0) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func row(_ item: ClassSession) -> some View {
        let color = Color.subject(item.subject)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                if item.hasExactTime {
                    Text(VN.time(item.start)).font(.subheadline.bold().monospacedDigit())
                    Text(VN.time(item.end)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                } else {
                    Text("Tiết").font(.caption2).foregroundStyle(.secondary)
                    Text("\(item.firstPeriod)").font(.subheadline.bold())
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: 44, alignment: .leading)
            Capsule().fill(color).frame(width: 4).padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.subject).font(.subheadline.weight(.semibold))
                Text(item.room.isEmpty ? item.periodText : item.room).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            DropLabel(text: dayText(item), color: isNow(item) ? .green : .accentColor)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: 62)
        .waterTile(RoundedRectangle(cornerRadius: 15, style: .continuous), tint: color)
    }
}

// MARK: - Thời khoá biểu tuần

struct WeekWidgetView: View {
    let now: Date
    let snapshot: Snapshot
    let family: WidgetFamily
    let isFlat: Bool

    var body: some View {
        let start = snapshot.displayWeek(from: now)
        let days = (0..<7).map { VN.addDays($0, to: start) }
        VStack(spacing: 5) {
            Text("\(VN.format(start, "dd/MM")) – \(VN.format(days[6], "dd/MM"))")
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.secondary)
            if family == .systemLarge {
                ForEach(days, id: \.self) { day in dayRow(day, items: classes(day)) }
            } else {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(days, id: \.self) { day in dayColumn(day, items: classes(day)) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func classes(_ day: Date) -> [ClassSession] {
        snapshot.classes(on: day).filter { !$0.isCancelled }
    }

    private func isToday(_ day: Date) -> Bool { VN.calendar.isDate(day, inSameDayAs: now) }

    private func hasExam(_ day: Date) -> Bool {
        snapshot.exams.contains { exam in exam.start.map { VN.calendar.isDate($0, inSameDayAs: day) } ?? false }
    }

    /// Thứ và ngày, có giọt nước xanh nếu là hôm nay và chấm cam nếu có môn thi.
    private func dayMark(_ day: Date) -> some View {
        VStack(spacing: 0) {
            Text(VN.shortWeekday(day)).font(.system(size: 10, weight: .semibold))
            Text("\(VN.dayOfMonth(day))").font(.system(size: 14, weight: .bold).monospacedDigit())
        }
        .foregroundStyle(isToday(day) && !isFlat ? Color.white : Color.primary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
        .background {
            if isToday(day) {
                WaterDrop(shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                          tint: .accentColor, fill: isFlat ? 0.25 : 0.92, glint: 0.5)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hasExam(day) { Circle().fill(.orange).frame(width: 6, height: 6).padding(2) }
        }
    }

    private func dayRow(_ day: Date, items: [ClassSession]) -> some View {
        HStack(spacing: 6) {
            dayMark(day).frame(width: 32)
            if items.isEmpty {
                Capsule().fill(Color.primary.opacity(0.08)).frame(height: 2)
            }
            ForEach(items.prefix(3)) { item in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.subject).font(.system(size: 11, weight: .semibold))
                    Text(item.room.isEmpty ? item.startText : "\(item.startText) · \(item.room)")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .waterTile(RoundedRectangle(cornerRadius: 11, style: .continuous), tint: Color.subject(item.subject))
            }
            if items.count > 3 { Text("+\(items.count - 3)").font(.caption2.bold()) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dayColumn(_ day: Date, items: [ClassSession]) -> some View {
        // Bốn buổi trở lên thì chừa một dòng để ghi còn mấy buổi.
        let shown = items.count > 3 ? 2 : 3
        return VStack(spacing: 3) {
            dayMark(day)
            ForEach(items.prefix(shown)) { item in
                Text(item.hasExactTime ? VN.time(item.start) : "T\(item.firstPeriod)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .waterTile(RoundedRectangle(cornerRadius: 7, style: .continuous), tint: Color.subject(item.subject))
            }
            if items.count > shown { Text("+\(items.count - shown)").font(.system(size: 9, weight: .semibold)) }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Lịch thi

struct ExamWidgetView: View {
    let now: Date
    let snapshot: Snapshot
    let family: WidgetFamily

    var body: some View {
        let items = snapshot.upcomingExams(from: now)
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
    }

    private func countdown(_ exam: Exam) -> String {
        exam.start.map { VN.countdown(to: $0, now: now) } ?? ""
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
        VStack(alignment: .leading, spacing: 5) {
            DropLabel(text: countdown(exam), color: .red)
            Text(exam.subject).font(.headline).lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Text(dateText(exam)).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            if !exam.room.isEmpty {
                Label(exam.room, systemImage: "mappin.and.ellipse").font(.caption).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(_ items: [Exam]) -> some View {
        VStack(spacing: 6) {
            ForEach(items) { exam in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(exam.subject).font(.subheadline.weight(.semibold))
                        Text(exam.room.isEmpty ? dateText(exam) : "\(dateText(exam)) · \(exam.room)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DropLabel(text: countdown(exam), color: .red)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: 48)
                .waterTile(RoundedRectangle(cornerRadius: 14, style: .continuous), tint: Color.subject(exam.subject))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
