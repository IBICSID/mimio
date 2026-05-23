import SwiftUI
import AVFoundation
import Combine

let API_BASE = "https://coach.cubecast.app"

// MARK: - Models
struct Script: Identifiable, Codable {
    let id: Int
    let title: String
    let content: String
    let language: String?
    let difficulty: Int?
    let translation: String?
}

// MARK: - Practice phase state machine
enum PracticePhase: Equatable {
    case idle
    case loading          // /speak fired; waiting for audio
    case listen           // audio ready, play button live; /analyze running in bg
    case playing          // listening to source; auto-advances to .ready when done
    case ready            // green pulsing record button
    case recording        // user recording + source replays muted
    case analyzing        // parallel /harmony + /analyze for user audio
    case comparing(Int)   // score + synchronized dual visualization
}

// MARK: - ContentView
struct ContentView: View {
    var token: String = ""
    @EnvironmentObject var appState: AppState

    @State private var phase: PracticePhase = .idle
    @State private var scriptText = ""

    // Audio
    @State private var audioRecorder: AVAudioRecorder?
    @State private var audioPlayer: AVAudioPlayer?
    @State private var mimioAudioData: Data? = nil
    @State private var userAudioURL: URL? = nil
    @State private var isMuted = false
    @State private var playbackSpeed: Double = 1.0

    // Source transcript
    @State private var wordData: [WordData] = []
    @State private var isSourceAnalyzing = false
    @State private var sourcePosition: Double = 0

    // User transcript
    @State private var userWordData: [WordData] = []

    // Compare-phase synchronized playback clock
    @State private var comparePosition: Double = 0
    @State private var compareIsPlaying = false

    // Scripts sheet
    @State private var showScripts = false
    @State private var scripts: [Script] = []
    @State private var scriptPrompt = ""
    @State private var isGenerating = false
    @State private var generatedScript = ""
    @State private var scriptsLoading = false

    // Language
    @State private var selectedLanguage = "EN"
    private let languages = ["EN", "FR", "ES", "PT", "IT", "RO", "LA"]

    // Level system
    @State private var currentLevel: Int = 1
    @State private var scriptTranslation = ""
    @State private var generatedTranslation = ""

    // Teacher feedback
    @State private var teacherFeedback: String = ""
    @State private var isFetchingFeedback: Bool = false

    // Timer — fires every 50 ms; drives all position state
    private let positionTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    // Design tokens
    let accentColor  = Color(hex: "#f59e0b")
    let bgColor      = Color(hex: "#080d14")
    let surfaceColor = Color(hex: "#0d1421")
    let borderColor  = Color(hex: "#1a2535")
    let textColor    = Color(hex: "#cbd5e1")
    let mutedColor   = Color(hex: "#475569")
    let greenColor   = Color(hex: "#22c55e")
    let redColor     = Color(hex: "#ef4444")
    let blueColor    = Color(hex: "#3b82f6")

    private var isComparing: Bool {
        if case .comparing(_) = phase { return true }
        return false
    }

