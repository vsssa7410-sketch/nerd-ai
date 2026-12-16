import SwiftUI

@main
struct NERDApp: App {
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.voice)
                .environmentObject(app.localBrain)
                .environmentObject(app.network)
                .preferredColorScheme(.dark)
                .tint(NerdTheme.accent)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        app.voice.cancelListening()
                        app.voice.interruptSpeech()
                    }
                }
        }
    }
}
