import SwiftUI
import Combine

// MARK: - App screen
enum AppScreen { case auth, landing, practice }

// MARK: - App state
final class AppState: ObservableObject {
    @Published var token: String?
    @Published var screen: AppScreen = .auth
    @Published var showScriptsOnAppear: Bool = false

    init() {
        token = Keychain.load(key: "mimio_token")
        if let t = token, !t.isEmpty { screen = .practice }  // returning user skips landing
    }

    func login(token: String) {
        self.token = token
        screen = .landing
    }

    func logout() {
        Keychain.delete(key: "mimio_token")
        UserDefaults.standard.removeObject(forKey: "mimio_user_id")
        token = nil
        screen = .auth
        showScriptsOnAppear = false
    }
}

// MARK: - Entry point
@main
struct MimioApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup { screenView }
    }

    @ViewBuilder
    private var screenView: some View {
        switch appState.screen {
        case .auth:
            AuthView { t in appState.login(token: t) }
        case .landing:
            LandingView()
                .environmentObject(appState)
        case .practice:
            ContentView(token: appState.token ?? "")
                .environmentObject(appState)
        }
    }
}

// MARK: - Landing
struct LandingView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer()
                VStack(spacing: 22) {
                    Text("🎭")
                        .font(.system(size: 80))
                    Text("MIMIO")
                        .font(.system(size: 52, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: "#FF9500"))
                        .tracking(8)
                    Text("hear yourself, clearer")
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.3))
                }
                Spacer()
                Button {
                    appState.showScriptsOnAppear = true
                    appState.screen = .practice
                } label: {
                    Text("START LEARNING")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .overlay(Capsule().stroke(Color(hex: "#FF9500"), lineWidth: 1.5))
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 60)
            }
        }
    }
}
