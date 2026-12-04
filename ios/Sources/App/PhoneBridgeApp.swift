import SwiftUI

@main
struct PhoneBridgeApp: App {
    @StateObject private var store = BridgeStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background, store.paired, !store.audioOn {
                // Bağlantının arka planda da sürmesi için ses oturumunu ayakta tut.
                _ = CallAudio.shared.start()
            }
        }
    }
}
