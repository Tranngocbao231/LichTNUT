import Foundation

/// Thông báo gửi vào ngày trước một ngày có lịch học hoặc lịch thi.
struct ClassReminder: Equatable, Sendable {
    var id: String
    var fireDate: Date
    var title: String
    var subtitle: String
    var body: String
}

extension Snapshot {
    /// iOS chỉ giữ tối đa 64 thông báo chờ, nên lấy 60 thông báo gần nhất.
    func reminders(minutes: Int, now: Date, limit: Int = 60) -> [ClassReminder] {
        let all = (examReminders(minutes: minutes, now: now) + classReminders(minutes: minutes, now: now))
            .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        return Array(all.prefix(limit))
    }

    private func examReminders(minutes: Int, now: Date) -> [ClassReminder] {
        let dated = exams.compactMap { exam in exam.start.map { (start: $0, exam: exam) } }
        let days = Dictionary(grouping: dated) { VN.calendar.startOfDay(for: $0.start) }
        return days.compactMap { day, items -> ClassReminder? in
            let fireDate = VN.date(VN.addDays(-1, to: day), minutes: minutes)
            guard fireDate > now else { return nil }
            let sorted = items.sorted { $0.start < $1.start }.map { $0.exam }
            let lines = sorted.map { exam -> String in
                var parts: [String] = []
                if exam.hasExactTime { parts.append(exam.timeText) }
                if sorted.count > 1 { parts.append(exam.subject) }
                if !exam.room.isEmpty { parts.append("Phòng \(exam.room)") }
                if !exam.candidateNumber.isEmpty { parts.append("SBD \(exam.candidateNumber)") }
                return parts.joined(separator: " · ")
            }
            return ClassReminder(
                id: "thi-\(VN.format(day, "yyyyMMdd"))", fireDate: fireDate,
                title: sorted.count == 1 ? "Ngày mai thi \(sorted[0].subject)" : "Ngày mai có \(sorted.count) môn thi",
                subtitle: "\(VN.weekday(day)), \(VN.format(day, "dd/MM"))",
                body: lines.filter { !$0.isEmpty }.joined(separator: "\n"))
        }
    }

    private func classReminders(minutes: Int, now: Date) -> [ClassReminder] {
        let active = classes.filter { !$0.isCancelled && $0.start > now }
        let days = Dictionary(grouping: active) { VN.calendar.startOfDay(for: $0.start) }
        return days.keys.sorted().compactMap { day -> ClassReminder? in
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
    }
}
