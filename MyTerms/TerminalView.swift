import SwiftUI
import SwiftTerm
import Citadel
import NIOCore
import NIOSSH

struct TerminalViewController: UIViewRepresentable {
    let connection: SSHConnection
    @Binding var terminalView: TerminalView?
    @Binding var sendToSSH: ((Data) -> Void)?

    func makeUIView(context: Context) -> TerminalView {
        let termView = TerminalView(frame: .zero)
        termView.backgroundColor = .black
        DispatchQueue.main.async { terminalView = termView }
        Task { await connectSSH(termView: termView, retryCount: 0) }
        return termView
    }

    func updateUIView(_ uiView: TerminalView, context: Context) {}

    func connectSSH(termView: TerminalView, retryCount: Int) async {
        guard retryCount < 5 else {
            let msg = "\r\n[MyTerms] Max retries reached. Type 'connect' to retry.\r\n"
            await MainActor.run { termView.feed(byteArray: ArraySlice(msg.utf8)) }
            return
        }

        let settings = SSHClientSettings(
            host: connection.host,
            port: Int(connection.port) ?? 22,
            authenticationMethod: { .passwordBased(username: connection.username, password: connection.password) },
            hostKeyValidator: .acceptAnything()
        )

        do {
            let client = try await SSHClient.connect(to: settings)
            let msg = "\r\n[MyTerms] Connected to \(connection.host)\r\n"
            await MainActor.run { termView.feed(byteArray: ArraySlice(msg.utf8)) }

            let ptyRequest = SSHChannelRequestEvent.PseudoTerminalRequest(
                wantReply: true,
                term: "xterm-256color",
                terminalCharacterWidth: 80,
                terminalRowHeight: 24,
                terminalPixelWidth: 0,
                terminalPixelHeight: 0,
                terminalModes: .init([.ECHO: 1])
            )

            try await client.withPTY(ptyRequest) { ttyOutput, ttyStdinWriter in
                await MainActor.run {
                    sendToSSH = { data in
                        Task {
                            var buffer = ByteBufferAllocator().buffer(capacity: data.count)
                            buffer.writeBytes(data)
                            try? await ttyStdinWriter.write(buffer)
                        }
                    }
                }

                for try await output in ttyOutput {
                    var buffer: ByteBuffer
                    switch output {
                    case .stdout(let b): buffer = b
                    case .stderr(let b): buffer = b
                    }
                    if let bytes = buffer.readBytes(length: buffer.readableBytes) {
                        await MainActor.run {
                            termView.feed(byteArray: ArraySlice(bytes))
                        }
                    }
                }
            }
        } catch {
            let msg = "\r\n[MyTerms] \(error.localizedDescription)\r\nRetrying (\(retryCount+1)/5)...\r\n"
            await MainActor.run { termView.feed(byteArray: ArraySlice(msg.utf8)) }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await connectSSH(termView: termView, retryCount: retryCount + 1)
        }
    }
}

struct DictationField: UIViewRepresentable {
    @Binding var isListening: Bool
    let onText: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onText: onText, isListening: $isListening)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        context.coordinator.field = field
        return field
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        if isListening {
            uiView.text = ""
            uiView.becomeFirstResponder()
        }
    }

    class Coordinator: NSObject, UITextFieldDelegate {
        var onText: (String) -> Void
        @Binding var isListening: Bool
        weak var field: UITextField?

        init(onText: @escaping (String) -> Void, isListening: Binding<Bool>) {
            self.onText = onText
            self._isListening = isListening
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if let text = textField.text, !text.isEmpty { onText(text) }
            isListening = false
        }
    }
}

struct TerminalScreen: View {
    let connection: SSHConnection
    @AppStorage("isDarkMode") private var isDarkMode = true
    @Environment(\.dismiss) var dismiss
    @State private var terminalView: TerminalView? = nil
    @State private var sendToSSH: ((Data) -> Void)? = nil
    @State private var isListening = false
    @State private var keyboardHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()

                TerminalViewController(
                    connection: connection,
                    terminalView: $terminalView,
                    sendToSSH: $sendToSSH
                )
                .frame(
                    width: geo.size.width,
                    height: keyboardHeight > 0
                        ? geo.size.height - keyboardHeight - 44
                        : geo.size.height
                )
                .frame(maxHeight: .infinity, alignment: .top)

                DictationField(isListening: $isListening) { text in
                    if let data = text.data(using: .utf8) { sendToSSH?(data) }
                }
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)

                VStack(spacing: 14) {
                    Button(action: { isListening = true }) {
                        Image(systemName: isListening ? "mic.fill" : "mic")
                            .font(.system(size: 20))
                            .foregroundColor(isListening ? .red : .green)
                    }
                    Button(action: {
                        if let str = UIPasteboard.general.string,
                           let data = str.data(using: .utf8) {
                            sendToSSH?(data)
                        }
                    }) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 20))
                            .foregroundColor(.green)
                    }
                    Button(action: { sendToSSH?(Data([0x03])) }) {
                        Text("^C")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundColor(.green)
                    }
                    Button(action: { sendToSSH?(Data([0x0D])) }) {
                        Image(systemName: "return")
                            .font(.system(size: 20))
                            .foregroundColor(.green)
                    }
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 20))
                            .foregroundColor(.gray.opacity(0.6))
                    }
                }
                .padding(.top, 56)
                .padding(.trailing, 12)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .navigationBarHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notif in
            if let frame = notif.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                keyboardHeight = frame.height
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardHeight = 0
        }
    }
}
