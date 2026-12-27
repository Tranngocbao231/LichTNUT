import Foundation

struct ClassSession: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var subject: String
    var code: String
    var room: String
    var lecturer: String
    var group: String
    var firstPeriod: Int
    var periodCount: Int
    var start: Date
    var end: Date
    /// false khi cổng không trả giờ của tiết: chỉ hiện số tiết, không hiện giờ ước lượng.
    var hasExactTime: Bool
    var isCancelled: Bool
    var isMakeup: Bool

    var periodText: String {
        periodCount > 1 ? "Tiết \(firstPeriod)–\(firstPeriod + periodCount - 1)" : "Tiết \(firstPeriod)"
    }

    var timeText: String {
        hasExactTime ? "\(VN.time(start))–\(VN.time(end))" : periodText
    }

    var startText: String {
        hasExactTime ? VN.time(start) : periodText
    }
}

struct Exam: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var subject: String
    var code: String
    /// nil khi trường chưa xếp ngày thi.
    var start: Date?
    var hasExactTime: Bool
    var minutes: Int?
    var room: String
    var place: String
    var candidateNumber: String
    var form: String
    var note: String
    var isMidterm: Bool

    var end: Date? {
        guard let start else { return nil }
        if !hasExactTime { return VN.addDays(1, to: VN.calendar.startOfDay(for: start)) }
        return start.addingTimeInterval(Double(minutes ?? 120) * 60)
    }

    var timeText: String {
        guard let start else { return "Chưa có ngày thi" }
        return hasExactTime ? VN.time(start) : "Chưa có giờ"
    }
}

struct Snapshot: Codable, Equatable, Sendable {
    var studentName: String
    var updatedAt: Date
    var classes: [ClassSession]
    var exams: [Exam]
    /// Có giá trị khi chỉ cập nhật được một phần.
    var warning: String?
    /// Mã các học kỳ đã lấy lịch học và lịch thi trong lần cập nhật này.
    var semesters: [String]? = nil
    var examSemesters: [String]? = nil
    /// "light" hoặc "dark" khi người dùng đã chọn nền trong ứng dụng, để widget đổi theo. nil là theo iPhone.
    var theme: String? = nil

    func classes(on day: Date) -> [ClassSession] {
        classes.filter { VN.calendar.isDate($0.start, inSameDayAs: day) }
    }

    /// Buổi đang học và các buổi sắp tới, bỏ buổi nghỉ.
    func upcomingClasses(from now: Date) -> [ClassSession] {
        classes.filter { !$0.isCancelled && $0.end > now }
    }

    func upcomingExams(from now: Date) -> [Exam] {
        exams.filter { exam in exam.end.map { $0 > now } ?? false }
    }

    /// Tuần cần hiện trên widget: tuần này, hoặc tuần sau nếu tuần này đã học xong.
    func displayWeek(from now: Date) -> Date {
        let thisWeek = VN.startOfWeek(now)
        let nextWeek = VN.addDays(7, to: thisWeek)
        let following = VN.addDays(14, to: thisWeek)
        let upcoming = upcomingClasses(from: now)
        if upcoming.contains(where: { $0.start < nextWeek }) { return thisWeek }
        return upcoming.contains(where: { $0.start < following }) ? nextWeek : thisWeek
    }

    /// Các thời điểm nội dung widget thay đổi trong 2 ngày tới.
    func refreshDates(from now: Date) -> [Date] {
        let tomorrow = VN.addDays(1, to: VN.calendar.startOfDay(for: now))
        let limit = VN.addDays(1, to: tomorrow)
        var dates: Set<Date> = [now, tomorrow]
        for item in classes where !item.isCancelled {
            dates.insert(item.start)
            dates.insert(item.end)
        }
        for exam in exams {
            if let end = exam.end { dates.insert(end) }
        }
        return Array(dates.filter { $0 >= now && $0 < limit }.sorted().prefix(40))
    }
}

extension Snapshot {
    /// Dữ liệu mẫu cho phần xem trước widget.
    static func sample(now: Date = Date()) -> Snapshot {
        let today = VN.calendar.startOfDay(for: now)
        func session(_ offset: Int, _ name: String, _ from: Int, _ to: Int, _ period: Int, _ room: String) -> ClassSession {
            let day = VN.addDays(offset, to: today)
            return ClassSession(
                id: "mau-\(offset)-\(period)", subject: name, code: "", room: room, lecturer: "", group: "",
                firstPeriod: period, periodCount: 3, start: VN.date(day, minutes: from), end: VN.date(day, minutes: to),
                hasExactTime: true, isCancelled: false, isMakeup: false)
        }
        func exam(_ offset: Int, _ name: String, _ room: String) -> Exam {
            Exam(id: "mau-\(offset)", subject: name, code: "",
                 start: VN.date(VN.addDays(offset, to: today), minutes: 7 * 60 + 30), hasExactTime: true,
                 minutes: 90, room: room, place: "", candidateNumber: "12", form: "Tự luận", note: "", isMidterm: false)
        }
        return Snapshot(
            studentName: "Sinh viên", updatedAt: now,
            classes: [
                session(0, "Toán cao cấp", 7 * 60, 9 * 60 + 30, 1, "A1-201"),
                session(0, "Vật lý đại cương", 13 * 60, 15 * 60 + 30, 7, "A5-302"),
                session(1, "Kỹ thuật điện", 7 * 60, 9 * 60 + 30, 1, "A2-105"),
                session(2, "Lập trình C", 13 * 60, 15 * 60 + 30, 7, "TN-04"),
            ],
            exams: [exam(3, "Toán cao cấp", "A1-201"), exam(6, "Kỹ thuật điện", "A2-105")],
            warning: nil)
    }
}
