import Foundation

// Các mục ngoài lịch. Trước khi tải, hỏi cổng xem tài khoản có được vào mục đó không, giống hệt trang web.
extension PortalClient {
    // MARK: Quyền vào từng mục

    func clearAccessCache() {
        userInfoCache = nil
        menuCache = nil
    }

    private func userInfo() async throws -> JSONObject {
        if let userInfoCache { return userInfoCache }
        do {
            let info = try await call("api/dkmh/w-locsinhvieninfo").object("data")
            userInfoCache = info
            return info
        } catch PortalError.server(_) {
            // Trang web cũng bỏ qua khi không có thông tin này.
            return [:]
        }
    }

    func menu() async throws -> [MenuEntry] {
        if let menuCache { return menuCache }
        // API menu không báo lỗi khi token hết hạn mà trả menu của khách, nên phải gọi một API cần đăng nhập trước.
        _ = try await userInfo()
        let entries = PortalParser.menu(try await call("api/web/w-locdschucnang").object("data"))
        menuCache = entries
        return entries
    }

    /// Ném lỗi nếu cổng chưa mở, hoặc đang khoá mục này với tài khoản hiện tại.
    func checkAccess(_ page: String) async throws {
        for item in try await userInfo().objects("ds_menu_cam_xem") {
            let url = item.text("url").lowercased()
            if url.isEmpty || url.contains(page) {
                throw PortalError.blocked(PortalParser.message(item.text("ghi_chu")))
            }
        }
        guard let entry = PortalParser.entry(for: page, in: try await menu()) else {
            throw PortalError.blocked("Cổng chưa mở mục này cho tài khoản của bạn.")
        }
        let menuCode: Any = entry.menuCode.map { $0 as Any } ?? NSNull()
        let answer = try await exchange("api/dkmh/w-checkvalidallchucnang", body: [
            "ma_menu": menuCode,
            "additional": ["paging": ["limit": 1, "page": 1],
                           "ordering": [["name": NSNull(), "order_type": 1] as JSONObject]] as JSONObject,
        ])
        let message = (answer as? JSONObject)?.text("message") ?? ""
        if !message.isEmpty, !message.contains("Warning:") {
            throw PortalError.blocked(PortalParser.message(message))
        }
    }

    // MARK: Điểm

    func fetchGrades() async throws -> GradeReport {
        try await checkAccess("diem")
        guard let period = try await call("api/srm/w-lochockydanhgia").object("data")["hoc_ky_dgrl"] as? JSONObject,
              let setting = try await call("api/srm/w-locsettingxemdiemdg").object("data")["setting"] as? JSONObject
        else { throw PortalError.noData }

        let lock = try await gradeLock(kind: setting.int("loai_setting"), semester: period.text("hoc_ky"))
        let data = try await call("api/srm/w-locdsdiemsinhvien?hien_thi_mon_theo_hkdk=false").object("data")
        return PortalParser.grades(data, lock: lock)
    }

    /// Quy định xem điểm của trường: 0 là xem tự do, 1–4 là khoá dần theo khảo sát đánh giá.
    private func gradeLock(kind: Int?, semester: String) async throws -> GradeLock {
        guard let kind, (0...4).contains(kind) else { throw PortalError.noData }
        if kind == 0 { return .none }

        let student: JSONObject = ["ma_sinh_vien": try await username()]
        let state = try await call("api/srm/w-kiemtrahoanthanhdg", body: student)
        // Chuỗi rỗng nghĩa là đã đánh giá xong; mọi giá trị khác đều coi là chưa.
        if let pending = state["str_hoan_thanh_dgrl"] as? String, pending.isEmpty { return .none }

        switch kind {
        case 1: throw PortalError.surveyRequired
        case 2: return .semester(semester)
        case 3:
            let data = try await call("api/srm/w-locdsmonhocchuadg", body: student).object("data")
            guard data["ds_mon_hoc_chua_dgrl"] is [Any] else { throw PortalError.noData }
            return .subjects(PortalParser.unratedSubjects(data))
        default: return .everything
        }
    }

    private func username() async throws -> String {
        // Phiên lưu từ bản cũ chưa có thông tin này, gia hạn để lấy.
        if session?.username.isEmpty != false { try await renew(replacing: session?.accessToken) }
        return session?.username ?? ""
    }

    // MARK: Học phí

