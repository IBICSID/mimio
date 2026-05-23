import SwiftUI
import Combine

// MARK: - App state
final class AppState: ObservableObject {
    /// Populated from Keychain on launch; set by AuthView on success.
    @Published var token: String?

    init() {
        token = Keychain.load(key: "mimio_token")
    }
}

// MARK: - Entry point
@main
struct MimioApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            Group {
                if let token = appState.token, !token.isEmpty {
                    ContentView(token: token)
                        .environmentObject(appState)
                } else {
                    AuthView { newToken in
                        appState.token = newToken
                    }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: appState.token)
        }
    }
}
