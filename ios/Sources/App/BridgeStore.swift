import Foundation
import Contacts

/// Alıcı tarafın tüm durumu: bağlantı, aramalar, mesajlar, rehber, ses.
final class BridgeStore: ObservableObject {

    static let shared = BridgeStore()

    @Published var state: BridgeClient.State = .idle
    @Published var info = RemoteInfo()
    @Published var calls: [CallItem] = []
    @Published var threads: [ThreadItem] = []
    @Published var messages: [String: [SmsItem]] = [:]
    @Published var contacts: [ContactItem] = []
    @Published var call = RemoteCall()
    @Published var audioOn = false
    @Published var log: [String] = []
    @Published var lastError: String?
    @Published var contactsLoaded = false
    @Published var callExpecting = false

    private let client = BridgeClient()
    private var pending: [String: (Bool, String) -> Void] = [:]
    private var seq = 1
    private var lastSeen = Date()

    private init() {
        client.onState = { [weak self] state in
            guard let self else { return }
            self.state = state
            if case .connected = state {
                self.lastSeen = Date()
                self.sendCommand("refresh")
            }
        }
        client.onMessage = { [weak self] message in self?.handle(message) }
        client.onLog = { [weak self] line in self?.appendLog(line) }
    }

    /// Çökme teşhisi: her adımı diske yaz, uygulama açılışında son adımı göster.
    static func crumb(_ step: String) {
        UserDefaults.standard.set("\(Self.clock()) \(step)", forKey: "lastCrumb")
    }

    static func lastCrumb() -> String {
        UserDefaults.standard.string(forKey: "lastCrumb") ?? "—"
    }