    // MARK: - Body
    var body: some View {
        ZStack {
            bgColor.ignoresSafeArea()
            VStack(spacing: 0) {
                headerView
                scriptAreaView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Bottom bar hidden during compare — score/buttons live inside the scroll view
                if !isComparing {
                    bottomControlsView
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 36)
                        .animation(.easeInOut(duration: 0.22), value: phase)
                }
            }
        }
        .onAppear { setupAudio() }
        .onReceive(positionTimer) { _ in
            // Track source audio position during listen playback
            if let player = audioPlayer {
                if phase == .playing {
                    sourcePosition = player.currentTime
                    if !player.isPlaying {
                        phase = .ready   // auto-advance when audio ends naturally
                    }
                } else if phase == .recording {
                    sourcePosition = player.currentTime
                }
            }
            // Advance compare clock
            if case .comparing(_) = phase, compareIsPlaying {
                let maxDur = max(wordData.last?.end ?? 0, userWordData.last?.end ?? 0)
                if comparePosition < maxDur + 0.3 {
                    comparePosition += 0.05 * playbackSpeed
                } else {
                    compareIsPlaying = false
                }
            }
        }
        .onChange(of: playbackSpeed) { _, newSpeed in
            if phase == .playing || phase == .recording {
                audioPlayer?.rate = Float(newSpeed)
            }
        }
        .sheet(isPresented: $showScripts) {
            ScriptsSheet(
                scripts: $scripts,
                scriptPrompt: $scriptPrompt,
                isGenerating: $isGenerating,
                generatedScript: $generatedScript,
                generatedTranslation: $generatedTranslation,
                scriptsLoading: $scriptsLoading,
                accentColor: accentColor,
                bgColor: bgColor,
                surfaceColor: surfaceColor,
                borderColor: borderColor,
                textColor: textColor,
                mutedColor: mutedColor,
                onGenerate: generateScript,
                onSelect: { content, translation in
                    scriptText = content
                    scriptTranslation = translation
                    showScripts = false
                    loadMimioAudio()
                },
                onDismiss: { showScripts = false }
            )
        }
    }

    // MARK: - Header
    @ViewBuilder var headerView: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("MIMIO")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(accentColor)
                    .tracking(4)
                Text("hear yourself, clearer")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(1)
            }
            Spacer()
            // Language dropdown
            Menu {
                ForEach(languages, id: \.self) { lang in
                    Button {
                        guard lang != selectedLanguage else { return }
                        selectedLanguage = lang
                        if !scriptText.isEmpty { loadMimioAudio() }
                    } label: {
                        HStack {
                            Text(lang)
                            if lang == selectedLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedLanguage)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(accentColor)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(accentColor.opacity(0.8))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(surfaceColor)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(accentColor.opacity(0.45), lineWidth: 1))
                .cornerRadius(12)
            }
            // LVL badge
            VStack(spacing: 0) {
                Text("LVL")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(1)
                Text("\(currentLevel)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(mutedColor)
            }
            .padding(.horizontal, 10)
            .animation(.easeInOut(duration: 0.3), value: currentLevel)
            Button {
                showScripts = true
                loadScripts()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.alignleft").font(.system(size: 11))
                    Text("Scripts").font(.system(size: 11, design: .monospaced))
                }
                .foregroundColor(accentColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(surfaceColor)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accentColor, lineWidth: 1))
                .cornerRadius(16)
            }
            .padding(.leading, 6)
            Button {
                Keychain.delete(key: "mimio_token")
                UserDefaults.standard.removeObject(forKey: "mimio_user_id")
                appState.token = nil
            } label: {
                Text("LOGOUT")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(mutedColor)
            }
            .padding(.leading, 12)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(surfaceColor)
        .overlay(Rectangle().frame(height: 1).foregroundColor(borderColor), alignment: .bottom)
    }

    // MARK: - Script area
    @ViewBuilder var scriptAreaView: some View {
        if scriptText.isEmpty {
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "doc.text")
                    .font(.system(size: 38))
                    .foregroundColor(borderColor)
                Text("TAP SCRIPTS TO BEGIN")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(3)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if phase == .recording {
            // Phase 3: blue source transcript animating while user records
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // LISTEN AGAIN — replay target audio audibly while recording
                    Button { replayAudio() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.circle")
                                .font(.system(size: 12))
                            Text("LISTEN AGAIN")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(1)
                        }
                        .foregroundColor(blueColor.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    if wordData.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Spacer(minLength: 0)
                            interleavedScriptContent(targetColor: blueColor.opacity(0.5))
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 20)
                    } else {
                        TranscriptView(
                            words: wordData,
                            playbackPosition: sourcePosition,
                            tintColor: blueColor
                        )
                    }
                    if !scriptTranslation.isEmpty {
                        translationBlock(scriptTranslation)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)
                    }
                }
            }
        } else if isComparing {
            // Phase 4: synchronized dual visualization + score ring + buttons
            comparisonVisualization
        } else {
            // Static script text (loading / listen / playing / ready)
            // Vertically centred: eliminates dead space for short Level 1–2 scripts.
            VStack(alignment: .leading, spacing: 0) {
                // LISTEN AGAIN — top-right, visible once audio is ready
                if phase == .ready || phase == .listen {
                    Button { playMimio() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.circle")
                                .font(.system(size: 12))
                            Text("LISTEN AGAIN")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(1)
                        }
                        .foregroundColor(blueColor.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 12)
                    .disabled(mimioAudioData == nil)
                    .opacity(mimioAudioData == nil ? 0.3 : 1)
                }
                Spacer(minLength: 0)
                interleavedScriptContent(targetColor: textColor)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .animation(.easeInOut(duration: 0.3), value: scriptText)
        }
    }

    // MARK: - Compare visualization (Phase 4)
    // Marked-up essay view: source words colored by how well the user matched each one.
    // Good match → normal. Moderate → amber underline. Poor/missed → bold red underline.
    @ViewBuilder var comparisonVisualization: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {

                // ── Header ───────────────────────────────────────────
                HStack(spacing: 16) {
                    HStack(spacing: 5) {
                        Circle().fill(greenColor).frame(width: 5, height: 5)
                        Text("GOOD")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundColor(mutedColor).tracking(1)
                    }
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 1).fill(accentColor)
                            .frame(width: 14, height: 2)
                        Text("REVIEW")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundColor(mutedColor).tracking(1)
                    }
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 1).fill(redColor)
                            .frame(width: 14, height: 2)
                        Text("FOCUS")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundColor(mutedColor).tracking(1)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 4)

                // ── Marked transcript ────────────────────────────────
                MarkedTranscriptView(
                    sourceWords: wordData,
                    userWords: userWordData,
                    textColor: textColor,
                    mutedColor: mutedColor,
                    accentColor: accentColor,
                    redColor: redColor
                )

                // ── Score ring + buttons ─────────────────────────────
                if case .comparing(let score) = phase {
                    compareBottomSection(score: score)
                }
            }
        }
    }

    @ViewBuilder func compareBottomSection(score: Int) -> some View {
        VStack(spacing: 18) {
            Rectangle().frame(height: 1)
                .foregroundColor(borderColor)
                .padding(.horizontal, 20)

            // Teacher feedback block
            if isFetchingFeedback {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.7).tint(accentColor)
                    Text("TEACHER IS THINKING…")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(mutedColor)
                        .tracking(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            } else if !teacherFeedback.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TEACHER")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(accentColor)
                        .tracking(2)
                    Text(teacherFeedback)
                        .font(.system(size: 14))
                        .foregroundColor(textColor)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(surfaceColor)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(accentColor.opacity(0.3), lineWidth: 1))
                .cornerRadius(8)
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .animation(.easeInOut(duration: 0.4), value: teacherFeedback)
            }

            // Score ring
            ZStack {
                Circle().stroke(borderColor, lineWidth: 8).frame(width: 100, height: 100)
                Circle()
                    .trim(from: 0, to: CGFloat(score) / 100)
                    .stroke(
                        score >= 75 ? greenColor : accentColor,
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.9), value: score)
                VStack(spacing: 2) {
                    Text("\(score)%")
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                        .foregroundColor(score >= 75 ? greenColor : accentColor)
                    Text("SCORE")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(mutedColor)
                        .tracking(3)
                }
            }

            // Green pulsing try-again + NEXT LEVEL
            HStack(spacing: 16) {
                PulsingRecordButton(color: greenColor, size: 64) { tryAgain() }
                if score >= 75 {
                    Button { nextLevel() } label: {
                        HStack(spacing: 6) {
                            Text("NEXT LEVEL")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .tracking(1)
                            Image(systemName: "arrow.right").font(.system(size: 11))
                        }
                        .foregroundColor(Color(hex: "#080d14"))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(greenColor)
                        .cornerRadius(22)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 44)
    }

    // MARK: - Bottom controls (all phases except .comparing)
    @ViewBuilder var bottomControlsView: some View {
        if phase == .idle {
            Text("select a script above to start")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(mutedColor)
                .tracking(1)

        } else if phase == .loading {
            VStack(spacing: 12) {
                ProgressView().tint(accentColor)
                Text("PREPARING AUDIO")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(3)
            }

        } else if phase == .listen {
            // ── Phase 1: speed slider + play + mute ─────────────────
            VStack(spacing: 14) {
                SpeedSliderView(speed: $playbackSpeed, tintColor: accentColor, mutedColor: mutedColor)
                    .frame(maxWidth: .infinity)
                HStack(spacing: 28) {
                    circleButton(
                        icon: "play.fill", label: "LISTEN",
                        color: accentColor, size: 72, iconOffset: 2,
                        disabled: mimioAudioData == nil
                    ) { playMimio() }
                    muteToggleView
                }
                analyzingBadge
            }

        } else if phase == .playing {
            // ── Listening: speed slider + stop ───────────────────────
            VStack(spacing: 14) {
                SpeedSliderView(speed: $playbackSpeed, tintColor: accentColor, mutedColor: mutedColor)
                    .frame(maxWidth: .infinity)
                circleButton(
                    icon: "stop.fill", label: "STOP",
                    color: accentColor, size: 64, iconOffset: 0,
                    disabled: false
                ) { stopPlayback() }
                Text("LISTENING")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(accentColor)
                    .tracking(3)
            }

        } else if phase == .ready {
            // ── Phase 2: speed slider + green pulsing record ─────────
            VStack(spacing: 14) {
                SpeedSliderView(speed: $playbackSpeed, tintColor: accentColor, mutedColor: mutedColor)
                    .frame(maxWidth: .infinity)
                PulsingRecordButton(color: greenColor, size: 72) { startRecording() }
                HStack(spacing: 16) {
                    muteToggleView
                    analyzingBadge
                }
            }

        } else if phase == .recording {
            // ── Phase 3: RESTART | red STOP | mute in one row ────────
            VStack(spacing: 8) {
                Text("RECORDING")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(redColor.opacity(0.7))
                    .tracking(3)
                HStack(alignment: .bottom, spacing: 26) {
                    smallCircleButton(
                        icon: "arrow.counterclockwise", label: "RESTART",
                        color: mutedColor
                    ) { restartRecording() }
                    RecordingStopButton { stopRecordingAndCompare() }
                    muteToggleView
                }
            }

        } else if phase == .analyzing {
            VStack(spacing: 12) {
                ProgressView().tint(accentColor)
                Text("ANALYZING")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(3)
            }
        }
    }

    // MARK: - Shared sub-views

    @ViewBuilder var muteToggleView: some View {
        Button {
            isMuted.toggle()
            audioPlayer?.volume = isMuted ? 0 : 1
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .stroke(isMuted ? mutedColor : borderColor, lineWidth: 1.5)
                        .frame(width: 44, height: 44)
                    Image(systemName: isMuted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 13))
                        .foregroundColor(isMuted ? mutedColor : mutedColor.opacity(0.5))
                }
                Text(isMuted ? "MUTED" : "SOUND")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(mutedColor.opacity(0.7))
                    .tracking(1)
            }
        }
    }

    @ViewBuilder var analyzingBadge: some View {
        if isSourceAnalyzing {
            HStack(spacing: 5) {
                ProgressView().scaleEffect(0.62).tint(mutedColor)
                Text("ANALYZING…")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(2)
            }
        }
    }

    @ViewBuilder func circleButton(
        icon: String, label: String, color: Color,
        size: CGFloat, iconOffset: CGFloat, disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(color.opacity(0.08)).frame(width: size, height: size)
                    Circle().stroke(color, lineWidth: 2).frame(width: size, height: size)
                    Image(systemName: icon)
                        .font(.system(size: size * 0.34))
                        .foregroundColor(color)
                        .offset(x: iconOffset)
                }
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(mutedColor)
                    .tracking(2)
            }
        }
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
    }

    @ViewBuilder func smallCircleButton(
        icon: String, label: String, color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .stroke(color.opacity(0.5), lineWidth: 1.5)
                        .frame(width: 44, height: 44)
                    Image(systemName: icon)
                        .font(.system(size: 15))
                        .foregroundColor(color)
                }
                Text(label)
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(color.opacity(0.8))
                    .tracking(1)
            }
        }
    }

    // MARK: - Audio session setup
    func setupAudio() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? s.setActive(true)
    }

    // MARK: - Load TTS + kick off source analysis
    func loadMimioAudio() {
        guard !scriptText.isEmpty else { return }
        phase = .loading
        mimioAudioData = nil
        wordData = []
        userWordData = []
        isSourceAnalyzing = false
        playbackSpeed = 1.0   // reset to 1x on each new script

        guard let payload = try? JSONSerialization.data(withJSONObject: [
            "text": scriptText,
            "label": String(scriptText.prefix(60)),
            "language": selectedLanguage
        ]) else { phase = .listen; return }

        var req = URLRequest(url: URL(string: "\(API_BASE)/speak")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        req.timeoutInterval = 30

        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let b64 = json["audio"] as? String,
                      let audioData = Data(base64Encoded: b64) else {
                    phase = .listen; return
                }
                mimioAudioData = audioData
                phase = .listen
                // Fire /analyze immediately in background while user listens
                isSourceAnalyzing = true
                analyzeAudio(audioData: audioData) { words in
                    wordData = words
                    isSourceAnalyzing = false
                }
            }
        }.resume()
    }

    // MARK: - Analyze audio (source or user)
    func analyzeAudio(audioData: Data, completion: @escaping ([WordData]) -> Void) {
        let b64 = audioData.base64EncodedString()
        guard let payload = try? JSONSerialization.data(withJSONObject: ["audio": b64]) else {
            completion([]); return
        }
        var req = URLRequest(url: URL(string: "\(API_BASE)/analyze")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        req.timeoutInterval = 90

        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                guard let data,
                      let decoded = try? JSONDecoder().decode([WordData].self, from: data) else {
                    completion([]); return
                }
                completion(decoded)
            }
        }.resume()
    }

    // MARK: - Phase 1: Playback
    func playMimio() {
        guard let data = mimioAudioData else { return }
        audioPlayer?.stop()
        audioPlayer = try? AVAudioPlayer(data: data)
        audioPlayer?.enableRate = true
        audioPlayer?.volume = isMuted ? 0 : 1
        audioPlayer?.rate = Float(playbackSpeed)
        audioPlayer?.play()
        sourcePosition = 0
        phase = .playing
        // Auto-advance handled by positionTimer checking !player.isPlaying
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        phase = .ready
    }

    /// Replay TTS audio at current speed without changing phase.
    /// Used by the LISTEN AGAIN button in ready/recording phases.
    func replayAudio() {
        guard let data = mimioAudioData else { return }
        audioPlayer?.stop()
        audioPlayer = try? AVAudioPlayer(data: data)
        audioPlayer?.enableRate = true
        audioPlayer?.volume = 1   // always audible when user explicitly asks
        audioPlayer?.rate = Float(playbackSpeed)
        audioPlayer?.play()
        sourcePosition = 0
    }

    // MARK: - Phase 3: Recording
    func startRecording() {
        if let old = userAudioURL { try? FileManager.default.removeItem(at: old) }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("user_\(Date().timeIntervalSince1970).m4a")
        userAudioURL = url

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        audioRecorder = try? AVAudioRecorder(url: url, settings: settings)
        audioRecorder?.record()

        // Default recording speed: 0.75x so user can focus on accuracy
        playbackSpeed = 0.75

        // Replay source audio (muted) to drive transcript animation
        isMuted = true
        if let data = mimioAudioData {
            audioPlayer?.stop()
            audioPlayer = try? AVAudioPlayer(data: data)
            audioPlayer?.enableRate = true
            audioPlayer?.volume = 0
            audioPlayer?.rate = Float(playbackSpeed)
            audioPlayer?.play()
        }
        sourcePosition = 0
        phase = .recording
    }

    func restartRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        audioPlayer?.stop()
        userWordData = []
        startRecording()
    }

    // MARK: - Phase 3 → Phase 4
    func stopRecordingAndCompare() {
        audioRecorder?.stop()
        audioRecorder = nil
        audioPlayer?.stop()
        phase = .analyzing

        guard let userURL = userAudioURL,
              let mimioData = mimioAudioData,
              let userData = try? Data(contentsOf: userURL) else {
            phase = .ready; return
        }

        let group = DispatchGroup()
        var score = 50
        var userWords: [WordData] = []

        group.enter()
        postHarmony(userData: userData, mimioData: mimioData) { s in
            score = s
            group.leave()
        }

        group.enter()
        analyzeAudio(audioData: userData) { words in
            userWords = words
            group.leave()
        }

        group.notify(queue: .main) {
            userWordData = userWords
            phase = .comparing(score)
            teacherFeedback = ""
            fetchTeacherFeedback(score: score, sourceWords: wordData, userWords: userWords)
        }
    }

    // MARK: - Harmony score
    func postHarmony(userData: Data, mimioData: Data, completion: @escaping (Int) -> Void) {
        var req = URLRequest(url: URL(string: "\(API_BASE)/harmony")!)
        req.httpMethod = "POST"
        let boundary = "Boundary-\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 30

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"user\"; filename=\"user.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(userData)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"mimio\"; filename=\"mimio.mp3\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/mpeg\r\n\r\n".data(using: .utf8)!)
        body.append(mimioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body

        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                var s = 50
                if let data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let v = json["score"] as? Int         { s = min(100, max(0, v)) }
                    else if let v = json["score"] as? Double { s = min(100, max(0, Int(v))) }
                }
                completion(s)
            }
        }.resume()
    }

    // MARK: - Teacher feedback
    func fetchTeacherFeedback(score: Int, sourceWords: [WordData], userWords: [WordData]) {
        let nativeLang = UserDefaults.standard.string(forKey: "mimio_native_language") ?? "EN"

        // Build problem-words list using the same divergence formula as MarkedTranscriptView
        var problemWords: [[String: Any]] = []
        for (i, src) in sourceWords.enumerated() {
            let div: Float
            if i < userWords.count {
                let u = userWords[i]
                div = min(1.0, abs(src.energy - u.energy) * 0.55 + abs(src.pitch - u.pitch) * 0.45)
            } else {
                div = 1.0
            }
            if div >= 0.4 {
                problemWords.append([
                    "word": src.word,
                    "divergence": div,
                    "severity": div >= 0.7 ? "focus" : "review"
                ])
            }
        }

        guard let payload = try? JSONSerialization.data(withJSONObject: [
            "language":        selectedLanguage,
            "native_language": nativeLang,
            "score":           score,
            "problem_words":   problemWords
        ]) else { return }

        isFetchingFeedback = true
        var req = URLRequest(url: URL(string: "\(API_BASE)/feedback")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        req.timeoutInterval = 30

        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                isFetchingFeedback = false
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let fb = json["feedback"] as? String else { return }
                teacherFeedback = fb
            }
        }.resume()
    }

    // MARK: - Flow actions
    func tryAgain() {
        userWordData = []
        comparePosition = 0
        compareIsPlaying = false
        teacherFeedback = ""
        isFetchingFeedback = false
        if let url = userAudioURL { try? FileManager.default.removeItem(at: url) }
        userAudioURL = nil
        startRecording()
    }

    func nextLevel() {
        currentLevel += 1
        scriptText = ""
        scriptTranslation = ""
        mimioAudioData = nil
        wordData = []
        userWordData = []
        comparePosition = 0
        compareIsPlaying = false
        teacherFeedback = ""
        isFetchingFeedback = false
        if let url = userAudioURL { try? FileManager.default.removeItem(at: url) }
        userAudioURL = nil
        playbackSpeed = 1.0
        generateAndLoadScript()
    }

    func generateAndLoadScript() {
        let prompt = scriptPrompt.isEmpty ? "a natural conversational phrase" : scriptPrompt
        phase = .loading
        guard let payload = try? JSONSerialization.data(withJSONObject: [
            "prompt": prompt,
            "language": selectedLanguage,
            "level": currentLevel
        ]) else { phase = .idle; return }
        var req = URLRequest(url: URL(string: "\(API_BASE)/scripts/generate")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        req.timeoutInterval = 30
        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let script = json["script"] as? String else {
                    phase = .idle; return
                }
                scriptText = script
                scriptTranslation = (json["translation"] as? String) ?? ""
                loadMimioAudio()
            }
        }.resume()
    }

    // MARK: - Scripts
    func loadScripts() {
        scriptsLoading = true
        var comps = URLComponents(string: "\(API_BASE)/scripts")!
        comps.queryItems = [URLQueryItem(name: "language", value: selectedLanguage)]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url)
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                scriptsLoading = false
                guard let data,
                      let decoded = try? JSONDecoder().decode([Script].self, from: data) else { return }
                scripts = decoded
            }
        }.resume()
    }

    func generateScript() {
        guard !scriptPrompt.isEmpty else { return }
        isGenerating = true
        generatedScript = ""
        generatedTranslation = ""
        guard let payload = try? JSONSerialization.data(withJSONObject: [
            "prompt": scriptPrompt,
            "language": selectedLanguage,
            "level": currentLevel
        ]) else { return }
        var req = URLRequest(url: URL(string: "\(API_BASE)/scripts/generate")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = payload
        URLSession.shared.dataTask(with: req) { data, _, _ in
            DispatchQueue.main.async {
                isGenerating = false
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let script = json["script"] as? String else { return }
                generatedScript = script
                generatedTranslation = (json["translation"] as? String) ?? ""
                loadScripts()
            }
        }.resume()
    }

    // MARK: - Script display helpers

    /// Split text into sentences on . ! ? keeping the punctuation attached.
    private func splitIntoSentences(_ text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        for char in text {
            current.append(char)
            if ".!?".contains(char) {
                let s = current.trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { sentences.append(s) }
                current = ""
            }
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { sentences.append(tail) }
        return sentences
    }

    /// Renders script + translation interleaved sentence-by-sentence.
    /// Falls back to stacked blocks if sentence counts don't match.
    @ViewBuilder
    private func interleavedScriptContent(targetColor: Color) -> some View {
        let targets      = splitIntoSentences(scriptText)
        let translations = splitIntoSentences(scriptTranslation)
        let canInterleave = !scriptTranslation.isEmpty
            && !targets.isEmpty
            && targets.count == translations.count

        VStack(alignment: .leading, spacing: 16) {
            if canInterleave {
                ForEach(Array(targets.enumerated()), id: \.offset) { i, sentence in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(sentence)
                            .font(.system(size: 17, design: .monospaced))
                            .foregroundColor(targetColor)
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                        translationBlock(translations[i])
                    }
                }
            } else {
                Text(scriptText)
                    .font(.system(size: 17, design: .monospaced))
                    .foregroundColor(targetColor)
                    .lineSpacing(10)
                    .fixedSize(horizontal: false, vertical: true)
                if !scriptTranslation.isEmpty {
                    translationBlock(scriptTranslation)
                }
            }
        }
    }

    /// Readable translation block with blue left-border accent.
    @ViewBuilder
    private func translationBlock(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Color(hex: "#3b82f6")
                .frame(width: 2)
            Text(text)
                .font(.system(size: 15, design: .monospaced))
                .foregroundColor(.white.opacity(0.75))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Speed slider
struct SpeedSliderView: View {
    @Binding var speed: Double
    var tintColor: Color
    var mutedColor: Color

    private var label: String {
        String(format: "%.1fx", speed)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(tintColor.opacity(0.85))
                .tracking(1)
            HStack(spacing: 8) {
                Image(systemName: "tortoise.fill")
                    .font(.system(size: 11))
                    .foregroundColor(mutedColor)
                Slider(value: $speed, in: 0.5...1.5, step: 0.05)
                    .tint(tintColor)
                Image(systemName: "hare.fill")
                    .font(.system(size: 11))
                    .foregroundColor(mutedColor)
            }
        }
    }
}

// MARK: - Pulsing record button
struct PulsingRecordButton: View {
    let color: Color
    var size: CGFloat = 72
    let action: () -> Void
    @State private var pulsing = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.07))
                    .frame(width: size + 38, height: size + 38)
                    .scaleEffect(pulsing ? 1.10 : 0.90)
                    .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: pulsing)
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: size + 18, height: size + 18)
                    .scaleEffect(pulsing ? 1.08 : 0.93)
                    .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true).delay(0.15), value: pulsing)
                Circle().fill(color).frame(width: size, height: size)
                Image(systemName: "mic.fill")
                    .font(.system(size: size * 0.36))
                    .foregroundColor(.white)
            }
        }
        .onAppear { pulsing = true }
        .onDisappear { pulsing = false }
    }
}

