import Foundation

struct CallItem: Identifiable {
    let id = UUID()
    let number: String
    let name: String
    let type: Int
    let date: Date
    let duration: Int

    var title: String { name.isEmpty ? number : name }
    var typeLabel: String {
        switch type {
        case 1: return "Gelen"
        case 2: return "Giden"
        case 3: return "Cevapsız"
        case 4: return "Sesli mesaj"
        case 5: return "Reddedilen"
        default: return "Arama"
        }
    }
}

struct ThreadItem: Identifiable {
    let id: Int64
    let number: String
    let name: String
    let snippet: String
    let date: Date
    let unread: Int

    var title: String { name.isEmpty ? number : name }
}

struct SmsItem: Identifiable {
    let id: String
    let number: String
    let body: String
    let date: Date
    let outgoing: Bool
}

struct ContactItem: Identifiable {
    let id: String
    let name: String
    let number: String
    let label: String
}

struct RemoteCall {
    var present = false
    var state = "idle"
    var number = ""
    var name = ""
    var since: Date?
    var muted = false
    var speaker = false

    var title: String { name.isEmpty ? number : name }
}

struct RemoteInfo {
    var device = ""
    var battery = -1
    var carrier = ""
    var dialer = false
    var audioBridge = false
    var sdk = 0
}

extension DateFormatter {
    static let pbTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        return f
    }()
}
