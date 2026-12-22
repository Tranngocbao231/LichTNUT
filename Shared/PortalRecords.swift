import Foundation

// Dữ liệu của các mục ngoài lịch: menu, điểm, học phí, chương trình đào tạo, thông báo.

// MARK: Menu của cổng

struct MenuEntry: Identifiable, Equatable, Sendable {
    var id: String
    var code: String
    /// Mã gửi kèm khi hỏi cổng xem có được vào mục này không.
    var menuCode: String?
    var title: String
    var url: String
    var group: String
    /// Mục nằm ở trang khác của trường, phải mở bằng vé đăng nhập một lần.
    var linkedURL: String
}

// MARK: Điểm

struct GradeReport: Equatable, Sendable {
    var semesters: [GradeSemester]
    var notice: String
    /// Còn môn bị khoá điểm vì chưa làm khảo sát.
    var needsSurvey: Bool

    /// Học kỳ mới nhất đã có điểm tích luỹ.
    var latest: GradeSemester? {
        semesters.filter { !$0.cumulative10.isEmpty || !$0.cumulative4.isEmpty }
            .max { $0.key.compare($1.key, options: .numeric) == .orderedAscending }
    }
}

struct GradeSemester: Identifiable, Equatable, Sendable {
    var id: Int
    var key: String
    var name: String
    var note: String
    var average10: String
    var average4: String
    var credits: String
    var cumulative10: String
    var cumulative4: String
    var cumulativeCredits: String
    var rank: String
    var conduct: String
    var conductRank: String
    var warning: String
    var subjects: [GradeItem]
}

struct GradeItem: Identifiable, Equatable, Sendable {
    var id: Int
    var code: String
    var name: String
    var credits: String
    var exam: String
    var total10: String
    var total4: String
    var letter: String
    var passed: Bool?
    var parts: [GradePart]
    var isLocked: Bool
}

struct GradePart: Equatable, Sendable {
    var name: String
    var weight: String
    var score: String
}

/// Phần điểm trường đang khoá.
enum GradeLock: Equatable, Sendable {
    case none
    case semester(String)
    /// Mỗi phần tử là "học kỳ|mã môn viết thường".
    case subjects(Set<String>)
    case everything
}

// MARK: Học phí

struct FeeOverview: Equatable, Sendable {
    var semesters: [FeeSemester]
    /// Có trường không cộng dồn được vì mỗi học kỳ đã gồm nợ cũ; khi đó không hiện tổng.
    var showsTotals: Bool
    var notice: String
    var periods: [FeePeriod]
    var payment: PaymentInfo?

    var due: Double { semesters.reduce(0) { $0 + $1.due } }
    var paid: Double { semesters.reduce(0) { $0 + $1.paid } }
    var debt: Double { semesters.reduce(0) { $0 + $1.debt } }
}

struct FeeSemester: Identifiable, Equatable, Sendable {
    var id: Int
    var name: String
    var group: String
    var tuition: Double
    var discount: Double
    var due: Double
    var paid: Double
    var debt: Double
    var note: String
}

struct FeePeriod: Identifiable, Hashable, Sendable {
    var key: String
    var name: String
    var isNumber: Bool

    var id: String { key }

    /// Gửi lại đúng kiểu cổng đã trả về.
    var requestValue: Any {
        if isNumber, let number = Int(key) { return number }
        return key
    }
}

struct FeeDetail: Equatable, Sendable {
    var oldDebt: Double
    var charges: [FeeLine]
    var payments: [FeeLine]
}

struct FeeLine: Identifiable, Equatable, Sendable {
    var id: Int
    var code: String
    var name: String
    var credits: String
    var discount: Double
    var amount: Double
    var isRetake: Bool
}

struct PaymentInfo: Equatable, Sendable {
    var isOpen: Bool
    var notice: String
    var slips: [PaymentSlip]

    var total: Double { slips.reduce(0) { $0 + $1.amount } }
}

struct PaymentSlip: Identifiable, Equatable, Sendable {
    var id: Int
    var number: String
    var content: String
    var amount: Double
}

// MARK: Chương trình đào tạo

struct StudyProgram: Identifiable, Equatable, Sendable {
    var id: Int
    var name: String
    var semesters: [ProgramSemester]

    var courses: [ProgramCourse] { semesters.flatMap(\.courses) }
}

struct ProgramSemester: Identifiable, Equatable, Sendable {
    var id: Int
    var name: String
    var courses: [ProgramCourse]
}

struct ProgramCourse: Identifiable, Equatable, Sendable {
    var id: Int
    var code: String
    var name: String
    var credits: String
    var isRequired: Bool
    var isStudied: Bool
    var isPassed: Bool
}