// MARK: - Recording stop button (red pulsing, no label — label lives in parent)
struct RecordingStopButton: View {
    let onStop: () -> Void
    @State private var pulsing = false

    var body: some View {
        Button(action: onStop) {
            ZStack {
                Circle()
                    .stroke(Color.red.opacity(0.25), lineWidth: 2)
                    .frame(width: 96, height: 96)
                    .scaleEffect(pulsing ? 1.13 : 0.97)
                    .animation(.easeInOut(duration: 0.72).repeatForever(autoreverses: true), value: pulsing)
                Circle().stroke(Color.red, lineWidth: 2).frame(width: 78, height: 78)
                Image(systemName: "stop.fill").font(.system(size: 26)).foregroundColor(.red)
            }
        }
        .onAppear { pulsing = true }
        .onDisappear { pulsing = false }
    }
}

// MARK: - Scripts Sheet
struct ScriptsSheet: View {
    @Binding var scripts: [Script]
    @Binding var scriptPrompt: String
    @Binding var isGenerating: Bool
    @Binding var generatedScript: String
    @Binding var generatedTranslation: String
    @Binding var scriptsLoading: Bool

    let accentColor: Color
    let bgColor: Color
    let surfaceColor: Color
    let borderColor: Color
    let textColor: Color
    let mutedColor: Color
    let onGenerate: () -> Void
    let onSelect: (String, String) -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            bgColor.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("SCRIPTS")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(accentColor)
                        .tracking(4)
                    Spacer()
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark").foregroundColor(mutedColor)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(surfaceColor)
                .overlay(Rectangle().frame(height: 1).foregroundColor(borderColor), alignment: .bottom)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("What do you want to say?")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(mutedColor)
                                .tracking(1)
                            TextField("pitch for a client, my story, a cold intro...", text: $scriptPrompt)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundColor(textColor)
                                .padding(12)
                                .background(surfaceColor)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderColor, lineWidth: 1))
                                .cornerRadius(8)
                            Button { onGenerate() } label: {
                                HStack {
                                    if isGenerating { ProgressView().tint(bgColor) }
                                    Text(isGenerating ? "Generating..." : "Generate Script")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                }
                                .foregroundColor(bgColor)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(accentColor)
                                .cornerRadius(8)
                            }
                            .disabled(isGenerating || scriptPrompt.isEmpty)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)

                        if !generatedScript.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("GENERATED — tap to load")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundColor(accentColor)
                                    .tracking(2)
                                Text(generatedScript)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(textColor)
                                    .lineSpacing(6)
                                if !generatedTranslation.isEmpty {
                                    Text(generatedTranslation)
                                        .font(.system(size: 12, design: .monospaced))
                                        .italic()
                                        .foregroundColor(mutedColor.opacity(0.6))
                                        .lineSpacing(4)
                                }
                            }
                            .padding(14)
                            .background(surfaceColor)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(accentColor.opacity(0.5), lineWidth: 1))
                            .cornerRadius(8)
                            .padding(.horizontal, 20)
                            .onTapGesture { onSelect(generatedScript, generatedTranslation) }
                        }

                        if scriptsLoading {
                            HStack { Spacer(); ProgressView().tint(accentColor); Spacer() }.padding(.top, 20)
                        } else if !scripts.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("SAVED — tap to load")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundColor(mutedColor)
                                    .tracking(2)
                                    .padding(.horizontal, 20)
                                ForEach(scripts) { script in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(script.title)
                                                .font(.system(size: 13, design: .monospaced))
                                                .foregroundColor(textColor)
                                            if let diff = script.difficulty {
                                                Text("LVL \(diff)")
                                                    .font(.system(size: 8, design: .monospaced))
                                                    .foregroundColor(mutedColor)
                                                    .tracking(1)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.left")
                                            .font(.system(size: 11))
                                            .foregroundColor(mutedColor)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(surfaceColor)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(borderColor, lineWidth: 1))
                                    .cornerRadius(8)
                                    .padding(.horizontal, 20)
                                    .onTapGesture { onSelect(script.content, script.translation ?? "") }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
        }
    }
}

