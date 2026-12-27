import XCTest
@testable import TNUTCore

/// Điểm, học phí, chương trình đào tạo, menu và cách ứng dụng giữ phiên với cổng.
final class StudyTests: XCTestCase {
    override func tearDown() {
        PortalStub.reset()
        super.tearDown()
    }

    private func json(_ text: String) throws -> JSONObject {
        let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
        return try XCTUnwrap(object as? JSONObject)
    }

    // MARK: Đọc dữ liệu

    func testMenuKeepsPortalOrderAndSkipsMobileItems() throws {
        let menu = PortalParser.menu(try json("""
        {"ds_chuc_nang":[
          {"ma_chuc_nang":"WEB_B","ma_menu":"B","thu_tu":2,"ten_hien_thi":"Học phí","url":"hocphi"},
          {"ma_chuc_nang":"MOBILE_X","thu_tu":1,"ten_hien_thi":"Bản di động","url":"x"},
          {"ma_chuc_nang":"","thu_tu":1,"ten_hien_thi":"Không mã","url":"y"},
          {"ma_chuc_nang":"WEB_A","thu_tu":1,"ten_hien_thi":"Tra cứu","url":"","ds_chi_tiet":[
            {"ma_chuc_nang":"WEB_A2","thu_tu":2,"ten_hien_thi":"Xem điểm","url":"/diem","ma_menu":"D"},
            {"ma_chuc_nang":"WEB_DKMH","thu_tu":1,"ten_hien_thi":"Đăng ký","url":"dangkymonhoc","url_lien_ket":"https://dk.example/"}]}]}
        """))
        XCTAssertEqual(menu.map(\.title), ["Đăng ký", "Xem điểm", "Học phí"])
        XCTAssertEqual(menu.map(\.group), ["Tra cứu", "Tra cứu", ""])
        XCTAssertEqual(menu[0].linkedURL, "https://dk.example/")
        XCTAssertEqual(menu[1].url, "diem")
        XCTAssertEqual(PortalParser.entry(for: "diem", in: menu)?.menuCode, "D")
        XCTAssertNil(PortalParser.entry(for: "ctdt", in: menu))
    }

    private let gradeText = """
    {"hien_thi_cot_diemtk10":true,"hien_thi_cot_diemtk4":true,"hien_thi_cot_diem_thi":true,
     "ds_field_an_cot_diem":[{"ten_field":"diem_tk_so","enable":false}],
     "ds_diem_hocky":[
      {"hoc_ky":"20261","ten_hoc_ky":"HK1 2026-2027","hien_thi_tk_he_10":true,"dtb_hk_he10":"7.5","dtb_tich_luy_he_10":"7.8",
       "so_tin_chi_dat_tich_luy":"90","ds_diem_mon_hoc":[
        {"ma_mon":"TOAN","ten_mon":"Toán","so_tin_chi":"3","diem_thi":"8","diem_tk":"8.2","diem_tk_so":"3.5","diem_tk_chu":"B+",
         "hien_thi_ket_qua":true,"ket_qua":1,"ds_diem_thanh_phan":[
           {"ky_hieu":"CC","ten_thanh_phan":"Chuyên cần","trong_so":"10","diem_thanh_phan":"9"},
           {"ky_hieu":"GK","diem_thanh_phan":""}]},
        {"ma_mon":"Ly","ten_mon":"Lý","so_tin_chi":2,"diem_tk":"3.1","diem_tk_chu":"F","hien_thi_ket_qua":true,"ket_qua":0}]},
      {"hoc_ky":"20252","ten_hoc_ky":"","dtb_tich_luy_he_10":"7.9","hien_thi_tk_he_10":true,"ds_diem_mon_hoc":[
        {"ma_mon":"HOA","ten_mon":"Hoá","diem_tk":"6"}]}]}
    """

    func testGrades() throws {
        let report = PortalParser.grades(try json(gradeText), lock: .none)
        XCTAssertFalse(report.needsSurvey)
        XCTAssertEqual(report.semesters.map(\.name), ["HK1 2026-2027", "Các môn khác"])
        XCTAssertEqual(report.latest?.cumulative10, "7.8")
        XCTAssertEqual(report.latest?.cumulativeCredits, "90")
        XCTAssertEqual(report.latest?.average4, "")
        let subjects = report.semesters[0].subjects
        XCTAssertEqual(subjects[0].total10, "8.2")
        XCTAssertEqual(subjects[0].total4, "", "Cột trường đang ẩn thì không hiện")
        XCTAssertEqual(subjects[0].parts, [GradePart(name: "Chuyên cần", weight: "10", score: "9")])
        XCTAssertEqual(subjects.map(\.passed), [true, false])
    }