// MARK: Thông báo

struct Notice: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var sender: String
    var date: Date?
    var html: String
    var isRead: Bool
    /// Bài đăng chung của trường: nội dung phải tải riêng.
    var isPost: Bool
}

struct NoticeGroup: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var items: [Notice]
}

// MARK: - Đọc JSON

extension PortalParser {
    /// Các mã này trang web mở qua `url_lien_ket` thay vì `url`.
    private static let linkedCodes: Set<String> = [
        "WEB_HDRLSINHVIEN", "WEB_QLMC", "WEB_CDRCTDT", "WEB_NCKHAQNEW", "WEB_DKPHONGCNPro",
        "WEB_DKPHUCTRA", "WEB_NHAPDIEMPHUCTRA", "WEB_DKMH", "WEB_KHUNGCTDT", "WEB_DKGCN3",
    ]

    /// Bỏ thẻ HTML, giữ ngắt dòng.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(
            of: "<br[^>]*>|</p>|</div>|</li>|</tr>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        // "&amp;" phải đổi sau cùng.
        let entities = [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        return text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Cổng có lúc trả câu chữ, có lúc trả mã như "SV_CHUA_CHON_MUC_BHYT". Mã lạ thì trả về rỗng.
    static func message(_ raw: String) -> String {
        if raw == "SV_CHUA_CHON_MUC_BHYT" { return "Bạn cần chọn mức đóng bảo hiểm y tế trên cổng trước." }
        let isCode = raw.range(of: "^[A-Z0-9_\\-]+$", options: .regularExpression) != nil
        return isCode ? "" : plainText(raw)
    }

    static func menu(_ data: JSONObject) -> [MenuEntry] {
        func sorted(_ items: [JSONObject]) -> [JSONObject] {
            items.enumerated()
                .sorted { ($0.element.int("thu_tu") ?? 0, $0.offset) < ($1.element.int("thu_tu") ?? 0, $1.offset) }
                .map(\.element)
        }
        var seen = Set<String>()
        var result: [MenuEntry] = []
        func add(_ item: JSONObject, group: String) {
            let title = plainText(item.text("ten_hien_thi"))
            let url = item.text("url").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            let code = item.text("ma_chuc_nang")
            guard !title.isEmpty, !url.isEmpty, seen.insert("\(title)|\(url)").inserted else { return }
            result.append(MenuEntry(
                id: "\(title)|\(url)", code: code, menuCode: item["ma_menu"] as? String, title: title, url: url,
                group: group, linkedURL: linkedCodes.contains(code) ? item.text("url_lien_ket") : ""))
        }
        for item in sorted(data.objects("ds_chuc_nang")) {
            let code = item.text("ma_chuc_nang")
            guard !code.isEmpty, !code.hasPrefix("MOBILE_") else { continue }
            let children = sorted(item.objects("ds_chi_tiet"))
            let group = children.isEmpty ? "" : plainText(item.text("ten_hien_thi"))
            add(item, group: group)
            for child in children { add(child, group: group) }
        }
        return result
    }

    /// Mục menu ứng với một trang, chọn giống trang web: `url` là phần đầu của địa chỉ, ưu tiên mục có mã.
    static func entry(for page: String, in menu: [MenuEntry]) -> MenuEntry? {
        let matches = menu.filter { page.lowercased().hasPrefix($0.url.lowercased()) }
        return matches.first { $0.menuCode?.isEmpty == false } ?? matches.first
    }

    // MARK: Điểm

    static func grades(_ data: JSONObject, lock: GradeLock) -> GradeReport {
        // Tôn trọng các cột trường đang ẩn trên trang web.
        let hidden = Set(data.objects("ds_field_an_cot_diem").filter { !$0.bool("enable") }.map { $0.text("ten_field") })
        let showsParts = !data.bool("an_chi_tiet_diem_tp")
        let showsExam = !data.bool("hien_thi_cot_diem_tp") && data.bool("hien_thi_cot_diem_thi")
        let shows10 = data.bool("hien_thi_cot_diemtk10")
        let shows4 = data.bool("hien_thi_cot_diemtk4")
        var hasLocked = false

        func subject(_ item: JSONObject, index: Int, semester: String) -> GradeItem {
            let code = item.text("ma_mon")
            let isLocked: Bool
            switch lock {
            case .none: isLocked = false
            case .semester(let key): isLocked = key == semester
            case .subjects(let keys): isLocked = keys.contains("\(semester)|\(code.lowercased())")
            case .everything: isLocked = true
            }
            if isLocked { hasLocked = true }
            func score(_ field: String, _ isShown: Bool) -> String {
                isShown && !isLocked && !hidden.contains(field) ? item.text(field) : ""
            }
            var passed: Bool?
            if !isLocked, item.bool("hien_thi_ket_qua"), let value = item.int("ket_qua"), value == 0 || value == 1 {
                passed = value == 1
            }
            let parts: [GradePart] = !showsParts || isLocked ? [] : item.objects("ds_diem_thanh_phan").compactMap { part in
                let value = part.text("diem_thanh_phan")
                guard !value.isEmpty else { return nil }
                return GradePart(name: plainText(part.text("ten_thanh_phan", "ky_hieu")), weight: part.text("trong_so"), score: value)
            }
            return GradeItem(
                id: index, code: code, name: item.text("ten_mon", "ma_mon"),
                credits: hidden.contains("so_tin_chi") ? "" : item.text("so_tin_chi"),
                exam: score("diem_thi", showsExam), total10: score("diem_tk", shows10),
                total4: score("diem_tk_so", shows4), letter: score("diem_tk_chu", true),
                passed: passed, parts: parts, isLocked: isLocked)
        }

        var semesters: [GradeSemester] = []
        for (index, item) in data.objects("ds_diem_hocky").enumerated() {
            let key = item.text("hoc_ky")
            let subjects = item.objects("ds_diem_mon_hoc").enumerated().map { offset, element in
                subject(element, index: offset, semester: key)
            }
            // Khoá toàn bộ thì trang web cũng ẩn luôn điểm trung bình.
            func summary(_ field: String, _ isShown: Bool = true) -> String {
                isShown && lock != .everything ? item.text(field) : ""
            }
            let has10 = item.bool("hien_thi_tk_he_10")
            let has4 = item.bool("hien_thi_tk_he_4")
            let name = item.text("ten_hoc_ky")
            semesters.append(GradeSemester(
                id: index, key: key, name: name.isEmpty ? "Các môn khác" : name, note: plainText(item.text("ghi_chu_hoc_ky")),
                average10: summary("dtb_hk_he10", has10), average4: summary("dtb_hk_he4", has4),
                credits: summary("so_tin_chi_dat_hk"),
                cumulative10: summary("dtb_tich_luy_he_10", has10), cumulative4: summary("dtb_tich_luy_he_4", has4),
                cumulativeCredits: summary("so_tin_chi_dat_tich_luy"), rank: summary("xep_loai_tkb_hk"),
                conduct: summary("diemrl_hk"), conductRank: summary("phan_loai_rl_hk"),
                warning: summary("canh_cao_hoc_tap"), subjects: subjects))
        }
        return GradeReport(semesters: semesters, notice: plainText(data.text("ghi_chu_xem_diem")), needsSurvey: hasLocked)
    }

    /// Môn chưa đánh giá, theo dạng `GradeLock.subjects` dùng.
    static func unratedSubjects(_ data: JSONObject) -> Set<String> {
        Set(data.objects("ds_mon_hoc_chua_dgrl").map { "\($0.text("hoc_ky"))|\($0.text("ma_mon_hoc").lowercased())" })
    }

    // MARK: Học phí

    static func fees(_ data: JSONObject) -> [FeeSemester] {
        var result: [FeeSemester] = []
        for item in data.objects("ds_hoc_phi_hoc_ky") {
            let row = FeeSemester(
                id: result.count, name: item.text("ten_hoc_ky"), group: item.text("ten_nhom_ct"),
                tuition: item.amount("hoc_phi"), discount: item.amount("mien_giam") + item.amount("duoc_ho_tro"),
                due: item.amount("phai_thu"), paid: item.amount("da_thu"), debt: item.amount("con_no"),
                note: plainText(item.text("ghi_chu")))
            // row_span = 0 là dòng nối tiếp của học kỳ ngay trên, ví dụ lần nộp thứ hai.
            if item.int("row_span") == 0, var last = result.last {
                last.tuition += row.tuition
                last.discount += row.discount
                last.due += row.due
                last.paid += row.paid
                last.debt += row.debt
                if last.note.isEmpty { last.note = row.note }
                result[result.count - 1] = last
            } else {
                result.append(row)
            }
        }
        return result
    }

    static func feePeriods(_ data: JSONObject) -> [FeePeriod] {
        data.objects("ds_hoc_ky").compactMap { item in
            let key = item.text("hoc_ky")
            guard !key.isEmpty, key != "0" else { return nil }
            return FeePeriod(key: key, name: item.text("ten_hoc_ky"), isNumber: item["hoc_ky"] is NSNumber)
        }
    }

    static func feeDetail(_ data: JSONObject) -> FeeDetail {
        func lines(_ key: String, amount: String) -> [FeeLine] {
            data.objects(key).enumerated().map { index, item in
                let name = plainText(item.text("dien_giai", "noi_dung_thu"))
                return FeeLine(
                    id: index, code: item.text("ma_mon"), name: name.isEmpty ? "Khoản thu" : name,
                    credits: item.text("so_tin_chi"), discount: item.amount("mien_giam"),
                    amount: item.amount(amount), isRetake: item.bool("is_hoc_lai"))
            }
        }
        return FeeDetail(oldDebt: data.amount("no_cu"), charges: lines("ds_phai_thu", amount: "phai_thu"),
                         payments: lines("ds_da_thu", amount: "da_thu"))
    }

    static func payment(_ data: JSONObject) -> PaymentInfo {
        let items = data.objects("ds_phieu_bao") + data.objects("ds_phieu_bao_ktx")
        let slips = items.enumerated().map { index, item in
            PaymentSlip(id: index, number: item.text("so_phieu_bao"), content: plainText(item.text("noi_dung")),
                        amount: item.amount("phai_thu"))
        }
        let notice = [message(data.text("thong_bao_hp")), message(data.text("thong_bao_loi"))]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        return PaymentInfo(isOpen: data.bool("is_thoi_gian_hp"), notice: notice, slips: slips)
    }

    // MARK: Chương trình đào tạo

    static func program(_ data: JSONObject, id: Int, name: String) -> StudyProgram {
        let hidden = Set(data.objects("ds_field_an").filter { !$0.bool("enable") }.map { $0.text("ten_field") })
        var courseID = 0
        var semesters: [ProgramSemester] = []
        for (index, item) in data.objects("ds_CTDT_hocky").enumerated() {
            var courses: [ProgramCourse] = []
            for course in item.objects("ds_CTDT_mon_hoc") {
                // Cổng đánh dấu bằng chữ "x"; ô trống nghĩa là không.
                func isMarked(_ field: String) -> Bool {
                    !hidden.contains(field) && !["", "0", "false"].contains(course.text(field).lowercased())
                }
                courses.append(ProgramCourse(
                    id: courseID, code: course.text("ma_mon"), name: course.text("ten_mon", "ma_mon"),
                    credits: hidden.contains("so_tin_chi") ? "" : course.text("so_tin_chi"),
                    isRequired: isMarked("mon_bat_buoc"), isStudied: isMarked("mon_da_hoc"), isPassed: isMarked("mon_da_dat")))
                courseID += 1
            }
            let title = item.text("ten_hoc_ky")
            semesters.append(ProgramSemester(id: index, name: title.isEmpty ? "Các môn khác" : title, courses: courses))
        }
        return StudyProgram(id: id, name: name.isEmpty ? "Chương trình \(id + 1)" : name, semesters: semesters)
    }

    // MARK: Thông báo

    static func notices(_ data: JSONObject) -> [Notice] {
        data.objects("ds_thong_bao").compactMap { item in
            let id = item.text("id")
            guard !id.isEmpty else { return nil }
            let title = plainText(item.text("tieu_de"))
            return Notice(id: id, title: title.isEmpty ? "Thông báo" : title, sender: plainText(item.text("nguoi_gui")),
                          date: VN.day(item.text("ngay_gui")), html: item.text("noi_dung"),
                          isRead: item.bool("is_da_doc"), isPost: false)
        }
    }

    static func posts(_ data: JSONObject) -> [NoticeGroup] {
        let titles = ["tb": "Thông báo của trường", "hd": "Hướng dẫn"]
        let groups: [NoticeGroup] = data.objects("ds_bai_viet").enumerated().compactMap { index, group in
            let kind = group.text("ky_hieu")
            let items: [Notice] = group.objects("ds_baiviet").compactMap { item in
                let id = item.text("id")
                guard !id.isEmpty else { return nil }
                return Notice(id: id, title: plainText(item.text("tieu_de")), sender: "",
                              date: VN.day(item.text("ngay_dang_tin")), html: "", isRead: true, isPost: true)
            }
            return items.isEmpty ? nil : NoticeGroup(id: "\(index)-\(kind)", title: titles[kind] ?? "Bài đăng khác", items: items)
        }
        // Thông báo trước, hướng dẫn sau.
        return groups.filter { $0.id.hasSuffix("-tb") } + groups.filter { !$0.id.hasSuffix("-tb") }
    }
}
