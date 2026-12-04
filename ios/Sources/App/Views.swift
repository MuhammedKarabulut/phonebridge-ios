import SwiftUI

// ------------------------------------------------------------------ eşleşme

struct PairView: View {
    @EnvironmentObject private var store: BridgeStore
    @State private var host = ""
    @State private var pin = ""
    @State private var busy = false
    @State private var offers: [Discovery.Offer] = []
    @State private var scanning = false
    @State private var crumb = BridgeStore.lastCrumb()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16).fill(Pb.teal.opacity(0.15))
                        Image(systemName: "phone.fill").foregroundStyle(Pb.teal)
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Köprü").font(.largeTitle.bold()).foregroundStyle(Pb.text)
                        Text("ALICI · iPHONE").font(.caption2).tracking(1.5).foregroundStyle(Pb.faint)
                    }
                    Spacer()
                }
                .padding(.top, 24)

                Text("Pasif telefonun aramalarını ve mesajlarını bu telefondan yönet.")
                    .font(.subheadline).foregroundStyle(Pb.dim)

                PbCard {
                    Text("BAĞLANTI").font(.caption2).tracking(1.2).foregroundStyle(Pb.faint)
                    TextField("Sunucu IP (ör. 192.168.1.126)", text: $host)
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .font(.system(.body, design: .monospaced))
                        .padding(10)
                        .background(Pb.surface2)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    SecureField("6 haneli PIN", text: $pin)
                        .keyboardType(.numberPad)
                        .font(.system(.title3, design: .monospaced))
                        .padding(10)
                        .background(Pb.surface2)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("PIN ve IP, pasif telefondaki Köprü Verici ekranında yazar.")
                        .font(.caption2).foregroundStyle(Pb.faint)

                    Button {
                        scanning = true
                        offers = []
                        Discovery.scan { list in
                            offers = list
                            scanning = false
                            if host.isEmpty, let first = list.first { host = first.host }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if scanning {
                                ProgressView().scaleEffect(0.7).tint(Pb.teal)
                            } else {
                                Image(systemName: "wifi")
                            }
                            Text(scanning ? "Aranıyor…" : "Ağdaki cihazları ara")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            if !offers.isEmpty {
                                Text("\(offers.count)").font(.caption).foregroundStyle(Pb.dim)
                            }
                        }
                        .foregroundStyle(Pb.teal)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(scanning)

                    ForEach(offers) { offer in
                        Button {
                            host = offer.host
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: host == offer.host
                                      ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(host == offer.host ? Pb.mint : Pb.faint)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(offer.name).font(.subheadline).foregroundStyle(Pb.text)
                                    Text(offer.host + ":" + String(offer.port))
                                        .font(.caption2).foregroundStyle(Pb.dim)
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    busy = true
                    store.host = host.trimmingCharacters(in: .whitespaces)
                    store.pin = pin.trimmingCharacters(in: .whitespaces)
                    store.connect()
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.black) }
                        Text(busy ? "Bağlanıyor…" : "Bağlan")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Pb.amber)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .disabled(host.isEmpty || pin.count < 4)

                Button {
                    // Bağlanmadan da uygulamayı göster: sekmeler, ekranlar, ayarlar.
                    store.paired = true
                } label: {
                    Text("Bağlanmadan göz at")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Pb.teal)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)

                HStack(spacing: 8) {
                    Circle()
                        .fill(colorForState)
                        .frame(width: 8, height: 8)
                    Text(labelForState).font(.caption).foregroundStyle(Pb.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 4)

                if case .failed(let why) = store.state {
                    Text(why)
                        .font(.caption2)
                        .foregroundStyle(Pb.coral)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("Bu ekranda takılırsan \"Son adım\" satırındaki metni bana yaz.")
                    .font(.caption2)
                    .foregroundStyle(Pb.faint)

                Text("Bağlanamıyorsan: iPhone Ayarlar → Köprü Alıcı → Yerel Ağ açık mı, "
                     + "iki cihaz aynı Wi-Fi'da mı, IP doğru mu?")
                    .font(.caption2)
                    .foregroundStyle(Pb.faint)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Son adım: " + crumb)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Pb.faint)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 40)
            }
            .padding(.horizontal, 20)
        }
        .onAppear {
            host = store.host
            pin = store.pin
            crumb = BridgeStore.lastCrumb()
        }
        .onChange(of: store.state) { state in
            switch state {
            case .connected:
                busy = false
                store.paired = true
            case .failed:
                busy = false
            default:
                break
            }
        }
    }

    private var colorForState: Color {
        switch store.state {
        case .connected: return Pb.mint
        case .connecting: return Pb.amber
        case .failed: return Pb.coral
        case .idle: return Pb.faint
        }
    }

    private var labelForState: String {
        switch store.state {
        case .connected(let peer): return "Bağlandı: \(peer)"
        case .connecting: return "Bağlanıyor…"
        case .failed(let why): return why
        case .idle: return "Bağlı değil"
        }
    }
}

