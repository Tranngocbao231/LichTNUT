import Foundation

/// Ngày giờ luôn tính theo giờ Việt Nam, kể cả khi máy đang đặt múi giờ khác.
enum VN {
    static let timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? TimeZone(secondsFromGMT: 7 * 3600)!

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "vi_VN")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }()

    /// Đọc "2026-12-22T00:00:00" hoặc "22/12/2026" thành 0 giờ ngày đó.
    static func day(_ text: String?) -> Date? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let head = text.prefix { $0 != "T" && $0 != " " }
        var parts = DateComponents()
        if head.contains("/") {
            let n = head.split(separator: "/").compactMap { Int($0) }
            guard n.count == 3 else { return nil }
            parts.day = n[0]
            parts.month = n[1]
            parts.year = n[2]
        } else {
            let n = head.split(separator: "-").compactMap { Int($0) }
            guard n.count == 3 else { return nil }
            parts.year = n[0]
            parts.month = n[1]
            parts.day = n[2]
        }
        guard let year = parts.year, year > 2000,
              let month = parts.month, (1...12).contains(month),
              let day = parts.day, (1...31).contains(day) else { return nil }
        return calendar.date(from: parts)
    }

    /// Đọc "07:00", "7h30", "13g00" thành số phút tính từ 0 giờ.
    static func minutes(_ text: String?) -> Int? {
        guard let text else { return nil }
        let n = text.split { !$0.isNumber }.compactMap { Int($0) }
        guard let hour = n.first, (0...23).contains(hour) else { return nil }
        let minute = n.count > 1 ? n[1] : 0
        guard (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    static func date(_ day: Date, minutes: Int) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }

    static func addDays(_ count: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: count, to: date) ?? date
    }

    static func startOfWeek(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Cùng ngày ở tháng khác, hoặc ngày cuối nếu tháng đó ngắn hơn.
    static func addMonths(_ count: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: count, to: date) ?? date
    }

    static func daysInMonth(_ date: Date) -> Int {
        calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    static func year(_ date: Date) -> Int { calendar.component(.year, from: date) }
    static func month(_ date: Date) -> Int { calendar.component(.month, from: date) }
    static func dayOfMonth(_ date: Date) -> Int { calendar.component(.day, from: date) }

    /// Thứ 2 là 0, Chủ nhật là 6.
    static func weekdayIndex(_ date: Date) -> Int { (calendar.component(.weekday, from: date) + 5) % 7 }

    static func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "vi_VN")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func time(_ date: Date) -> String { format(date, "HH:mm") }

    /// "1.250.000 đ"
    static func money(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "vi_VN")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return (formatter.string(from: NSNumber(value: amount)) ?? "\(Int(amount))") + " đ"
    }

    /// Bỏ dấu và chữ hoa, để gõ "diem" cũng tìm ra "Điểm".
    static func searchKey(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .trimmingCharacters(in: .whitespaces)
    }

    static func weekday(_ date: Date) -> String {
        let n = calendar.component(.weekday, from: date)
        return n == 1 ? "Chủ nhật" : "Thứ \(n)"
    }

    static func shortWeekday(_ date: Date) -> String {
        let n = calendar.component(.weekday, from: date)
        return n == 1 ? "CN" : "T\(n)"
    }

    /// "Hôm nay", "Ngày mai", hoặc "Thứ 5, 24/12".
    static func relativeDay(_ date: Date, now: Date) -> String {
        switch daysBetween(now, date) {
        case 0: return "Hôm nay"
        case 1: return "Ngày mai"
        default: return "\(weekday(date)), \(format(date, "dd/MM"))"
        }
    }

    static func countdown(to date: Date, now: Date) -> String {
        let days = daysBetween(now, date)
        if days < 0 { return "Đã thi" }
        if days == 0 { return "Hôm nay" }
        if days == 1 { return "Ngày mai" }
        return "Còn \(days) ngày"
    }
}
