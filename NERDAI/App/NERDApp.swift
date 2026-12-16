import SwiftUI
import LLM

@main
struct NERDApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.02, green: 0.03, blue: 0.02).ignoresSafeArea()
                Text("NERD AI")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
    }
}

// Проверка линковки локального движка (заменяется реальным LocalBrain).
enum _LLMLinkProbe {
    static func type() -> LLM.Type { LLM.self }
}
