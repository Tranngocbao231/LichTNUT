import CryptoKit
import Foundation
import Network

/// Chuyển lịch từ ứng dụng sang widget qua 127.0.0.1, không cần quyền App Group.
/// Sideloadly với Apple ID miễn phí không cấp App Group, nên đây là đường chính trong trường hợp đó.
/// Ứng dụng phải đang chạy; widget lưu lại một bản riêng để dùng về sau.
enum SnapshotLink {
    struct Payload: Codable, Equatable, Sendable {
        /// nil nghĩa là đã đăng xuất, widget phải xoá lịch.
        var snapshot: Snapshot?
    }

    static let port: NWEndpoint.Port = 47831

    /// Khoá lấy từ mã thư mục cài đặt. Ứng dụng và widget nằm chung thư mục này,
    /// còn ứng dụng khác trên máy không biết được, nên không đọc trộm hay giả mạo được lịch.
    static func key(for bundle: URL = Bundle.main.bundleURL) -> SymmetricKey? {
        let parts = bundle.pathComponents
        guard let index = parts.firstIndex(where: { $0.hasSuffix(".app") }), index > 0 else { return nil }
        let digest = SHA256.hash(data: Data("vn.lichtnut.link|\(parts[index - 1])".utf8))
        return SymmetricKey(data: digest)
    }

    static func seal(_ payload: Payload, key: SymmetricKey) -> Data? {
        guard let data = try? JSONEncoder().encode(payload),
              let packed = try? (data as NSData).compressed(using: .lzfse) as Data,
              let box = try? ChaChaPoly.seal(packed, using: key) else { return nil }
        return box.combined
    }

    static func open(_ data: Data, key: SymmetricKey) -> Payload? {
        guard let box = try? ChaChaPoly.SealedBox(combined: data),
              let packed = try? ChaChaPoly.open(box, using: key),
              let plain = try? (packed as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: plain)
    }

    /// Trả về nil khi ứng dụng không chạy hoặc dữ liệu không phải của ứng dụng này.
    static func fetch(port: NWEndpoint.Port = SnapshotLink.port, key: SymmetricKey?,
                      timeout: TimeInterval = 3) async -> Payload? {
        guard let key else { return nil }
        return await LinkReader(port: port, key: key).run(timeout: timeout)
    }
}

/// Phía widget. Mọi trạng thái chỉ được đụng tới trên `queue`.
private final class LinkReader: @unchecked Sendable {
    private let connection: NWConnection
    private let key: SymmetricKey
    private let queue = DispatchQueue(label: "vn.lichtnut.link.reader")
    private var buffer = Data()
    private var continuation: CheckedContinuation<SnapshotLink.Payload?, Never>?

    init(port: NWEndpoint.Port, key: SymmetricKey) {
        self.key = key
        connection = NWConnection(host: .ipv4(.loopback), port: port, using: .tcp)
    }

    func run(timeout: TimeInterval) async -> SnapshotLink.Payload? {
        await withCheckedContinuation { continuation in
            queue.async {
                self.continuation = continuation
                self.connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready: self.receive()
                    // "waiting" ở đây là bị từ chối kết nối: ứng dụng không chạy.
                    case .waiting, .failed: self.finish(nil)
                    default: break
                    }
                }
                self.connection.start(queue: self.queue)
                self.queue.asyncAfter(deadline: .now() + timeout) { self.finish(nil) }
            }
        }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
            if let data { self.buffer.append(data) }
            if isComplete {
                guard let payload = SnapshotLink.open(self.buffer, key: self.key) else { return self.finish(nil) }
                // Báo lại một byte để ứng dụng biết widget đã nhận được.
                self.connection.send(content: Data([1]), completion: .contentProcessed { _ in self.finish(payload) })
            } else if error != nil || self.buffer.count > 4_000_000 {
                self.finish(nil)
            } else {
                self.receive()
            }
        }
    }

    private func finish(_ payload: SnapshotLink.Payload?) {
        guard let continuation else { return }
        self.continuation = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        continuation.resume(returning: payload)
    }
}

/// Phía ứng dụng. Chỉ nghe trên 127.0.0.1 nên máy khác trong mạng không kết nối được.
final class SnapshotServer: @unchecked Sendable {
    private let port: NWEndpoint.Port
    private let key: SymmetricKey?
    private let onDelivered: @Sendable () -> Void
    private let queue = DispatchQueue(label: "vn.lichtnut.link.server")
    private var listener: NWListener?
    private var sealed: Data?

    init(port: NWEndpoint.Port = SnapshotLink.port, key: SymmetricKey?, onDelivered: @escaping @Sendable () -> Void) {
        self.port = port
        self.key = key
        self.onDelivered = onDelivered
    }

    func publish(_ snapshot: Snapshot?) {
        guard let key else { return }
        let data = SnapshotLink.seal(SnapshotLink.Payload(snapshot: snapshot), key: key)
        queue.async { self.sealed = data }
    }

    /// Luôn mở lại từ đầu, vì iOS huỷ cổng đang nghe khi ứng dụng bị tạm dừng.
    /// `onReady` chạy khi cổng đã mở, là lúc widget kết nối được.
    func start(onReady: (@Sendable () -> Void)? = nil) {
        queue.async { self.open(attemptsLeft: 5, onReady: onReady) }
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func open(attemptsLeft: Int, onReady: (@Sendable () -> Void)?) {
        listener?.cancel()
        listener = nil
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        guard let fresh = try? NWListener(using: parameters) else { return }
        fresh.newConnectionHandler = { [weak self] connection in self?.serve(connection) }
        fresh.stateUpdateHandler = { [weak self, weak fresh] state in
            if case .ready = state { onReady?() }
            // Cổng cũ có thể chưa kịp đóng: chờ một chút rồi thử lại.
            guard case .failed = state, let self, let fresh, self.listener === fresh, attemptsLeft > 0 else { return }
            self.queue.asyncAfter(deadline: .now() + 0.5) {
                if self.listener === fresh { self.open(attemptsLeft: attemptsLeft - 1, onReady: onReady) }
            }
        }
        listener = fresh
        fresh.start(queue: queue)
    }

    private func serve(_ connection: NWConnection) {
        guard let sealed else { return connection.cancel() }
        connection.start(queue: queue)
        connection.send(content: sealed, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in })
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { data, _, _, _ in
            if let data, !data.isEmpty { self.onDelivered() }
            connection.cancel()
        }
        queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
    }
}