    func testGradeLocksFollowSchoolRules() throws {
        let data = try json(gradeText)

        let everything = PortalParser.grades(data, lock: .everything)
        XCTAssertTrue(everything.needsSurvey)
        XCTAssertNil(everything.latest)
        for item in everything.semesters.flatMap(\.subjects) {
            XCTAssertTrue(item.isLocked)
            XCTAssertEqual([item.exam, item.total10, item.total4, item.letter], ["", "", "", ""])
            XCTAssertTrue(item.parts.isEmpty)
            XCTAssertNil(item.passed)
        }

        let semester = PortalParser.grades(data, lock: .semester("20261"))
        XCTAssertEqual(semester.semesters[0].subjects.map(\.isLocked), [true, true])
        XCTAssertEqual(semester.semesters[1].subjects[0].total10, "6")

        let pending = PortalParser.unratedSubjects(try json("""
        {"ds_mon_hoc_chua_dgrl":[{"hoc_ky":20261,"ma_mon_hoc":"LY"}]}
        """))
        let subjects = PortalParser.grades(data, lock: .subjects(pending))
        XCTAssertEqual(subjects.semesters[0].subjects.map(\.isLocked), [false, true])
        XCTAssertEqual(subjects.semesters[0].subjects[1].total10, "")
        XCTAssertTrue(subjects.needsSurvey)
    }

    func testFeesJoinContinuationRows() throws {
        let fees = PortalParser.fees(try json("""
        {"ds_hoc_phi_hoc_ky":[
          {"ten_hoc_ky":"HK1","row_span":2,"hoc_phi":10000000,"mien_giam":"1000000","phai_thu":9000000,"da_thu":5000000,"con_no":4000000},
          {"ten_hoc_ky":"HK1","row_span":0,"da_thu":3000000,"con_no":-3000000},
          {"ten_hoc_ky":"HK2","phai_thu":2000000,"da_thu":0,"con_no":2000000}]}
        """))
        XCTAssertEqual(fees.map(\.name), ["HK1", "HK2"])
        XCTAssertEqual(fees[0].paid, 8_000_000)
        XCTAssertEqual(fees[0].debt, 1_000_000)
        XCTAssertEqual(fees[0].discount, 1_000_000)
        let overview = FeeOverview(semesters: fees, showsTotals: true, notice: "", periods: [], payment: nil)
        XCTAssertEqual(overview.debt, 3_000_000)
        XCTAssertEqual(VN.money(1_250_000), "1.250.000 đ")
    }

    func testFeePeriodsGoBackInTheirOriginalType() throws {
        let periods = PortalParser.feePeriods(try json("""
        {"ds_hoc_ky":[{"hoc_ky":0,"ten_hoc_ky":"Tất cả"},{"hoc_ky":20261,"ten_hoc_ky":"HK1"},{"hoc_ky":"20252","ten_hoc_ky":"HK2"}]}
        """))
        XCTAssertEqual(periods.map(\.name), ["HK1", "HK2"])
        XCTAssertEqual(periods[0].requestValue as? Int, 20261)
        XCTAssertEqual(periods[1].requestValue as? String, "20252")
    }

    func testPaymentAndProgram() throws {
        let payment = PortalParser.payment(try json("""
        {"is_thoi_gian_hp":true,"thong_bao_hp":"<p>Hạn 30/12</p>",
         "ds_phieu_bao":[{"so_phieu_bao":"01","noi_dung":"Học phí HK1","phai_thu":100}],
         "ds_phieu_bao_ktx":[{"so_phieu_bao":"02","noi_dung":"KTX","phai_thu":"50"}]}
        """))
        XCTAssertEqual(payment.notice, "Hạn 30/12")
        XCTAssertEqual(payment.total, 150)

        let program = PortalParser.program(try json("""
        {"ds_CTDT_hocky":[{"ten_hoc_ky":"HK1","ds_CTDT_mon_hoc":[
          {"ma_mon":"A","ten_mon":"Toán","so_tin_chi":"3","mon_bat_buoc":"x","mon_da_hoc":"x","mon_da_dat":"x"},
          {"ma_mon":"B","ten_mon":"Lý","so_tin_chi":"2","mon_bat_buoc":"","mon_da_hoc":false,"mon_da_dat":null}]}]}
        """), id: 0, name: "")
        XCTAssertEqual(program.name, "Chương trình 1")
        XCTAssertEqual(program.courses.map(\.isPassed), [true, false])
        XCTAssertEqual(program.courses.map(\.isStudied), [true, false])
    }