    func fetchFees() async throws -> FeeOverview {
        try await checkAccess("hocphi")
        let data = try await call("api/rms/w-locdstonghophocphisv").object("data")
        // Hai phần dưới là phụ: lỗi thì vẫn hiện tổng học phí.
        let periods = try? await post("api/report/w-locdshockyhocphisinhvien", filter: ["is_tieng_anh": NSNull()],
                                      ordering: ["name": "hoc_ky", "order_type": 1])
        return FeeOverview(
            semesters: PortalParser.fees(data), showsTotals: data.bool("is_tinh_tong"),
            notice: PortalParser.plainText(data.text("noi_dung_gia_han")),
            periods: periods.map(PortalParser.feePeriods) ?? [], payment: try? await fetchPayment())
    }

    /// Chỉ xem phiếu cần nộp. Việc thanh toán diễn ra trên trang của trường và của ngân hàng.
    private func fetchPayment() async throws -> PaymentInfo {
        try await checkAccess("thanhtoanonline")
        return PortalParser.payment(try await call("api/merchant/w-locdsphieubaohocphisinhvien").object("data"))
    }

    func fetchFeeDetail(_ period: FeePeriod) async throws -> FeeDetail {
        try await checkAccess("hocphi")
        return PortalParser.feeDetail(try await post(
            "api/rms/w-locdschitiethocphisvtheohocky", filter: ["hoc_ky": period.requestValue]))
    }

    // MARK: Chương trình đào tạo

    func fetchPrograms() async throws -> [StudyProgram] {
        try await checkAccess("ctdt")
        guard let kinds = try await exchange("api/sch/w-locdschuongtrinhdaotao") as? [JSONObject], !kinds.isEmpty else {
            throw PortalError.noData
        }
        var programs: [StudyProgram] = []
        for (index, kind) in kinds.enumerated() {
            let value: Any = kind["gia_tri"] ?? NSNull()
            let data = try await post("api/sch/w-locdsctdtsinhvien", filter: ["loai_chuong_trinh_dao_tao": value], limit: 500)
            programs.append(PortalParser.program(data, id: index, name: kind.text("mieu_ta")))
        }
        return programs
    }

    // MARK: Thông báo

    func fetchNotices() async throws -> [NoticeGroup] {
        let personal = PortalParser.notices(try await post(
            "api/web/w-locdsthongbao", filter: ["id": NSNull(), "is_noi_dung": true, "is_web": true],
            ordering: ["name": "ngay_gui", "order_type": 1], limit: 50))
        let filter: JSONObject = [
            "ky_hieu": "", "is_hien_thi": true, "is_hinh_dai_dien": false, "is_quyen_xem": true,
            "is_noi_dung": false, "is_tom_tat": false, "anh_dang_url": true,
        ]
        let posts = try await post("api/web/w-locdsbaidang", filter: filter,
                                   ordering: ["name": "ngay_dang_tin", "order_type": 1])
        let mine = personal.isEmpty ? [] : [NoticeGroup(id: "personal", title: "Gửi cho bạn", items: personal)]
        return mine + PortalParser.posts(posts)
    }

    func fetchPost(_ id: String) async throws -> String {
        let data = try await post("api/web/w-locdsbaidangbyid", filter: [
            "id": id, "is_noi_dung": true, "is_hinh_dai_dien": false,
        ])
        guard let article = data.objects("ds_bai_viet").first else { throw PortalError.noData }
        return article.text("noi_dung")
    }

    // MARK: Mở trang của trường trong ứng dụng

    /// CURRENT_USER với token chắc chắn còn hạn.
    func webUser() async throws -> String {
        userInfoCache = nil
        _ = try await userInfo()
        _ = try await username()
        guard let user = session?.userJSON else { throw PortalError.sessionExpired }
        return user
    }

    /// Một số mục nằm ở trang khác của trường và nhận vé đăng nhập một lần.
    func ticketURL(for link: String) async -> URL? {
        // Vé chỉ được gửi qua kết nối mã hoá.
        guard let plain = URL(string: link), plain.scheme?.lowercased() == "https" else { return URL(string: link) }
        guard let answer = try? await call("api/sso/w-generate-ticket", body: [:]), answer.bool("result") else { return plain }
        let ticket = answer.text("data")
        guard !ticket.isEmpty else { return plain }
        return URL(string: link + (link.contains("?") ? "&" : "?") + Self.formEncode([("ticket", ticket)])) ?? plain
    }
}