// MARK: - Marked transcript (compare phase)
/// Renders source words with per-word feedback coloring based on divergence
/// from the user's recorded attempt. Matched → normal. Moderate divergence →
/// amber underline. Poor match / missed → bold red + red underline.
struct MarkedTranscriptView: View {
    let sourceWords: [WordData]
    let userWords: [WordData]
    var textColor: Color
    var mutedColor: Color
    var accentColor: Color
    var redColor: Color

    private struct WordFeedback: Identifiable {
        let id = UUID()
        let word: String
        let divergence: Float   // 0 = perfect match, 1 = totally missed
    }

    private var feedback: [WordFeedback] {
        sourceWords.enumerated().map { i, src in
            guard i < userWords.count else {
                return WordFeedback(word: src.word, divergence: 1.0)
            }
            let u = userWords[i]
            // Energy captures loudness/confidence; pitch captures intonation
            let energyDiff = abs(src.energy - u.energy)
            let pitchDiff  = abs(src.pitch  - u.pitch)
            let div = min(1.0, energyDiff * 0.55 + pitchDiff * 0.45)
            return WordFeedback(word: src.word, divergence: div)
        }
    }

    var body: some View {
        WrapLayout(hSpacing: 8, vSpacing: 14) {
            ForEach(feedback) { f in
                wordToken(f)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .animation(.easeInOut(duration: 0.4), value: sourceWords.count)
    }

    @ViewBuilder
    private func wordToken(_ f: WordFeedback) -> some View {
        if f.divergence < 0.4 {
            // Good match — clean text
            Text(f.word)
                .font(.system(size: 17, design: .monospaced))
                .foregroundColor(textColor)
        } else if f.divergence < 0.7 {
            // Moderate — amber underline + gentle opacity pulse
            Text(f.word)
                .font(.system(size: 17, design: .monospaced))
                .foregroundColor(textColor)
                .underline(true, color: accentColor)
                .modifier(OpacityPulse())
        } else {
            // Poor / missed — bold red + slow scale pulse
            Text(f.word)
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .foregroundColor(redColor)
                .underline(true, color: redColor)
                .modifier(ScalePulse())
        }
    }
}

// MARK: - Compare phase animation modifiers
/// Red words: slow scale breathe 1.0 → 1.05, drawing the eye without jarring motion.
struct ScalePulse: ViewModifier {
    @State private var active = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? 1.05 : 1.0)
            .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: active)
            .onAppear { active = true }
    }
}

/// Amber words: gentle opacity breathe 1.0 → 0.55, softer than scale.
struct OpacityPulse: ViewModifier {
    @State private var active = false
    func body(content: Content) -> some View {
        content
            .opacity(active ? 0.55 : 1.0)
            .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: active)
            .onAppear { active = true }
    }
}

// MARK: - Color hex initialiser
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double(int & 0xFF)          / 255
        self.init(red: r, green: g, blue: b)
    }
}
