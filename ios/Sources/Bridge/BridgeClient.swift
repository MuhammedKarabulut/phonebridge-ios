import Foundation
import CryptoKit
import Network
import UIKit

/// Pasif telefondaki Köprü Verici'ye tel üzerinden bağlanan istemci.
/// Handshake: hello (düz) → ready (düz) → anahtar türet → auth (şifreli) → ok (şifreli).
final class BridgeClient {

    enum State: Equatable {
        case idle
        case connecting
        case connected(String)
        case failed(String)

        var isIdle: Bool {
            if case .idle = self { return true }
            return false
        }
    }

    var onState: ((State) -> Void)?
    var onMessage: (([String: Any]) -> Void)?
    var onLog: ((String) -> Void)?

    private let queue = DispatchQueue(label: "pb.client")
    private var conn: NWConnection?
    private var key: SymmetricKey?
    private var rx = Data()
    private var task: Task<Void, Never>?
    private var host = ""
    private var port: UInt16 = 47820
    private var pin = ""
    private let deviceId: String

    init() {
        if let saved = UserDefaults.standard.string(forKey: "deviceId") {
            deviceId = saved
        } else {
            let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
            UserDefaults.standard.set(id, forKey: "deviceId")
            deviceId = id
        }
    }

    // ---------------------------------------------------------------- yaşam

    func start(host: String, port: UInt16, pin: String) {
        stop()
        self.host = host
        self.port = port
        self.pin = pin
        task = Task { [weak self] in await self?.run() }
    }

    func stop() {
        task?.cancel()
        task = nil
        conn?.cancel()
        conn = nil
        key = nil
        rx.removeAll()
        emit(.idle)
    }

    private func emit(_ state: State) {
        DispatchQueue.main.async { [weak self] in self?.onState?(state) }
    }

    private func run() async {
        while !Task.isCancelled {
            do {
                try await connect()
                try await handshake()
                emit(.connected(host))
                try await receiveLoop()
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled {
                    onLog?("Bağlantı sorunu: \(error.localizedDescription)")
                    emit(.failed(error.localizedDescription))
                }
            }
            conn?.cancel()
            conn = nil
            key = nil
            rx.removeAll()
            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    // ------------------------------------------------------------- bağlanma

    private func connect() async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw BridgeError.notConnected
        }
        let c = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        conn = c
        emit(.connecting)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let lock = NSLock()
            var resumed = false
            func finish(_ result: Result<Void, Error>) {
                lock.lock()
                let already = resumed
                resumed = true
                lock.unlock()
                guard !already else { return }
                switch result {
                case .success: cont.resume()
                case .failure(let error): cont.resume(throwing: error)
                }
            }
            c.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(.success(()))
                case .waiting(let error):
                    // Genelde Yerel Ağ izni verilmediğinde buraya düşer.
                    self.onLog?("Bekliyor: \(error.localizedDescription)")
                case .failed(let error):
                    finish(.failure(error))
                case .cancelled:
                    finish(.failure(BridgeError.notConnected))
                default:
                    break
                }
            }
            c.start(queue: self.queue)
            self.queue.asyncAfter(deadline: .now() + 6) {
                finish(.failure(BridgeError.protocolError(
                    "Sunucuya ulaşılamadı. IP doğru mu, aynı Wi-Fi'da mısın ve Yerel Ağ izni verildi mi?")))
                c.cancel()
            }
        }
    }

    private func handshake() async throws {
        let clientNonce = randomBytes(16)
        try sendFrameNow(0, try jsonData([
            "t": "hello", "v": Proto.version,
            "dev": UIDevice.current.name,
            "nonce": b64(clientNonce)
        ]))

        guard let readyFrame = try await nextFrame(),
              let ready = try JSONSerialization.jsonObject(with: readyFrame) as? [String: Any] else {
            throw BridgeError.protocolError("Sunucu yanıtı geçersiz")
        }
        if (ready["t"] as? String) == "error" {
            throw BridgeError.refused(ready["msg"] as? String ?? "Sunucu reddetti")
        }
        guard (ready["t"] as? String) == "ready" else {
            throw BridgeError.protocolError("Beklenmeyen yanıt")
        }
        let serverNonce = b64d(ready["nonce"] as? String ?? "")
        var salt = Data()
        salt.append(clientNonce)
        salt.append(serverNonce)
        key = SymmetricKey(data: pbkdf2(pin: pin, salt: salt,
                                        iterations: Proto.kdfIterations, keyLength: 32))

        try sendFrameNow(1, try jsonData([
            "t": "auth", "dev": UIDevice.current.name, "id": deviceId
        ]))

        guard let ackFrame = try await nextFrame(),
              let ack = try JSONSerialization.jsonObject(with: ackFrame) as? [String: Any] else {
            throw BridgeError.refused("PIN hatalı veya sunucu reddetti")
        }
        guard (ack["t"] as? String) == "ok" else {
            throw BridgeError.refused("PIN hatalı")
        }
    }

    private func receiveLoop() async throws {
        while !Task.isCancelled {
            guard let data = try await receiveChunk() else { return } // EOF
            rx.append(data)
            while let frame = try popFrame() {
                if let object = try? JSONSerialization.jsonObject(with: frame) as? [String: Any] {
                    let callback = onMessage
                    DispatchQueue.main.async { callback?(object) }
                }
            }
        }
    }

    // ----------------------------------------------------------------- okuma

    private func receiveChunk() async throws -> Data? {
        guard let conn else { return nil }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data?, Error>) in
            conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
                if let error {
                    cont.resume(throwing: error)
                } else if let data, !data.isEmpty {
                    cont.resume(returning: data)
                } else if isComplete {
                    cont.resume(returning: nil)
                } else {
                    cont.resume(returning: Data())
                }
            }
        }
    }

    /// Tampondan tam bir çerçeve çıkarır; yoksa nil.
    private func popFrame() throws -> Data? {
        guard rx.count >= 4 else { return nil }
        let length = rx.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        guard length > 0, length < 4 * 1024 * 1024 else {
            rx.removeAll()
            throw BridgeError.protocolError("çerçeve boyu geçersiz")
        }
        guard rx.count >= 4 + Int(length) else { return nil }
        let frame = rx.subdata(in: 4..<(4 + Int(length)))
        rx.removeFirst(4 + Int(length))
        guard let kind = frame.first else { return nil }
        let body = Data(frame.dropFirst())
        if kind == 0 { return body }
        guard let key else { throw BridgeError.protocolError("anahtar yok") }
        return try SecureBox.open(body, key: key)
    }

    private func nextFrame() async throws -> Data? {
        while true {
            if let frame = try popFrame() { return frame }
            guard let chunk = try await receiveChunk() else { return nil }
            rx.append(chunk)
        }
    }

    // -------------------------------------------------------------- gönderme

    func send(_ object: [String: Any]) {
        guard let data = try? jsonData(object) else { return }
        try? sendFrameNow(1, data)
    }

    private func sendFrameNow(_ kind: UInt8, _ body: Data) throws {
        guard let conn else { throw BridgeError.notConnected }
        let payload: Data
        if kind == 0 {
            payload = Data([kind]) + body
        } else {
            guard let key else { throw BridgeError.notConnected }
            payload = Data([1]) + (try SecureBox.seal(body, key: key))
        }
        var length = UInt32(payload.count).bigEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(payload)
        conn.send(content: frame, completion: .contentProcessed { _ in })
    }

    private func jsonData(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [])
    }
}
