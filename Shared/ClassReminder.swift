import Foundation

/// Thông báo gửi vào ngày trước một ngày có lịch học.
struct ClassReminder: Equatable, Sendable {
    var id: String
    var fireDate: Date
    var title: String
    var subtitle: String
    var body: String
}

extension Snapshot {
    /// iOS chỉ giữ tối đa 64 thông báo chờ, nên lấy 60 ngày học gần nhất.
    func reminders(minutes: Int, now: Date, limit: Int = 60) -> [ClassReminder] {
        let active = classes.filter { !$0.isCancelled && $0.start > now }
        let days = Dictionary(grouping: active) { VN.calendar.startOfDay(for: $0.start) }
        let all = days.keys.sorted().compactMap { day -> ClassReminder? in
            let fireDate = VN.date(VN.addDays(-1, to: day), minutes: minutes)
            guard fireDate > now, let items = days[day]?.sorted(by: { $0.start < $1.start }) else { return nil }
            var lines = items.prefix(5).map { item in
                item.room.isEmpty ? "\(item.startText) \(item.subject)" : "\(item.startText) \(item.subject) · \(item.room)"
            }
            if items.count > 5 { lines.append("và \(items.count - 5) buổi nữa") }
            return ClassReminder(
                id: "hoc-\(VN.format(day, "yyyyMMdd"))", fireDate: fireDate,
                title: "Ngày mai có \(items.count) buổi học",
                subtitle: "\(VN.weekday(day)), \(VN.format(day, "dd/MM"))",
                body: lines.joined(separator: "\n"))
        }
        return Array(all.prefix(limit))
    }
}