    func testPortalText() {
        XCTAssertEqual(PortalParser.message("<b>Bạn</b> còn nợ&nbsp;học phí<br>Kỳ 1"), "Bạn còn nợ học phí\nKỳ 1")
        XCTAssertEqual(PortalParser.message("MA_LOI_LA"), "")
        XCTAssertEqual(PortalParser.plainText("a &amp;lt; b"), "a &lt; b")
        XCTAssertEqual(VN.searchKey(" Điểm rèn LUYỆN "), "diem ren luyen")
    }

    // MARK: Phiên

    func testRenewedSessionKeepsUserDetailsForTheWebPage() throws {
        let first = try XCTUnwrap(PortalSession(json: [
            "access_token": "1", "refresh_token": "r1", "userName": "K1", "roles": "SINHVIEN",
        ]))
        let second = try XCTUnwrap(PortalSession(json: ["access_token": "2"], previous: first))
        XCTAssertEqual(second.username, "K1")
        let user = try json(try XCTUnwrap(second.userJSON))
        XCTAssertEqual(user.text("roles"), "SINHVIEN")
        XCTAssertEqual(user.text("access_token"), "2")
        XCTAssertEqual(user.text("refresh_token"), "r1")
        // Phiên lưu từ bản cũ chưa có thông tin này vẫn đọc được.
        let old = Data(#"{"accessToken":"a","refreshToken":"b","displayName":"An","idpc":"0"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(PortalSession.self, from: old).username, "")
    }

    private func makeClient(_ answer: @escaping (URLRequest) -> (Int, String)) throws -> PortalClient {
        PortalStub.reset()
        PortalStub.answer = answer
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PortalStub.self]
        let session = PortalSession(json: ["access_token": "old", "refresh_token": "r", "userName": "K1"])
        return PortalClient(session: try XCTUnwrap(session), configuration: configuration)
    }

