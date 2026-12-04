import SwiftUI
import Combine
import UIKit

// ------------------------------------------------------------------- ayarlar

struct SettingsView: View {
    @EnvironmentObject private var store: BridgeStore
    @State private var playGain: Double = 2.0
    @State private var micGain: Double = 1.6
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            List {
                Section("Bağlantı") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.stateTitle).font(.subheadline.weight(.semibold))
                        Text("\(store.host):47820").font(.caption.monospaced()).foregroundStyle(Pb.dim)
                    }
                    Button("Eşleşme ekranına dön") {
                        store.disconnect()
                        store.paired = false
                    }
                    Button("Yeniden bağlan") {
                        store.disconnect()
                        store.connect()
                    }
                    Button("Eşleşmeyi sil", role: .destructive) { confirmForget = true }
                }

                Section("Ses seviyesi") {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Karşı taraf")
                            Spacer()
                            Text(String(format: "%.1f×", playGain)).foregroundStyle(Pb.amber)
                        }
                        Slider(value: $playGain, in: 1...4, step: 0.1) { _ in
                            store.playGain = Float(playGain)
                        }
                        .tint(Pb.amber)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Mikrofon")
                            Spacer()
                            Text(String(format: "%.1f×", micGain)).foregroundStyle(Pb.teal)
                        }
                        Slider(value: $micGain, in: 1...3, step: 0.1) { _ in
                            store.micGain = Float(micGain)
                        }
                        .tint(Pb.teal)
                    }
                    Text("Konuşma sırasında anında geçerli.")
                        .font(.caption2).foregroundStyle(Pb.faint)
                }

                Section("Cihaz") {
                    LabeledContent("Verici", value: store.info.device.isEmpty ? "—" : store.info.device)
                    LabeledContent("Pil", value: store.info.battery >= 0 ? "\(store.info.battery)%" : "—")
                    LabeledContent("Operatör", value: store.info.carrier.isEmpty ? "—" : store.info.carrier)
                    LabeledContent("Arama kontrolü", value: store.info.dialer ? "Açık" : "Sınırlı")
                    LabeledContent("Ses köprüsü", value: store.info.audioBridge ? "Destekliyor" : "Desteklemiyor (sdk \(store.info.sdk))")
                }

                Section("Tanılama") {
                    ForEach(store.log.prefix(20), id: \.self) { line in
                        Text(line).font(.caption2.monospaced()).foregroundStyle(Pb.dim)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Pb.ink)
            .navigationTitle("Ayarlar")
            .onAppear {
                playGain = Double(store.playGain)
                micGain = Double(store.micGain)
            }
            .confirmationDialog("Eşleşme silinsin mi?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Sil", role: .destructive) { store.forget() }
                Button("Vazgeç", role: .cancel) {}
            } message: {
                Text("Bağlantı kesilir ve kayıtlı adres/PIN silinir.")
            }
        }
    }
}

// ------------------------------------------------------------- arama ekranı

struct CallView: View {
    @EnvironmentObject private var store: BridgeStore
    @State private var showKeypad = false
    @State private var dimmed = false
    @State private var savedBrightness = UIScreen.main.brightness