// ------------------------------------------------------------------- ana ekran

struct HomeView: View {
    @EnvironmentObject private var store: BridgeStore
    @State private var tab = 0
    @State private var showCompose = false
    @State private var composeTo = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView(selection: $tab) {
                CallsView().tabItem { Label("Aramalar", systemImage: "phone") }.tag(0)
                ContactsView(onCall: { store.callBack($0) },
                             onMessage: { composeTo = $0; showCompose = true })
                    .tabItem { Label("Kişiler", systemImage: "person.crop.circle") }.tag(1)
                MessagesView().tabItem { Label("Mesajlar", systemImage: "message") }.tag(2)
                SettingsView().tabItem { Label("Ayarlar", systemImage: "gearshape") }.tag(3)
            }
            .tint(Pb.amber)
        }
        .sheet(isPresented: $showCompose) {
            ComposeView(initialTo: composeTo)
                .environmentObject(store)
        }
        .onAppear {
            // Bağlantı yalnızca eşleşme ekranında/uygulama açılışında kurulur.
            // Burada tekrar connect() çağırmak bağlantıyı koparıp yeniden kuruyordu.
            BridgeStore.crumb("ui: ana ekran açıldı")
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13).fill(Pb.teal.opacity(0.15))
                    Image(systemName: "phone.fill").foregroundStyle(Pb.teal).font(.system(size: 17))
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Köprü").font(.headline).foregroundStyle(Pb.text)
                    Text(store.info.device.isEmpty ? "Verici bekleniyor" : store.info.device)
                        .font(.caption2).foregroundStyle(Pb.dim).lineLimit(1)
                }
                Spacer()
                PbPill(text: connectionLabel, tint: connectionColor)
            }
            HStack(spacing: 6) {
                if store.info.battery >= 0 {
                    PbPill(text: "\(store.info.battery)%", tint: store.info.battery > 20 ? Pb.mint : Pb.coral)
                }
                if !store.info.carrier.isEmpty {
                    PbPill(text: store.info.carrier, tint: Pb.dim)
                }
                PbPill(text: store.info.dialer ? "Arama kontrolü açık" : "Sınırlı kontrol",
                       tint: store.info.dialer ? Pb.mint : Pb.amber)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var connectionColor: Color {
        switch store.state {
        case .connected: return Pb.mint
        case .connecting: return Pb.amber
        case .failed: return Pb.amber
        case .idle: return Pb.faint
        }
    }

    private var connectionLabel: String {
        switch store.state {
        case .connected: return "Bağlı"
        case .connecting: return "Bağlanıyor"
        case .failed: return "Bağlanıyor"
        case .idle: return "Kapalı"
        }
    }
}

// ------------------------------------------------------------------- aramalar

struct CallsView: View {
    @EnvironmentObject private var store: BridgeStore
    @State private var showDialPad = false

