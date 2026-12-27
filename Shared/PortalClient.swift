import Foundation

struct Credentials: Codable, Equatable, Sendable {
    var username: String
    var password: String
}

struct PortalSession: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var displayName: String
    var idpc: String
    /// Nguyên văn CURRENT_USER, để mở trang của trường trong ứng dụng mà không phải đăng nhập lại.
    var userJSON: String?

    var username: String {
        guard let userJSON, let object = try? JSONSerialization.jsonObject(with: Data(userJSON.utf8)) else { return "" }
        return (object as? JSONObject)?.text("userName") ?? ""
    }

    /// `json` là phản hồi đăng nhập, cũng là nội dung CURRENT_USER trang web lưu trong sessionStorage.
    init?(json: [String: Any], previous: PortalSession? = nil) {
        let token = json.text("access_token")
        guard !token.isEmpty else { return nil }
        accessToken = token
        let refresh = json.text("refresh_token")
        refreshToken = refresh.isEmpty ? (previous?.refreshToken ?? "") : refresh
        let name = json.text("FullName", "name", "userName")
        displayName = name.isEmpty ? (previous?.displayName ?? "Sinh viên") : name
        let unit = json.text("idpc")
        idpc = unit.isEmpty ? (previous?.idpc ?? "0") : unit

        // Trang web cũng gộp phản hồi gia hạn vào thông tin đăng nhập cũ như vậy.
        var user: JSONObject = [:]
        if let old = previous?.userJSON,
           let object = try? JSONSerialization.jsonObject(with: Data(old.utf8)) as? JSONObject { user = object }
        user.merge(json) { _, new in new }
        user["access_token"] = accessToken
        user["refresh_token"] = refreshToken
        userJSON = (try? JSONSerialization.data(withJSONObject: user, options: .sortedKeys))
            .flatMap { String(data: $0, encoding: .utf8) }
    }
}

enum PortalError: LocalizedError, Equatable {
    case invalidCredentials(String)
    case sessionExpired
    case otpRequired
    case mustChangePassword
    case server(String)
    case network(String)
    /// Cổng không cho tài khoản này xem mục đang mở.
    case blocked(String)
    /// Trường khoá xem điểm tới khi làm xong khảo sát đánh giá.
    case surveyRequired
    case noData

    var errorDescription: String? {
        switch self {
        case .invalidCredentials(let message):
            return message.isEmpty ? "Sai tài khoản hoặc mật khẩu." : message
        case .sessionExpired:
            return "Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại."
        case .otpRequired:
            return "Tài khoản cần xác thực OTP. Hãy chọn “Đăng nhập trên trang của trường”."
        case .mustChangePassword:
            return "Cổng sinh viên yêu cầu đổi mật khẩu. Hãy đổi trên portal.tnut.edu.vn rồi đăng nhập lại."
        case .server(let message):
            return message.isEmpty ? "Cổng sinh viên đang gặp lỗi. Hãy thử lại sau." : "Cổng sinh viên báo: \(message)"
        case .network(let message):
            return "Không kết nối được cổng sinh viên. \(message)"
        case .blocked(let message):
            return message.isEmpty ? "Cổng đang khoá mục này. Hãy mở trang của trường để xem lý do." : message
        case .surveyRequired:
            return "Trường chỉ cho xem điểm sau khi bạn hoàn thành khảo sát đánh giá."
        case .noData:
            return "Cổng chưa có dữ liệu cho mục này."
        }
    }
}