    private static func clock() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }

    // ------------------------------------------------------------- ayarlar

    var host: String {
        get { UserDefaults.standard.string(forKey: "host") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "host") }
    }

    var pin: String {
        get { UserDefaults.standard.string(forKey: "pin") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "pin") }
    }

    var paired: Bool {
        get { UserDefaults.standard.bool(forKey: "paired") }
        set { UserDefaults.standard.set(newValue, forKey: "paired") }
    }

    var playGain: Float {
        get { let v = UserDefaults.standard.float(forKey: "playGain"); return v <= 0 ? 2.0 : v }
        set { UserDefaults.standard.set(newValue, forKey: "playGain") }
    }

    var micGain: Float {
        get { let v = UserDefaults.standard.float(forKey: "micGain"); return v <= 0 ? 1.6 : v }
        set { UserDefaults.standard.set(newValue, forKey: "micGain") }
    }

    // ------------------------------------------------------------ bağlantı

    func connect() {
        // Kullanıcı "192.168.1.126:47820" gibi yazsa da çalışsın.
        var clean = host.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["http://", "https://"] {
            if clean.lowercased().hasPrefix(prefix) { clean.removeFirst(prefix.count) }
        }
        if let slash = clean.firstIndex(of: "/") { clean = String(clean[..<slash]) }
        if let colon = clean.lastIndex(of: ":") { clean = String(clean[..<colon]) }
        clean = clean.trimmingCharacters(in: .whitespaces)
        let cleanPin = pin.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, cleanPin.count >= 4 else {
            lastError = "Adres ve PIN gerekli"
            return
        }
        host = clean
        BridgeStore.crumb("connect() \(clean):47820")
        client.start(host: clean, port: 47820, pin: cleanPin)
    }

    func disconnect() {
        client.stop()
        audioOn = false
        CallAudio.shared.stop()
    }

    func forget() {
        disconnect()
        paired = false
        host = ""
        pin = ""
        calls = []
        threads = []
        messages = [:]
        contacts = []
    }

    func sendCommand(_ action: String, _ params: [String: Any] = [:],
                     completion: ((Bool, String) -> Void)? = nil) {
        let id = String(seq)
        seq += 1
        var payload: [String: Any] = ["t": "cmd", "id": id, "a": action]
        params.forEach { payload[$0.key] = $0.value }
        if let completion {
            pending[id] = completion
        }
        client.send(payload)
    }

    // ------------------------------------------------------------- eylemler

    func refresh() { sendCommand("refresh") }

    func loadContacts() {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { [weak self] granted, _ in
            guard let self else { return }
            guard granted else {
                DispatchQueue.main.async { self.lastError = "Rehber izni verilmedi" }
                return
            }
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey,
                        CNContactPhoneNumbersKey, CNContactOrganizationNameKey] as [CNKeyDescriptor]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var found: [ContactItem] = []
            var seen = Set<String>()
            try? store.enumerateContacts(with: request) { contact, _ in
                let name = [contact.givenName, contact.familyName]
                    .filter { !$0.isEmpty }.joined(separator: " ")
                let display = name.isEmpty ? contact.organizationName : name
                for phone in contact.phoneNumbers {
                    let number = phone.value.stringValue
                    let digits = number.filter { $0.isNumber }
                    guard digits.count >= 6, !seen.contains(digits), !display.isEmpty else { continue }
                    seen.insert(digits)
                    found.append(ContactItem(id: digits, name: display,
                                             number: number, label: Self.label(phone.label)))
                    if found.count >= 2000 { return }
                }
            }
            let sorted = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            DispatchQueue.main.async {
                self.contacts = sorted
                self.contactsLoaded = true
            }
        }
    }

    private static func label(_ label: String?) -> String {
        guard let label else { return "Telefon" }
        if label.contains("Mobile") { return "Cep" }
        if label.contains("Home") { return "Ev" }
        if label.contains("Work") { return "İş" }
        return "Telefon"
    }

    func answer(speaker: Bool = false) {
        sendCommand("answer")
        if speaker { sendCommand("speaker", ["on": true]) }
    }

    func reject() { sendCommand("reject") }
    func hangup() { sendCommand("hangup") }
    func toggleMute(_ on: Bool) { call.muted = on; sendCommand("mute", ["on": on]) }
    func toggleSpeaker(_ on: Bool) { call.speaker = on; sendCommand("speaker", ["on": on]) }
    func dtmf(_ digit: String) { sendCommand("dtmf", ["digit": digit]) }
    func callBack(_ number: String) { placeCall(number) }

    /// Alıcıdan arama başlatır: arama ekranı hemen açılır, pasif telefon numarayı çevirir.
    func placeCall(_ number: String) {
        let clean = number.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        call = RemoteCall(present: true, state: "dialing", number: clean,
                          name: name(for: clean), since: nil, muted: false, speaker: false)
        callExpecting = true
        sendCommand("call", ["number": clean])
        // Pasif telefon 10 saniye içinde durum göndermezse ekranı boş bırakma.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.callExpecting, self.call.state == "dialing" else { return }
            self.call = RemoteCall()
            self.callExpecting = false
            self.lastError = "Arama başlatılamadı (pasif telefondan yanıt yok)"
        }
    }

    func sendMessage(to: String, body: String, completion: @escaping (Bool, String) -> Void) {
        sendCommand("send_sms", ["to": to, "body": body], completion: completion)
    }

    func loadMessages(threadId: Int64, number: String) {
        sendCommand("messages", ["thread": threadId, "num": number])
    }

    // ---------------------------------------------------------------- ses

    func startAudio() {
        guard !CallAudio.shared.isRunning else { return }
        sendCommand("audio_start") { [weak self] ok, message in
            guard let self else { return }
            guard ok else {
                self.audioOn = false
                self.lastError = message.isEmpty ? "Ses köprüsü açılamadı" : message
                return
            }
            let audio = CallAudio.shared
            audio.onLog = { [weak self] line in self?.appendLog(line) }
            audio.onUplink = { [weak self] data in
                self?.client.send(["t": "audio", "dir": "up", "d": b64(data)])
            }
            let started = audio.start()
            self.audioOn = started
            if !started { self.lastError = "Ses motoru açılamadı" }
        }
    }

    func stopAudio() {
        sendCommand("audio_stop")
        CallAudio.shared.stop()
        audioOn = false
    }

    // ------------------------------------------------------------- çözümleme

    func name(for number: String) -> String {
        let key = Self.key(number)
        return contacts.first { Self.key($0.number) == key }?.name ?? ""
    }

    static func key(_ number: String) -> String {
        let digits = number.filter { $0.isNumber }
        if digits.count >= 7 {
            return digits.count > 10 ? String(digits.suffix(10)) : digits
        }
        return number.trimmingCharacters(in: .whitespaces).lowercased()
    }

    private func handle(_ message: [String: Any]) {
        lastSeen = Date()
        let type = message["t"] as? String ?? ""
        switch type {
        case "welcome":
            info.device = message["dev"] as? String ?? info.device
            appendLog("Hoş geldin: \(info.device)")

        case "status":
            info.device = message["dev"] as? String ?? info.device
            info.battery = message["battery"] as? Int ?? -1
            info.carrier = message["carrier"] as? String ?? ""
            info.dialer = message["dialer"] as? Bool ?? false
            info.audioBridge = message["audioBridge"] as? Bool ?? false
            info.sdk = message["sdk"] as? Int ?? 0
            let callState = message["call"] as? String ?? "idle"
            if callState == "idle" {
                if call.present { call = RemoteCall() }
                if audioOn { CallAudio.shared.stop(); audioOn = false }
            } else if call.state != callState {
                call.present = true
                call.state = callState
                call.number = message["callNum"] as? String ?? call.number
                let remoteName = message["callName"] as? String ?? ""
                call.name = remoteName.isEmpty ? name(for: call.number) : remoteName
            }

        case "calls":
            let items = message["items"] as? [[String: Any]] ?? []
            calls = items.compactMap { item in
                let number = item["num"] as? String ?? ""
                guard !number.isEmpty else { return nil }
                let remoteName = item["name"] as? String ?? ""
                return CallItem(number: number,
                                name: remoteName.isEmpty ? name(for: number) : remoteName,
                                type: item["type"] as? Int ?? 0,
                                date: Date(timeIntervalSince1970: Double(item["date"] as? Int64 ?? 0) / 1000),
                                duration: item["dur"] as? Int ?? 0)
            }

        case "threads":
            let items = message["items"] as? [[String: Any]] ?? []
            threads = items.compactMap { item in
                let number = item["num"] as? String ?? ""
                guard !number.isEmpty else { return nil }
                let remoteName = item["name"] as? String ?? ""
                return ThreadItem(id: item["id"] as? Int64 ?? 0,
                                  number: number,
                                  name: remoteName.isEmpty ? name(for: number) : remoteName,
                                  snippet: item["snippet"] as? String ?? "",
                                  date: Date(timeIntervalSince1970: Double(item["date"] as? Int64 ?? 0) / 1000),
                                  unread: item["unread"] as? Int ?? 0)
            }

        case "messages":
            let number = message["num"] as? String ?? ""
            let items = message["items"] as? [[String: Any]] ?? []
            let key = Self.key(number)
            guard !key.isEmpty else { return }
            messages[key] = items.map { item in
                SmsItem(id: String(item["id"] as? Int64 ?? 0),
                        number: item["num"] as? String ?? number,
                        body: item["body"] as? String ?? "",
                        date: Date(timeIntervalSince1970: Double(item["date"] as? Int64 ?? 0) / 1000),
                        outgoing: (item["type"] as? Int ?? 0) == 2)
            }

        case "contacts":
            let items = message["items"] as? [[String: Any]] ?? []
            if contacts.isEmpty {
                contacts = items.map {
                    ContactItem(id: Self.key($0["num"] as? String ?? UUID().uuidString),
                                name: $0["name"] as? String ?? "",
                                number: $0["num"] as? String ?? "",
                                label: $0["label"] as? String ?? "Telefon")
                }
            }

        case "incoming_call":
            let number = message["num"] as? String ?? ""
            let remoteName = message["name"] as? String ?? ""
            callExpecting = false
            call = RemoteCall(present: true, state: "ringing", number: number,
                              name: remoteName.isEmpty ? name(for: number) : remoteName,
                              since: nil, muted: false, speaker: false)
            appendLog("Gelen arama: \(call.title)")

        case "call_update":
            let newState = message["state"] as? String ?? "ended"
            callExpecting = false
            if newState == "ended" || newState == "idle" {
                call = RemoteCall()
                CallAudio.shared.stop()
                audioOn = false
            } else {
                call.present = true
                call.state = newState
                if let since = message["since"] as? Int64, since > 0 {
                    call.since = Date(timeIntervalSince1970: Double(since) / 1000)
                } else if newState == "active", call.since == nil {
                    call.since = Date()
                }
                call.muted = message["muted"] as? Bool ?? call.muted
                call.speaker = message["speaker"] as? Bool ?? call.speaker
            }

        case "incoming_sms":
            let number = message["num"] as? String ?? ""
            let remoteName = message["name"] as? String ?? ""
            let item = SmsItem(id: String(message["ts"] as? Int64 ?? 0),
                               number: number,
                               body: message["body"] as? String ?? "",
                               date: Date(),
                               outgoing: false)
            let key = Self.key(number)
            messages[key, default: []].append(item)
            let title = remoteName.isEmpty ? name(for: number) : remoteName
            if let index = threads.firstIndex(where: { Self.key($0.number) == key }) {
                let old = threads[index]
                threads[index] = ThreadItem(id: old.id, number: old.number, name: title,
                                            snippet: item.body, date: item.date, unread: old.unread + 1)
            } else {
                threads.insert(ThreadItem(id: 0, number: number, name: title,
                                          snippet: item.body, date: item.date, unread: 1), at: 0)
            }
            appendLog("SMS: \(title)")

        case "sms_sent":
            let to = message["to"] as? String ?? ""
            let body = message["body"] as? String ?? ""
            let key = Self.key(to)
            messages[key, default: []].append(SmsItem(id: UUID().uuidString, number: to,
                                                      body: body, date: Date(), outgoing: true))

        case "ack":
            let id = message["id"] as? String ?? ""
            let ok = message["ok"] as? Bool ?? false
            let error = message["err"] as? String ?? ""
            let infoText = message["info"] as? String ?? ""
            if let completion = pending.removeValue(forKey: id) {
                completion(ok, error.isEmpty ? infoText : error)
            }
            if !ok, !error.isEmpty { lastError = error }

        case "audio":
            let direction = message["dir"] as? String ?? ""
            if direction == "down", let encoded = message["d"] as? String {
                CallAudio.shared.play(b64d(encoded))
            } else if direction == "state" {
                if !(message["on"] as? Bool ?? true) {
                    CallAudio.shared.stop()
                    audioOn = false
                }
            }

        default:
            break
        }
    }

    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            self.log.insert(line, at: 0)
            if self.log.count > 200 { self.log.removeLast() }
        }
    }
}
