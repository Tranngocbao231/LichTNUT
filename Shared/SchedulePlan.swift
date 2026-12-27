import Foundation

/// Lịch của các học kỳ cách xa hôm nay, chỉ tải khi có người xem tới.
struct SemesterArchive: Codable, Equatable, Sendable {
    /// Theo mã học kỳ của cổng.
    var classes: [String: [ClassSession]] = [:]
    var exams: [String: [Exam]] = [:]
    /// Lần tải gần nhất của từng năm.
    var years: [Int: Date] = [:]

    mutating func merge(_ fresh: SemesterArchive) {
        classes.merge(fresh.classes) { _, new in new }
        exams.merge(fresh.exams) { _, new in new }
        years.merge(fresh.years) { _, new in new }
    }
}

extension SemesterArchive {
    private static var file: URL { URL.applicationSupportDirectory.appending(path: "hoc-ky-khac.json") }

    static func load() -> SemesterArchive {
        guard let data = try? Data(contentsOf: file) else { return SemesterArchive() }
        return (try? JSONDecoder().decode(SemesterArchive.self, from: data)) ?? SemesterArchive()
    }

    /// Mất bản lưu này thì lần xem sau tải lại, nên lỗi ghi không cần báo.
    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }

    static func clear() { try? FileManager.default.removeItem(at: file) }
}

/// Toàn bộ lịch đã biết, để vẽ tuần, tháng và năm.
struct SchedulePlan {
    let classes: [ClassSession]
    let exams: [Exam]
    /// 0 giờ của các ngày có buổi học không bị nghỉ.
    let classDays: Set<Date>
    let examDays: Set<Date>

    init(snapshot: Snapshot?, archive: SemesterArchive) {
        // Học kỳ nào lần cập nhật gần đây đã lấy thì bỏ bản cũ, vì lịch có thể đã đổi.
        func others<Item>(_ stored: [String: [Item]], except near: [String]?) -> [Item] {
            stored.keys.filter { !(near ?? []).contains($0) }.sorted().flatMap { stored[$0] ?? [] }
        }
        let allClasses: [ClassSession] = PortalParser.merge(
            (snapshot?.classes ?? []) + others(archive.classes, except: snapshot?.semesters))
        let allExams: [Exam] = PortalParser.merge(
            (snapshot?.exams ?? []) + others(archive.exams, except: snapshot?.examSemesters))
        classes = allClasses
        exams = allExams
        classDays = Set(allClasses.filter { !$0.isCancelled }.map { VN.calendar.startOfDay(for: $0.start) })
        examDays = Set(allExams.compactMap { $0.start }.map { VN.calendar.startOfDay(for: $0) })
    }

    func classes(on day: Date) -> [ClassSession] {
        classes.filter { VN.calendar.isDate($0.start, inSameDayAs: day) }
    }

    func exams(on day: Date) -> [Exam] {
        exams.filter { exam in exam.start.map { VN.calendar.isDate($0, inSameDayAs: day) } ?? false }
    }

    func totals(in year: Int) -> (sessions: Int, days: Int, exams: Int) {
        (classes.filter { !$0.isCancelled && VN.year($0.start) == year }.count,
         classDays.filter { VN.year($0) == year }.count,
         exams.filter { exam in exam.start.map { VN.year($0) == year } ?? false }.count)
    }

    /// Các ô của một tháng, mỗi hàng 7 ô bắt đầu từ thứ 2; ô trống là nil.
    static func monthCells(_ date: Date) -> [Date?] {
        let first = VN.startOfMonth(date)
        var cells: [Date?] = Array(repeating: nil, count: VN.weekdayIndex(first))
        for offset in 0..<VN.daysInMonth(first) { cells.append(VN.addDays(offset, to: first)) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }
}
