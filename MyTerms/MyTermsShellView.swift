import SwiftUI

struct MyTermsShellView: View {
    @StateObject private var keychain = KeychainManager.shared
    @State private var output: String = "type 'help' for cmds\n"
    @State private var input: String = ""
    @State private var activeHost: SSHHost? = nil
    @AppStorage("isDarkMode") private var isDarkMode = true
    @AppStorage("lastConnectedHost") private var lastConnectedHost: String = ""
    @FocusState private var inputFocused: Bool
    @State private var isPasswordField = false
    @State private var pendingHost: (name: String, host: String, username: String, port: Int)? = nil

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(output)
                            .font(.system(size: 14, weight: .regular, design: .monospaced))
                            .foregroundColor(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)

                        HStack(spacing: 0) {
                            Text("myterms> ")
                                .font(.system(size: 14, weight: .regular, design: .monospaced))
                                .foregroundColor(.green)
                            if isPasswordField {
                                SecureField("", text: $input)
                                    .font(.system(size: 14, weight: .regular, design: .monospaced))
                                    .foregroundColor(.green)
                                    .tint(.green)
                                    .autocapitalization(.none)
                                    .autocorrectionDisabled()
                                    .focused($inputFocused)
                                    .onSubmit { handleCommand(input) }
                            } else {
                                TextField("", text: $input)
                                    .font(.system(size: 14, weight: .regular, design: .monospaced))
                                    .foregroundColor(.green)
                                    .tint(.green)
                                    .autocapitalization(.none)
                                    .autocorrectionDisabled()
                                    .focused($inputFocused)
                                    .onSubmit { handleCommand(input) }
                            }
                        }
                        .id("bottom")
                    }
                    .padding(.top, 60)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 20)
                }
                .onChange(of: output) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
        .ignoresSafeArea(.keyboard)
        .onAppear {
            inputFocused = true
            // Auto reconnect last session
            if !lastConnectedHost.isEmpty,
               let host = keychain.getHost(name: lastConnectedHost) {
                output += "resuming '\(host.name)'...\n"
                activeHost = host
            }
        }
        .onTapGesture {
            // Dismiss keyboard on tap
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        .sheet(item: $activeHost) { host in
            TerminalScreen(connection: SSHConnection(
                name: host.name,
                host: host.host,
                port: String(host.port),
                username: host.username,
                password: host.password
            ))
        }
    }

    func handleCommand(_ raw: String) {
        let cmd = raw.trimmingCharacters(in: .whitespaces)

        // If waiting for password
        if isPasswordField, let pending = pendingHost {
            let password = cmd
            input = ""
            isPasswordField = false
            pendingHost = nil
            output += "myterms> ••••••••\n"
            let newHost = SSHHost(
                name: pending.name,
                host: pending.host,
                port: pending.port,
                username: pending.username,
                password: password
            )
            keychain.addHost(newHost)
            output += "✓ '\(pending.name)' saved.\n"
            inputFocused = true
            return
        }

        let displayCmd = cmd
        output += "myterms> \(displayCmd)\n"
        input = ""

        let parts = cmd.split(separator: " ").map(String.init)
        guard !parts.isEmpty, !cmd.isEmpty else { return }

        switch parts[0].lowercased() {

        case "help":
            output += """

            servers                (ls)
            connect <name>         (ssh)
            add <n> <h> <u>        (new - prompts password)
            remove <name>          (rm)
            clear                  (cls)
            theme                  (ui)

            tip: type server name directly to connect

            """

        case "servers":
            if keychain.hosts.isEmpty {
                output += "no servers. try: add vps 1.2.3.4 root\n"
            } else {
                output += "\n"
                for host in keychain.hosts {
                    output += "  \(host.name.padding(toLength: 12, withPad: " ", startingAt: 0)) \(host.username)@\(host.host):\(host.port)\n"
                }
                output += "\n"
            }

        case "connect":
            guard parts.count >= 2 else {
                output += "usage: connect <name>\n"
                return
            }
            if let host = keychain.getHost(name: parts[1]) {
                output += "connecting to \(host.name)...\n"
                lastConnectedHost = host.name
                activeHost = host
            } else {
                output += "'\(parts[1])' not found. try: servers\n"
            }

        case "add":
            guard parts.count >= 4 else {
                output += "usage: add <name> <host> <user>\n"
                return
            }
            let port = parts.count >= 5 ? Int(parts[4]) ?? 22 : 22
            pendingHost = (name: parts[1], host: parts[2], username: parts[3], port: port)
            output += "password for \(parts[1]): "
            isPasswordField = true
            inputFocused = true
            return

        case "remove":
            guard parts.count >= 2 else {
                output += "usage: remove <name>\n"
                return
            }
            if let host = keychain.getHost(name: parts[1]) {
                keychain.removeHost(id: host.id)
                if lastConnectedHost == host.name { lastConnectedHost = "" }
                output += "✓ '\(parts[1])' removed.\n"
            } else {
                output += "'\(parts[1])' not found.\n"
            }

        case "clear":
            output = ""

        case "theme":
            isDarkMode.toggle()
            output += "switched to \(isDarkMode ? "dark" : "light") mode.\n"

        default:
            // Server name shortcut — just type server name to connect
            if let host = keychain.getHost(name: parts[0]) {
                output += "connecting to \(host.name)...\n"
                lastConnectedHost = host.name
                activeHost = host
            } else {
                output += "'\(parts[0])' not found. type 'help'.\n"
            }
        }

        inputFocused = true
    }
}