    /// Cổng giả: tài khoản được xem điểm, `setting` là quy định khảo sát, `pending` là kết quả kiểm tra.
    private func gradePortal(setting: Int, pending: String) -> (URLRequest) -> (Int, String) {
        let grades = gradeText
        return { request in
            let path = request.url?.path ?? ""
            switch path {
            case "/api/web/w-locdschucnang":
                return (200, #"{"code":200,"data":{"ds_chuc_nang":[{"ma_chuc_nang":"WEB_D","ma_menu":"D","ten_hien_thi":"Xem điểm","url":"diem"}]}}"#)
            case "/api/srm/w-lochockydanhgia":
                return (200, #"{"code":200,"data":{"hoc_ky_dgrl":{"hoc_ky":"20261"}}}"#)
            case "/api/srm/w-locsettingxemdiemdg":
                return (200, #"{"code":200,"data":{"setting":{"loai_setting":\#(setting)}}}"#)
            case "/api/srm/w-kiemtrahoanthanhdg":
                return (200, #"{"code":200,"str_hoan_thanh_dgrl":"\#(pending)"}"#)
            case "/api/srm/w-locdsmonhocchuadg":
                return (200, #"{"code":200,"data":{"ds_mon_hoc_chua_dgrl":[{"hoc_ky":"20261","ma_mon_hoc":"TOAN"}]}}"#)
            case "/api/srm/w-locdsdiemsinhvien":
                return (200, #"{"code":200,"data":\#(grades)}"#)
            default:
                return (200, #"{"code":200,"data":{}}"#)
            }
        }
    }

    func testGradesAreNotEvenRequestedBeforeTheSurvey() async throws {
        let client = try makeClient(gradePortal(setting: 1, pending: "Chưa hoàn thành"))
        do {
            _ = try await client.fetchGrades()
            XCTFail("Phải chờ khảo sát")
        } catch {
            XCTAssertEqual(error as? PortalError, .surveyRequired)
        }
        XCTAssertFalse(PortalStub.paths.contains("/api/srm/w-locdsdiemsinhvien"))
    }

    func testGradesUnlockAfterTheSurvey() async throws {
        let open = try await makeClient(gradePortal(setting: 4, pending: "")).fetchGrades()
        XCTAssertFalse(open.needsSurvey)
        let locked = try await makeClient(gradePortal(setting: 4, pending: "x")).fetchGrades()
        XCTAssertNil(locked.latest)
        let partly = try await makeClient(gradePortal(setting: 3, pending: "x")).fetchGrades()
        XCTAssertEqual(partly.semesters[0].subjects.map(\.isLocked), [true, false])
    }

    func testPagesClosedByTheSchoolStayClosed() async throws {
        let missing = try makeClient(gradePortal(setting: 0, pending: ""))
        do {
            _ = try await missing.fetchPrograms()
            XCTFail("Mục không có trong menu")
        } catch {
            guard case .blocked? = error as? PortalError else { return XCTFail("\(error)") }
        }

        let banned = try makeClient { request in
            if request.url?.path == "/api/dkmh/w-locsinhvieninfo" {
                return (200, #"{"code":200,"data":{"ds_menu_cam_xem":[{"url":"diem","ghi_chu":"Còn nợ học phí"}]}}"#)
            }
            return (200, #"{"code":200,"data":{}}"#)
        }
        do {
            _ = try await banned.fetchGrades()
            XCTFail("Mục đang bị cấm xem")
        } catch {
            XCTAssertEqual(error as? PortalError, .blocked("Còn nợ học phí"))
        }
    }

    func testParallelRequestsRenewTheSessionOnce() async throws {
        let client = try makeClient { request in
            if request.url?.path == "/api/auth/login" {
                return (200, #"{"access_token":"new","refresh_token":"r2"}"#)
            }
            let isFresh = request.value(forHTTPHeaderField: "Authorization") == "Bearer new"
            return isFresh ? (200, #"{"code":200,"data":{"ok":1}}"#) : (200, #"{"code":401,"message":"expired"}"#)
        }
        async let first = client.call("api/a")
        async let second = client.call("api/b")
        let results = try await [first.object("data").int("ok"), second.object("data").int("ok")]
        XCTAssertEqual(results, [1, 1])
        XCTAssertEqual(PortalStub.paths.filter { $0 == "/api/auth/login" }.count, 1)
        let session = await client.session
        XCTAssertEqual(session?.refreshToken, "r2")
        XCTAssertEqual(session?.username, "K1")
    }

    func testYearLoadsOnlySemestersMissingFromTheRegularUpdate() async throws {
        let semesters = """
        {"code":200,"data":{"ds_hoc_ky":[
          {"hoc_ky":20262,"ngay_bat_dau_hk":"11/01/2027","ngay_ket_thuc_hk":"30/05/2027"},
          {"hoc_ky":20261,"ngay_bat_dau_hk":"17/08/2026","ngay_ket_thuc_hk":"10/01/2027"},
          {"hoc_ky":20252,"ngay_bat_dau_hk":"12/01/2026","ngay_ket_thuc_hk":"31/05/2026"},
          {"hoc_ky":20251},{"hoc_ky":20241}]}}
        """
        let client = try makeClient { request in
            switch request.url?.path ?? "" {
            case "/api/sch/w-locdshockytkbuser", "/api/report/w-locdshockylichthisinhvien":
                return (200, semesters)
            case "/api/sch/w-locdstkbtuanusertheohocky":
                return (200, #"{"code":200,"data":{"ds_tuan_tkb":[{"ds_thoi_khoa_bieu":[{"ngay_hoc":"2026-03-02","tiet_bat_dau":1,"so_tiet":2,"ten_mon":"Toán"}]}]}}"#)
            default:
                return (200, #"{"code":200,"data":{"ds_lich_thi":[{"ten_mon":"Toán","ngay_thi":"01/06/2026","gio_bat_dau":"07:00"}]}}"#)
            }
        }
        let now = try XCTUnwrap(VN.day("22/12/2026"))
        let archive = try await client.fetchYear(2026, now: now)
        // Kỳ 20251 không ghi ngày: đoán là 08/2025 đến 01/2026 nên vẫn thuộc năm 2026.
        XCTAssertEqual(archive.classes.keys.sorted(), ["20251", "20252"])
        XCTAssertEqual(archive.exams.keys.sorted(), ["20251", "20252"])
        XCTAssertEqual(archive.classes["20252"]?.map(\.subject), ["Toán"])
        XCTAssertEqual(archive.years, [2026: now])

        let snapshot = try await client.fetchSnapshot(previous: nil, now: now)
        XCTAssertEqual(snapshot.semesters, ["20262", "20261"])
        XCTAssertEqual(snapshot.examSemesters, ["20262", "20261"])
    }

    func testSessionFromAnotherAccountIsIgnored() async throws {
        let client = try makeClient { _ in (200, "{}") }
        await client.adopt(try XCTUnwrap(PortalSession(json: ["access_token": "x", "userName": "K2"])))
        var token = await client.session?.accessToken
        XCTAssertEqual(token, "old")
        await client.adopt(try XCTUnwrap(PortalSession(json: ["access_token": "y", "userName": "K1"])))
        token = await client.session?.accessToken
        XCTAssertEqual(token, "y")
    }
}

/// Trả lời thay cho cổng, không ra mạng.
private final class PortalStub: URLProtocol {
    static var answer: (URLRequest) -> (Int, String) = { _ in (404, "{}") }
    private static let lock = NSLock()
    private static var log: [String] = []

    static var paths: [String] { lock.withLock { log } }

    static func reset() {
        lock.withLock { log = [] }
        answer = { _ in (404, "{}") }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.withLock { Self.log.append(url.path) }
        let (status, body) = Self.answer(request)
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