    var body: some View {
        ZStack {
            PbBackground().ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer(minLength: 40)
                PbPill(text: stateLabel, tint: store.call.state == "ringing" ? Pb.amber : Pb.teal)
                if store.call.state == "active" || store.call.state == "held" {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(durationText(now: context.date))
                            .font(.system(size: 26, weight: .regular, design: .monospaced))
                            .foregroundStyle(Pb.text)
                    }
                }
                PbAvatar(text: initials(store.call.name, store.call.number),
                         tint: Pb.teal, size: 96)
                Text(store.call.title).font(.title2.bold()).foregroundStyle(Pb.text)
                    .multilineTextAlignment(.center)
                if !store.call.name.isEmpty {
                    Text(store.call.number).font(.subheadline).foregroundStyle(Pb.dim)
                }
                Button {
                    if store.audioOn { store.stopAudio() } else { store.startAudio() }
                } label: {
                    PbPill(text: store.audioOn ? "Ses: bu telefonda" : "Ses: pasif telefonda",
                           tint: store.audioOn ? Pb.mint : Pb.dim)
                }
                .buttonStyle(.plain)

                if showKeypad {
                    keypad
                        .padding(.horizontal, 40)
                }

                Spacer()

                if store.call.state == "ringing" {
                    HStack(spacing: 48) {
                        circleButton(icon: "phone.down.fill", tint: Pb.coral, foreground: .white) {
                            store.reject()
                        }
                        circleButton(icon: "phone.fill", tint: Pb.mint, foreground: .black) {
                            store.answer()
                        }
                    }
                } else if store.call.state == "dialing" {
                    Text("Aranıyor…")
                        .font(.subheadline)
                        .foregroundStyle(Pb.dim)
                    circleButton(icon: "phone.down.fill", tint: Pb.coral, foreground: .white) {
                        store.hangup()
                    }
                } else {
                    HStack(spacing: 22) {
                        smallButton(icon: store.call.muted ? "mic.slash.fill" : "mic.fill",
                                    label: "Sessiz", active: store.call.muted) {
                            store.toggleMute(!store.call.muted)
                        }
                        smallButton(icon: store.call.speaker ? "speaker.wave.3.fill" : "speaker.fill",
                                    label: "Hoparlör", active: store.call.speaker) {
                            store.toggleSpeaker(!store.call.speaker)
                        }
                        smallButton(icon: "circle.grid.3x3.fill", label: "Tuşlar", active: showKeypad) {
                            showKeypad.toggle()
                        }
                    }
                    circleButton(icon: "phone.down.fill", tint: Pb.coral, foreground: .white) {
                        store.hangup()
                    }
                }
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 20)

            // Kulağa yaklaştırınca ekranı karart ve dokunuşları yut.
            if dimmed {
                Color.black
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { }
            }
        }
        .onAppear {
            savedBrightness = UIScreen.main.brightness
            UIDevice.current.isProximityMonitoringEnabled = true
        }
        .onDisappear {
            UIDevice.current.isProximityMonitoringEnabled = false
            UIScreen.main.brightness = savedBrightness
            dimmed = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.proximityStateDidChangeNotification)) { _ in
            let near = UIDevice.current.proximityState
            let inCall = store.call.present && store.call.state != "ringing"
            if near && inCall {
                if !dimmed { savedBrightness = UIScreen.main.brightness }
                dimmed = true
                UIScreen.main.brightness = 0
            } else {
                dimmed = false
                UIScreen.main.brightness = savedBrightness
            }
        }
        .onChange(of: store.call.state) { state in
            // Arama açılınca sesi otomatik olarak bu telefona al.
            if state == "active" && !store.audioOn {
                store.startAudio()
            }
        }
    }

    private var stateLabel: String {
        switch store.call.state {
        case "ringing": return "Gelen arama"
        case "active": return "Aramada"
        case "held": return "Beklemede"
        case "dialing": return "Aranıyor"
        default: return "Arama"
        }
    }

    private func durationText(now: Date) -> String {
        guard let since = store.call.since else { return "00:00" }
        let seconds = max(0, Int(now.timeIntervalSince(since)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var keypad: some View {
        let keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]]
        return VStack(spacing: 10) {
            ForEach(keys, id: \.self) { row in
                HStack(spacing: 18) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            store.dtmf(key)
                        } label: {
                            Text(key)
                                .font(.title3)
                                .frame(width: 58, height: 52)
                                .background(Pb.surface2)
                                .foregroundStyle(Pb.text)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func circleButton(icon: String, tint: Color, foreground: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundStyle(foreground)
                .frame(width: 72, height: 72)
                .background(tint)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func smallButton(icon: String, label: String, active: Bool,
                             action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(active ? .black : Pb.text)
                    .frame(width: 58, height: 58)
                    .background(active ? Pb.amber : Pb.surface2)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            Text(label).font(.caption2).foregroundStyle(active ? Pb.amber : Pb.dim)
        }
    }
}

extension BridgeStore {
    var stateTitle: String {
        switch state {
        case .connected: return "Bağlı"
        case .connecting: return "Bağlanıyor"
        case .failed(let why): return why
        case .idle: return "Bağlı değil"
        }
    }
}
