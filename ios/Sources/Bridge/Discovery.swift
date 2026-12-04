import Foundation
import Darwin

/// UDP yayın ile ağdaki Köprü Verici'yi bulur (Android'deki Discovery ile aynı protokol:
/// "PB?1" yayını → {"pb":"offer","name":…,"port":…} yanıtı).
final class Discovery {

    struct Offer: Identifiable, Hashable {
        let id: String
        let name: String
        let host: String
        let port: UInt16
    }

    static let discoveryPort: UInt16 = 47821

    static func scan(timeout: TimeInterval = 2.4,
                     completion: @escaping ([Offer]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var results: [String: Offer] = [:]
            let fd = socket(AF_INET, SOCK_DGRAM, 0)
            guard fd >= 0 else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            defer { close(fd) }

            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes,
                       socklen_t(MemoryLayout<Int32>.size))

            var tv = timeval(tv_sec: 0, tv_usec: 200_000)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv,
                       socklen_t(MemoryLayout<timeval>.size))

            let query = Array("PB?1".utf8)
            let deadline = Date().addingTimeInterval(timeout)
            var round = 0
            var buffer = [UInt8](repeating: 0, count: 512)

            while Date() < deadline {
                if round < 3 {
                    sendBroadcast(fd: fd, query: query)
                    round += 1
                }
                var from = sockaddr_in()
                var fromLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let received = withUnsafeMutablePointer(to: &from) { pointer -> Int in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                        recvfrom(fd, &buffer, buffer.count, 0, address, &fromLen)
                    }
                }
                guard received > 0 else { continue }
                let data = Data(buffer[0..<received])
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      (json["pb"] as? String) == "offer" else { continue }
                let host = String(cString: inet_ntoa(from.sin_addr))
                let port = UInt16(json["port"] as? Int ?? 47820)
                let key = "\(host):\(port)"
                results[key] = Offer(id: key,
                                     name: json["name"] as? String ?? "Verici",
                                     host: host, port: port)
            }

            let list = results.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            DispatchQueue.main.async { completion(list) }
        }
    }

    private static func sendBroadcast(fd: Int32, query: [UInt8]) {
        var target = sockaddr_in()
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = in_port_t(discoveryPort).bigEndian
        target.sin_addr.s_addr = inet_addr("255.255.255.255")
        _ = withUnsafePointer(to: &target) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                sendto(fd, query, query.count, 0, address,
                       socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}
