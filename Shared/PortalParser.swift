import Foundation

typealias JSONObject = [String: Any]

/// Đọc JSON dễ tính: cổng lúc trả số, lúc trả chuỗi cho cùng một trường.
extension Dictionary where Key == String, Value == Any {
    func text(_ keys: String...) -> String {
        for key in keys {
            if let value = self[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            } else if let value = self[key] as? NSNumber {
                return value.stringValue
            }
        }
        return ""
    }

    func int(_ key: String) -> Int? {
        if let value = self[key] as? NSNumber { return value.intValue }
        if let value = self[key] as? String { return Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    func bool(_ key: String) -> Bool {
        if let value = self[key] as? NSNumber { return value.boolValue }
        if let value = self[key] as? String { return value.lowercased() == "true" || value == "1" }
        return false
    }

    func objects(_ key: String) -> [JSONObject] {
        self[key] as? [JSONObject] ?? []
    }

    func object(_ key: String) -> JSONObject {
        self[key] as? JSONObject ?? [:]
    }

    func amount(_ key: String) -> Double {
        if let value = self[key] as? NSNumber { return value.doubleValue }
        if let value = self[key] as? String {
            return Double(value.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")) ?? 0
        }
        return 0
    }
}

struct Semester {
    /// Giữ nguyên kiểu cổng trả về để gửi lại y hệt.
    var rawID: Any
    var name: String
    var start: Date?
    var end: Date?

    var key: String { "\(rawID)" }
}

enum PortalParser {
    static func semesters(_ data: JSONObject) -> [Semester] {
        data.objects("ds_hoc_ky").compactMap { item in
            guard let id = item["hoc_ky"], !(id is NSNull) else { return nil }
            return Semester(rawID: id, name: item.text("ten_hoc_ky"),
                            start: VN.day(item.text("ngay_bat_dau_hk")), end: VN.day(item.text("ngay_ket_thuc_hk")))
        }
    }

    /// Lấy học kỳ hiện tại và học kỳ sát trước/sau 45 ngày, vì lịch thi hay rơi vào lúc giao kỳ.
    static func relevantSemesters(_ all: [Semester], now: Date) -> [Semester] {
        let from = VN.addDays(-45, to: now)
        let to = VN.addDays(45, to: now)
        let matches = all.filter { item in
            guard let start = item.start, let end = item.end else { return false }
            return start <= to && end >= from
        }
        return matches.isEmpty ? Array(all.prefix(1)) : matches
    }

    /// Cổng không ghi ngày thì đoán theo mã: 20261 là học kỳ 1 của năm học 2026-2027.
    static func span(of semester: Semester) -> (start: Date, end: Date)? {
        if let start = semester.start, let end = semester.end { return (start, end) }
        guard let code = Int(semester.key), (20_000...99_999).contains(code) else { return nil }
        let year = code / 10
        let days = code % 10 == 1 ? ["01/08/\(year)", "31/01/\(year + 1)"] : ["01/01/\(year + 1)", "31/08/\(year + 1)"]
        guard let start = VN.day(days[0]), let end = VN.day(days[1]) else { return nil }
        return (start, end)
    }

    /// Các học kỳ có ngày rơi vào `year`, trừ những học kỳ gần hôm nay đã được tải thường xuyên.
    static func otherSemesters(_ all: [Semester], year: Int, now: Date) -> [Semester] {
        let near = Set(relevantSemesters(all, now: now).map(\.key))
        let others = all.filter { item in
            guard !near.contains(item.key), let days = span(of: item) else { return false }
            return VN.year(days.start) <= year && VN.year(days.end) >= year
        }
        return Array(others.prefix(6))
    }

    static func classes(_ data: JSONObject) -> [ClassSession] {
        var periods: [Int: (start: Int, end: Int)] = [:]
        for (index, item) in data.objects("ds_tiet_trong_ngay").enumerated() {
            guard let start = VN.minutes(item.text("gio_bat_dau")) else { continue }
            let end = VN.minutes(item.text("gio_ket_thuc")) ?? start + (item.int("so_phut") ?? 50)
            periods[item.int("tiet") ?? index + 1] = (start, end)
        }

        var seen = Set<String>()
        var result: [ClassSession] = []
        for week in data.objects("ds_tuan_tkb") {
            for item in week.objects("ds_thoi_khoa_bieu") {
                guard let day = VN.day(item.text("ngay_hoc")) else { continue }
                let first = max(item.int("tiet_bat_dau") ?? 1, 1)
                let count = max(item.int("so_tiet") ?? 1, 1)
                let exactStart = periods[first]?.start
                let exactEnd = periods[first + count - 1]?.end
                let isExact = exactStart != nil && exactEnd != nil
                // Không có giờ thì ước lượng, chỉ dùng để sắp xếp.
                let start = isExact ? exactStart! : min(7 * 60 + (first - 1) * 55, 23 * 60)
                let end = isExact ? exactEnd! : min(start + count * 55, 23 * 60 + 59)

                let subject = item.text("ten_mon", "noi_dung", "chu_de")
                let code = item.text("ma_mon")
                let room = item.text("ma_phong")
                let id = [VN.format(day, "yyyyMMdd"), "\(first)", "\(count)", code, subject, room,
                          item.text("ma_nhom"), item.text("ma_to_th")].joined(separator: "|")
                guard seen.insert(id).inserted else { continue }
                result.append(ClassSession(
                    id: id, subject: subject.isEmpty ? "Hoạt động" : subject, code: code, room: room,
                    lecturer: item.text("ten_giang_vien"), group: item.text("ma_nhom"),
                    firstPeriod: first, periodCount: count,
                    start: VN.date(day, minutes: start), end: VN.date(day, minutes: end),
                    hasExactTime: isExact, isCancelled: item.bool("is_nghi_day"), isMakeup: item.bool("is_day_bu")))
            }
        }
        return result.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    static func exams(_ data: JSONObject, isMidterm: Bool) -> [Exam] {
        let items: [Exam] = data.objects("ds_lich_thi").map { item in
            let day = VN.day(item.text("ngay_thi"))
            let minutes = VN.minutes(item.text("gio_bat_dau"))
            let start = day.map { VN.date($0, minutes: minutes ?? 0) }
            let code = item.text("ma_mon")
            let subject = item.text("ten_mon")
            let room = item.text("ma_phong", "ghep_phong")
            let id = [code, subject, item.text("ngay_thi"), item.text("gio_bat_dau"), room, item.text("to_thi")]
                .joined(separator: "|")
            return Exam(
                id: id, subject: subject.isEmpty ? (code.isEmpty ? "Môn thi" : code) : subject, code: code,
                start: start, hasExactTime: minutes != nil, minutes: item.int("so_phut").flatMap { $0 > 0 ? $0 : nil },
                room: room, place: item.text("dia_diem_thi", "ma_co_so"),
                candidateNumber: item.text("so_bao_danh"), form: item.text("hinh_thuc_thi"),
                note: item.text("ghi_chu_du_thi", "ghi_chu_sv"), isMidterm: isMidterm)
        }
        return merge(items)
    }

    /// Bỏ trùng và xếp theo ngày; môn chưa có ngày nằm cuối.
    static func merge(_ exams: [Exam]) -> [Exam] {
        var seen = Set<String>()
        return exams.filter { seen.insert($0.id).inserted }
            .sorted { ($0.start ?? .distantFuture, $0.id) < ($1.start ?? .distantFuture, $1.id) }
    }

    static func merge(_ classes: [ClassSession]) -> [ClassSession] {
        var seen = Set<String>()
        return classes.filter { seen.insert($0.id).inserted }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }
}
