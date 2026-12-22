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
    }
}

enum PortalError: LocalizedError, Equatable {
    case invalidCredentials(String)
    case sessionExpired
    case otpRequired
    case mustChangePassword
    case server(String)
    case network(String)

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
        }
    }
}

/// Gọi đúng các API mà trang portal.tnut.edu.vn đang dùng. Chỉ đọc dữ liệu, chỉ gửi tới máy chủ của trường.
actor PortalClient {
    static let origin = URL(string: "https://portal.tnut.edu.vn/")!

    private(set) var session: PortalSession?
    private let credentials: Credentials?
    private let http: URLSession

    init(session: PortalSession? = nil, credentials: Credentials? = nil) {
        self.session = session
        self.credentials = credentials
        let configuration = URLSessionConfiguration.ephemeral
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
        try await login()
    }

    private func authenticate(_ fields: [(String, String)]) async throws -> JSONObject {
        var request = URLRequest(url: Self.origin.appending(path: "api/auth/login"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("0", forHTTPHeaderField: "idpc")
        request.httpBody = Data(Self.formEncode(fields).utf8)
        let (status, json) = try await send(request)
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
        _ = try await loadSemesters("api/sch/w-locdshockytkbuser", ordering: ["name": "hoc_ky", "order_type": 1])
    }

    func fetchSnapshot(previous: Snapshot?, now: Date = Date()) async throws -> Snapshot {
        let semesters = try await loadSemesters(
            "api/sch/w-locdshockytkbuser", ordering: ["name": "hoc_ky", "order_type": 1])
        var classes: [ClassSession] = []
        for semester in PortalParser.relevantSemesters(semesters, now: now) {
            let data = try await post("api/sch/w-locdstkbtuanusertheohocky", filter: [
                "hoc_ky": semester.rawID, "ten_hoc_ky": "", "is_xem_tkb_chung": false,
            ])
            classes += PortalParser.classes(data)
        }

        // Lịch thi lỗi thì vẫn giữ thời khoá biểu mới và lịch thi cũ.
        var exams = previous?.exams ?? []
        var warning: String?
        do {
            exams = try await fetchExams(now: now)
        } catch {
            warning = "Chưa cập nhật được lịch thi. \(error.localizedDescription)"
        }
        return Snapshot(studentName: session?.displayName ?? "Sinh viên", updatedAt: now,
                        classes: PortalParser.merge(classes), exams: exams, warning: warning)
    }

    private func fetchExams(now: Date) async throws -> [Exam] {
        let semesters = try await loadSemesters(
            "api/report/w-locdshockylichthisinhvien", ordering: ["name": NSNull(), "order_type": 1])
        var exams: [Exam] = []
        for semester in PortalParser.relevantSemesters(semesters, now: now) {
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

    private func post(_ path: String, filter: JSONObject,
                      ordering: JSONObject = ["name": NSNull(), "order_type": NSNull()]) async throws -> JSONObject {
        let body = try JSONSerialization.data(withJSONObject: [
            "filter": filter,
            "additional": ["paging": ["limit": 100, "page": 1], "ordering": [ordering]] as JSONObject,
        ] as JSONObject)

        if session == nil { try await login() }
        do {
            return try await postOnce(path, body: body)
        } catch PortalError.sessionExpired {
            try await renewSession()
            return try await postOnce(path, body: body)
        }
    }

    private func postOnce(_ path: String, body: Data) async throws -> JSONObject {
        guard let session else { throw PortalError.sessionExpired }
        var request = URLRequest(url: Self.origin.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(session.idpc, forHTTPHeaderField: "idpc")

        let (status, json) = try await send(request)
        try Self.checkAccountState(status: status, json: json)
        let code = json.int("code") ?? status
        let message = json.text("message")
        if status == 401 || code == 401 || message == "expired" || message == "loggedoff" {
            throw PortalError.sessionExpired
        }
        guard status == 200, code == 200 else { throw PortalError.server(message) }
        return json["data"] as? JSONObject ?? [:]
    }

    private static func checkAccountState(status: Int, json: JSONObject) throws {
        let code = json.int("code")
        if status == 412 || code == 412 { throw PortalError.otpRequired }
        if status == 426 || code == 426 { throw PortalError.mustChangePassword }
    }

    private func send(_ request: URLRequest) async throws -> (Int, JSONObject) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch {
            throw PortalError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject
        if json == nil && status == 200 { throw PortalError.server("phản hồi không đúng định dạng") }
        return (status, json ?? [:])
    }
}
