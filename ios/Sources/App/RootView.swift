import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: BridgeStore

    var body: some View {
        ZStack {
            PbBackground()
            if store.paired {
                HomeView()
            } else {
                PairView()
            }
            if store.call.present {
                CallView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut, value: store.call.present)
        .onAppear {
            // Eşleşme kayıtlıysa uygulama açılışında bir kez bağlan.
            if store.paired && store.state.isIdle { store.connect() }
        }
        .alert(item: Binding(
            get: { store.lastError.map(ErrorBox.init) },
            set: { if $0 == nil { store.lastError = nil } }
        )) { box in
            Alert(title: Text("Köprü"), message: Text(box.message),
                  dismissButton: .default(Text("Tamam")))
        }
    }
}

struct ErrorBox: Identifiable {
    let message: String
    var id: String { message }
    init(_ message: String) { self.message = message }
}

// ---------------------------------------------------------------- tasarım

enum Pb {
    static let amber = Color(red: 0.97, green: 0.70, blue: 0.29)
    static let teal = Color(red: 0.25, green: 0.84, blue: 0.75)
    static let mint = Color(red: 0.39, green: 0.88, blue: 0.54)
    static let coral = Color(red: 1.0, green: 0.44, blue: 0.44)
    static let ink = Color(red: 0.03, green: 0.04, blue: 0.06)
    static let surface = Color(red: 0.07, green: 0.10, blue: 0.14)
    static let surface2 = Color(red: 0.10, green: 0.14, blue: 0.19)
    static let line = Color(red: 0.15, green: 0.20, blue: 0.25)
    static let text = Color(red: 0.93, green: 0.95, blue: 0.97)
    static let dim = Color(red: 0.57, green: 0.64, blue: 0.72)
    static let faint = Color(red: 0.39, green: 0.45, blue: 0.50)
}

struct PbBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.05, green: 0.07, blue: 0.09), Pb.ink, .black],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

struct PbCard<Content: View>: View {
    var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pb.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 20).stroke(Pb.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct PbPill: View {
    let text: String
    let tint: Color
    var filled = true

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(text).font(.caption2.weight(.medium)).foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(filled ? tint.opacity(0.15) : .clear)
        .overlay(
            Capsule().stroke(tint.opacity(0.3), lineWidth: 1)
        )
    }
}

struct PbAvatar: View {
    let text: String
    let tint: Color
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(0.18))
            Text(text)
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
    }
}

func initials(_ name: String, _ number: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespaces)
    if !trimmed.isEmpty {
        let parts = trimmed.split(separator: " ")
        if parts.count >= 2, let first = parts.first?.first, let last = parts.last?.first {
            return "\(first)\(last)".uppercased()
        }
        return String(trimmed.prefix(2)).uppercased()
    }
    let digits = number.filter { $0.isNumber }
    return digits.count >= 2 ? String(digits.suffix(2)) : "?"
}

func avatarColor(_ key: String) -> Color {
    let palette: [Color] = [Pb.teal, Pb.amber, Color(red: 0.61, green: 0.55, blue: 1.0),
                            Pb.mint, Color(red: 0.39, green: 0.71, blue: 1.0),
                            Color(red: 1.0, green: 0.56, blue: 0.64)]
    let hash = abs(key.hashValue)
    return palette[hash % palette.count]
}