    var body: some View {
        List {
            ForEach(store.calls) { item in
                HStack(spacing: 12) {
                    PbAvatar(text: initials(item.name, item.number), tint: avatarColor(item.number))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Pb.text).lineLimit(1)
                        Text("\(item.typeLabel) · \(DateFormatter.pbTime.string(from: item.date))")
                            .font(.caption2).foregroundStyle(Pb.dim)
                    }
                    Spacer()
                    Button {
                        store.callBack(item.number)
                    } label: {
                        Image(systemName: "phone.fill")
                            .foregroundStyle(Pb.mint)
                            .padding(9)
                            .background(Pb.surface2)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.borderless)
                }
                .listRowBackground(Pb.surface)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { store.refresh() }
        .overlay {
            if store.calls.isEmpty {
                ContentUnavailableViewCompat(title: "Arama kaydı yok",
                                             message: "Pasif telefondaki aramalar burada listelenir.")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button { showDialPad = true } label: {
                Image(systemName: "circle.grid.3x3.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.black)
                    .frame(width: 58, height: 58)
                    .background(Pb.mint)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .padding(22)
        }
        .sheet(isPresented: $showDialPad) {
            DialPadView().environmentObject(store)
        }
    }
}

// --------------------------------------------------------------------- rehber

struct ContactsView: View {
    @EnvironmentObject private var store: BridgeStore
    let onCall: (String) -> Void
    let onMessage: (String) -> Void

    @State private var query = ""

    var body: some View {
        let filtered = store.contacts.filter {
            query.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.number.contains(query)
        }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Pb.faint)
                TextField("Kişi ara…", text: $query)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Pb.faint)
                    }
                }
            }
            .padding(10)
            .background(Pb.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            List {
                ForEach(filtered) { contact in
                    HStack(spacing: 12) {
                        PbAvatar(text: initials(contact.name, contact.number),
                                 tint: avatarColor(contact.number), size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(contact.name).font(.subheadline.weight(.semibold))
                                .foregroundStyle(Pb.text).lineLimit(1)
                            Text("\(contact.label) · \(contact.number)")
                                .font(.caption2).foregroundStyle(Pb.dim).lineLimit(1)
                        }
                        Spacer()
                        Button { onCall(contact.number) } label: {
                            Image(systemName: "phone.fill").foregroundStyle(Pb.mint)
                        }
                        .buttonStyle(.borderless)
                        Button { onMessage(contact.number) } label: {
                            Image(systemName: "message.fill").foregroundStyle(Pb.teal)
                        }
                        .buttonStyle(.borderless)
                    }
                    .listRowBackground(Pb.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .overlay {
            if store.contacts.isEmpty {
                ContentUnavailableViewCompat(
                    title: "Rehber boş",
                    message: "Rehber iznini kontrol et; kişiler bu telefondan okunuyor."
                )
            }
        }
        .onAppear {
            if !store.contactsLoaded { store.loadContacts() }
        }
    }
}

// ------------------------------------------------------------------- mesajlar

struct MessagesView: View {
    @EnvironmentObject private var store: BridgeStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.threads) { thread in
                    NavigationLink {
                        ThreadView(thread: thread)
                            .environmentObject(store)
                    } label: {
                        HStack(spacing: 12) {
                            PbAvatar(text: initials(thread.name, thread.number),
                                     tint: avatarColor(thread.number))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(thread.title).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Pb.text).lineLimit(1)
                                Text(thread.snippet).font(.caption).foregroundStyle(Pb.dim)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(DateFormatter.pbTime.string(from: thread.date))
                                .font(.caption2).foregroundStyle(Pb.faint)
                        }
                        .listRowBackground(Pb.surface)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { store.refresh() }
            .overlay {
                if store.threads.isEmpty {
                    ContentUnavailableViewCompat(title: "Mesaj yok",
                                                 message: "Pasif telefona gelen SMS'ler burada görünür.")
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ComposeView(initialTo: "").environmentObject(store)
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
        }
    }
}

struct ThreadView: View {
    @EnvironmentObject private var store: BridgeStore
    let thread: ThreadItem
    @State private var draft = ""

    var body: some View {
        let key = BridgeStore.key(thread.number)
        let items = store.messages[key] ?? []

        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(items) { item in
                            HStack {
                                if item.outgoing { Spacer(minLength: 40) }
                                Text(item.body)
                                    .font(.subheadline)
                                    .foregroundStyle(Pb.text)
                                    .padding(10)
                                    .background(item.outgoing ? Pb.amber.opacity(0.18) : Pb.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                if !item.outgoing { Spacer(minLength: 40) }
                            }
                            .id(item.id)
                        }
                    }
                    .padding(12)
                }
                .onChange(of: items.count) { _ in
                    if let last = items.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }

            HStack(spacing: 8) {
                TextField("Mesaj yaz…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(10)
                    .background(Pb.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Button {
                    let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !body.isEmpty else { return }
                    store.sendMessage(to: thread.number, body: body) { ok, _ in
                        if ok { draft = "" }
                    }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(.black)
                        .padding(10)
                        .background(Pb.amber)
                        .clipShape(Circle())
                }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(12)
        }
        .background(Pb.ink)
        .navigationTitle(thread.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { store.loadMessages(threadId: thread.id, number: thread.number) }
    }
}

struct ComposeView: View {
    @EnvironmentObject private var store: BridgeStore
    @Environment(\.dismiss) private var dismiss
    let initialTo: String

    @State private var to = ""
    @State private var body_ = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Numara") {
                    TextField("05xx xxx xx xx", text: $to)
                        .keyboardType(.phonePad)
                }
                Section("Mesaj") {
                    TextField("Mesaj", text: $body_, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section {
                    Button {
                        sending = true
                        store.sendMessage(to: to, body: body_) { ok, message in
                            sending = false
                            if ok {
                                dismiss()
                            } else {
                                store.lastError = message
                            }
                        }
                    } label: {
                        HStack {
                            if sending { ProgressView() }
                            Text("Gönder")
                        }
                    }
                    .disabled(to.isEmpty || body_.isEmpty || sending)
                }
            }
            .navigationTitle("Yeni mesaj")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Kapat") { dismiss() }
                }
            }
            .onAppear { to = initialTo }
        }
    }
}

struct ContentUnavailableViewCompat: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray").font(.system(size: 28)).foregroundStyle(Pb.faint)
            Text(title).font(.headline).foregroundStyle(Pb.text)
            Text(message).font(.caption).foregroundStyle(Pb.dim)
                .multilineTextAlignment(.center)
        }
        .padding(40)
    }
}
