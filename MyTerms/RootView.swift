import SwiftUI
import LocalAuthentication

struct RootView: View {
    @State private var isUnlocked = false
    @State private var authFailed = false
    @AppStorage("isDarkMode") private var isDarkMode = true

    var body: some View {
        Group {
            if isUnlocked {
                MyTermsShellView()
            } else {
                lockScreen
            }
        }
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .onAppear { authenticate() }
    }

    var lockScreen: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "terminal.fill")
                .font(.system(size: 80))
                .foregroundColor(.green)
            Text("MyTerms")
                .font(.largeTitle.bold())
            Text("by CodeBuddy")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            if authFailed {
                Button(action: authenticate) {
                    Label("Try Again", systemImage: "faceid")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .foregroundColor(.black)
                        .cornerRadius(12)
                }
                .padding(.horizontal, 40)
            }
            Spacer()
        }
        .onAppear { authenticate() }
    }

    func authenticate() {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Access MyTerms"
            ) { success, _ in
                DispatchQueue.main.async {
                    if success {
                        isUnlocked = true
                        authFailed = false
                    } else {
                        authFailed = true
                    }
                }
            }
        } else {
            // No biometrics available - just unlock
            isUnlocked = true
        }
    }
}