/// Gọi đúng các API mà trang portal.tnut.edu.vn đang dùng. Chỉ đọc dữ liệu, chỉ gửi tới máy chủ của trường.
/// Cả ứng dụng dùng chung một PortalClient, vì mỗi lần gia hạn cổng có thể đổi refresh token.
actor PortalClient {
    static let origin = URL(string: "https://portal.tnut.edu.vn/")!

    private(set) var session: PortalSession?
    private var credentials: Credentials?
    private let http: URLSession
    private var renewal: Task<Void, Error>?
    var userInfoCache: JSONObject?
    var menuCache: [MenuEntry]?

    init(session: PortalSession? = nil, credentials: Credentials? = nil,
         configuration: URLSessionConfiguration = .ephemeral) {
        self.session = session
        self.credentials = credentials
        configuration.timeoutIntervalForRequest = 30
        http = URLSession(configuration: configuration)
    }

    // MARK: Đăng nhập

    func login() async throws {
        guard let credentials else { throw PortalError.sessionExpired }
        let json = try await authenticate([
            ("grant_type", "password"),
            ("username", credentials.username),
            ("password", credentials.password),
            ("uri", Self.origin.absoluteString + "#/"),
            ("vaitro", ""),
            ("mgr", "0"),
        ])
        guard let fresh = PortalSession(json: json) else {
            let message = json.text("message", "error")
            let isGeneric = message.isEmpty || message.lowercased().hasPrefix("invalid")
            throw PortalError.invalidCredentials(isGeneric ? "" : message)
        }
        session = fresh
    }

    /// Nhận phiên trang web vừa gia hạn, để hai bên không dùng refresh token cũ của nhau.
    func adopt(_ fresh: PortalSession) {
        guard let current = session, current.username.isEmpty || fresh.username == current.username else { return }
        session = fresh
    }

    /// Nhiều yêu cầu cùng hết hạn thì chỉ gia hạn một lần. `token` là token vừa bị từ chối.
    func renew(replacing token: String?) async throws {
        if let renewal { return try await renewal.value }
        if let current = session?.accessToken, current != token { return }
        let task = Task { try await renewSession() }
        renewal = task
        defer { renewal = nil }
        try await task.value
    }

    private func renewSession() async throws {
        if let current = session, !current.refreshToken.isEmpty {
            let json = try await authenticate([
                ("grant_type", "refresh_token"),
                ("refresh_token", current.refreshToken),
            ])
            if let fresh = PortalSession(json: json, previous: current) {
                session = fresh
                return
            }
        }
        do {
            try await login()
        } catch PortalError.invalidCredentials(let message) {
            // Không thử lại mật khẩu sai, tránh bị khoá tài khoản.
            credentials = nil
            throw PortalError.invalidCredentials(message)
        }
    }

    private func authenticate(_ fields: [(String, String)]) async throws -> JSONObject {
        var request = URLRequest(url: Self.origin.appending(path: "api/auth/login"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("0", forHTTPHeaderField: "idpc")
        request.httpBody = Data(Self.formEncode(fields).utf8)
        let (status, payload) = try await send(request)
        let json = payload as? JSONObject ?? [:]
        try Self.checkAccountState(status: status, json: json)
        if status >= 500 { throw PortalError.server("") }
        return json
    }

    static func formEncode(_ fields: [(String, String)]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
    }

    // MARK: Lấy lịch

    /// Kiểm tra phiên còn dùng được, ví dụ sau khi đăng nhập bằng trang web.
    func verify() async throws {
        _ = try await classSemesters()
    }

    func fetchSnapshot(previous: Snapshot?, now: Date = Date()) async throws -> Snapshot {
        let semesters = PortalParser.relevantSemesters(try await classSemesters(), now: now)
        var classes: [ClassSession] = []
        for semester in semesters { classes += try await loadClasses(semester) }

        // Lịch thi lỗi thì vẫn giữ thời khoá biểu mới và lịch thi cũ.
        var exams = previous?.exams ?? []
        var examKeys = previous?.examSemesters
        var warning: String?
        do {
            let near = PortalParser.relevantSemesters(try await examSemesters(), now: now)
            exams = try await loadExams(near)
            examKeys = near.map(\.key)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            warning = "Chưa cập nhật được lịch thi. \(error.localizedDescription)"
        }
        return Snapshot(studentName: session?.displayName ?? "Sinh viên", updatedAt: now,
                        classes: PortalParser.merge(classes), exams: exams, warning: warning,
                        semesters: semesters.map(\.key), examSemesters: examKeys)
    }

    /// Các học kỳ trong năm này mà `fetchSnapshot` không lấy, vì cách hôm nay quá xa.
    func fetchYear(_ year: Int, now: Date = Date()) async throws -> SemesterArchive {
        var archive = SemesterArchive()
        for semester in PortalParser.otherSemesters(try await classSemesters(), year: year, now: now) {
            archive.classes[semester.key] = try await loadClasses(semester)
        }
        for semester in PortalParser.otherSemesters(try await examSemesters(), year: year, now: now) {
            archive.exams[semester.key] = try await loadExams([semester])
        }
        archive.years[year] = now
        return archive
    }

    private func classSemesters() async throws -> [Semester] {
        try await loadSemesters("api/sch/w-locdshockytkbuser", ordering: ["name": "hoc_ky", "order_type": 1])
    }

    private func examSemesters() async throws -> [Semester] {
        try await loadSemesters("api/report/w-locdshockylichthisinhvien", ordering: ["name": NSNull(), "order_type": 1])
    }

    private func loadClasses(_ semester: Semester) async throws -> [ClassSession] {
        PortalParser.classes(try await post("api/sch/w-locdstkbtuanusertheohocky", filter: [
            "hoc_ky": semester.rawID, "ten_hoc_ky": "", "is_xem_tkb_chung": false,
        ]))
    }

    private func loadExams(_ semesters: [Semester]) async throws -> [Exam] {
        var exams: [Exam] = []
        for semester in semesters {
            // Cuối kỳ xếp trước để khi trùng thì giữ bản cuối kỳ.
            exams += try await loadExams(semester, isMidterm: false)
            // Trường có thể không mở mục thi giữa kỳ; khi đó vẫn giữ lịch cuối kỳ.
            exams += (try? await loadExams(semester, isMidterm: true)) ?? []
        }
        return PortalParser.merge(exams)
    }

    private func loadExams(_ semester: Semester, isMidterm: Bool) async throws -> [Exam] {
        let data = try await post("api/epm/w-locdslichthisvtheohocky", filter: [
            "hoc_ky": semester.rawID, "is_giua_ky": isMidterm,
        ])
        return PortalParser.exams(data, isMidterm: isMidterm)
    }

    private func loadSemesters(_ path: String, ordering: JSONObject) async throws -> [Semester] {
        PortalParser.semesters(try await post(path, filter: ["is_tieng_anh": NSNull()], ordering: ordering))
    }

    // MARK: Gửi yêu cầu

    func post(_ path: String, filter: JSONObject, ordering: JSONObject = ["name": NSNull(), "order_type": NSNull()],
              limit: Int = 100) async throws -> JSONObject {
        try await call(path, body: [
            "filter": filter,
            "additional": ["paging": ["limit": limit, "page": 1], "ordering": [ordering]] as JSONObject,
        ]).object("data")
    }

    /// Toàn bộ phản hồi, sau khi cổng báo thành công.
    func call(_ path: String, body: JSONObject? = nil) async throws -> JSONObject {
        let json = try await exchange(path, body: body) as? JSONObject ?? [:]
        guard (json.int("code") ?? 200) == 200 else { throw PortalError.server(PortalParser.message(json.text("message"))) }
        return json
    }

    /// Phản hồi nguyên trạng. Tự gia hạn phiên một lần nếu token hết hạn.
    func exchange(_ path: String, body: JSONObject? = nil) async throws -> Any {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        if session == nil { try await renew(replacing: nil) }
        let token = session?.accessToken
        do {
            return try await exchangeOnce(path, body: data)
        } catch PortalError.sessionExpired {
            try await renew(replacing: token)
            return try await exchangeOnce(path, body: data)
        }
    }

    private func exchangeOnce(_ path: String, body: Data?) async throws -> Any {
        guard let session else { throw PortalError.sessionExpired }
        guard let url = URL(string: path, relativeTo: Self.origin) else { throw PortalError.server("") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body ?? Data()
        // Trang web gửi nội dung rỗng dạng text/plain cho các API không có tham số.
        request.setValue(body == nil ? "text/plain" : "application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(session.idpc, forHTTPHeaderField: "idpc")

        let (status, payload) = try await send(request)
        let json = payload as? JSONObject ?? [:]
        try Self.checkAccountState(status: status, json: json)
        let message = json.text("message")
        if status == 401 || json.int("code") == 401 || message == "expired" || message == "loggedoff" {
            throw PortalError.sessionExpired
        }
        guard status == 200 else { throw PortalError.server(PortalParser.message(message)) }
        return payload ?? JSONObject()
    }

    private static func checkAccountState(status: Int, json: JSONObject) throws {
        let code = json.int("code")
        if status == 412 || code == 412 { throw PortalError.otpRequired }
        if status == 426 || code == 426 { throw PortalError.mustChangePassword }
    }

    private func send(_ request: URLRequest) async throws -> (Int, Any?) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch {
            // Rời màn hình khi đang tải thì không phải lỗi mạng.
            if Task.isCancelled { throw CancellationError() }
            throw PortalError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let payload = try? JSONSerialization.jsonObject(with: data)
        if payload == nil && status == 200 { throw PortalError.server("phản hồi không đúng định dạng") }
        return (status, payload)
    }
}
