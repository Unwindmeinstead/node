import SwiftUI
import AVFoundation
import Speech

// MARK: - Model

struct NoteItem: Identifiable {
    let id = UUID()
    let text: String
    let category: String
    let date: Date = .init()
}

// MARK: - Main View

struct ContentView: View {
    @State private var inputText: String = ""
    @State private var notes: [NoteItem] = []
    @State private var inferredCategory: String = "Waiting for note…"
    @State private var isClassifying: Bool = false

    @StateObject private var speechManager = SpeechManager()

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(Array(notes.enumerated()), id: \.1.id) { index, note in
                            NoteCardView(note: note, index: index)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity
                                ))
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 32)
                    .padding(.bottom, 96)
                }
            }

            VStack {
                Spacer()
                InputBar(
                    text: $inputText,
                    inferredCategory: inferredCategory,
                    isClassifying: isClassifying,
                    isRecording: speechManager.isRecording,
                    onTextChange: classifyLocally,
                    onCommit: addNote,
                    onMicTap: toggleMic
                )
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: speechManager.transcribedText) { newValue in
            inputText = newValue
            classifyLocally(for: newValue)
        }
    }

    // MARK: - Actions

    private func addNote() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let category = inferredCategory.isEmpty ? "Note" : inferredCategory
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            notes.insert(NoteItem(text: trimmed, category: category), at: 0)
        }

        inputText = ""
        inferredCategory = "Waiting for note…"
        isClassifying = false
        speechManager.resetTranscript()

        // Fire-and-forget Ollama refinement
        Task {
            await refineCategoryWithOllama(for: trimmed)
        }
    }

    private func toggleMic() {
        Task {
            await speechManager.toggleRecording()
        }
    }

    // MARK: - Classification

    private func classifyLocally(for text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            inferredCategory = "Waiting for note…"
            return
        }

        isClassifying = true

        let lower = trimmed.lowercased()
        let category: String

        if lower.contains("todo") || lower.contains("to-do") || lower.contains("task") || lower.contains("buy ") {
            category = "Task"
        } else if lower.contains("goal") || lower.contains("plan") || lower.contains("dream") {
            category = "Goal"
        } else if lower.contains("idea") || lower.contains("concept") {
            category = "Idea"
        } else if lower.contains("meeting") || lower.contains("call") || lower.contains("schedule") {
            category = "Schedule"
        } else {
            category = "Note"
        }

        withAnimation(.easeOut(duration: 0.25)) {
            inferredCategory = category
        }
    }

    private func refineCategoryWithOllama(for text: String) async {
        guard let url = URL(string: "http://127.0.0.1:11434/api/generate") else { return }

        struct OllamaRequest: Encodable {
            let model: String
            let prompt: String
            let stream: Bool
        }

        struct OllamaResponse: Decodable {
            let response: String?
        }

        let prompt = """
        Classify this user input into one concise category word from:
        [Note, Task, Goal, Idea, Schedule, Journal].
        Only reply with the single word category, nothing else.

        Input: "\(text)"
        """

        let body = OllamaRequest(model: "llama3", prompt: prompt, stream: false)

        do {
            let data = try JSONEncoder().encode(body)

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data

            let (responseData, _) = try await URLSession.shared.data(for: request)

            if let decoded = try? JSONDecoder().decode(OllamaResponse.self, from: responseData),
               let raw = decoded.response {
                let cleaned = raw
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .components(separatedBy: CharacterSet.whitespacesAndNewlines)
                    .first ?? "Note"

                await MainActor.run {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                        inferredCategory = cleaned
                        isClassifying = false
                    }
                }
            }
        } catch {
            // If Ollama is not running, silently ignore and keep local category.
            await MainActor.run {
                isClassifying = false
            }
        }
    }
}

// MARK: - Input Bar

struct InputBar: View {
    @Binding var text: String
    let inferredCategory: String
    let isClassifying: Bool
    let isRecording: Bool
    let onTextChange: (String) -> Void
    let onCommit: () -> Void
    let onMicTap: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            AnimatedCategoryLabel(text: labelText, isClassifying: isClassifying)

            TextField("Type a note, task, or goal…", text: $text, onCommit: onCommit)
                .textFieldStyle(PlainTextFieldStyle())
                .foregroundColor(.white)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .padding(.vertical, 10)
                .focused($isFocused)
                .onChange(of: text) { newValue in
                    onTextChange(newValue)
                }

            Button(action: onMicTap) {
                Image(systemName: isRecording ? "waveform.circle.fill" : "mic.fill")
                    .foregroundColor(.black)
                    .padding(10)
                    .background(Color.green.opacity(0.95))
                    .clipShape(Circle())
                    .scaleEffect(isRecording ? 1.1 : 1.0)
                    .animation(.easeInOut(duration: 0.2), value: isRecording)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.06))
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.6), radius: 18, x: 0, y: 10)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                isFocused = true
            }
        }
    }

    private var labelText: String {
        isClassifying ? "Thinking…" : inferredCategory
    }
}

// MARK: - Animated Category Label

struct AnimatedCategoryLabel: View {
    let text: String
    let isClassifying: Bool

    @State private var displayedText: String = ""
    @State private var animationTask: Task<Void, Never>?

    var body: some View {
        Text(displayedText)
            .foregroundColor(Color.white.opacity(0.7))
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .frame(minWidth: 90, alignment: .leading)
            .onAppear {
                startAnimation()
            }
            .onChange(of: text) { _ in
                startAnimation()
            }
    }

    private func startAnimation() {
        animationTask?.cancel()
        displayedText = ""

        animationTask = Task {
            let characters = Array(text)
            for (index, char) in characters.enumerated() {
                try? await Task.sleep(nanoseconds: 30_000_000)
                if Task.isCancelled { return }
                await MainActor.run {
                    displayedText.append(char)
                }
                if index == characters.count - 1 { break }
            }
        }
    }
}

// MARK: - Note Card

struct NoteCardView: View {
    let note: NoteItem
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(note.category.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(Color.green.opacity(0.9))

            Text(note.text)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(.white)

            Text(note.date, style: .time)
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundColor(Color.white.opacity(0.4))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.8), radius: 30, x: 0, y: 22)
        .scaleEffect(1.0 - CGFloat(min(index, 3)) * 0.03)
        .offset(y: CGFloat(index) * -6)
    }
}

// MARK: - Speech Manager

final class SpeechManager: NSObject, ObservableObject {
    @Published var isRecording: Bool = false
    @Published var transcribedText: String = ""

    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func toggleRecording() async {
        if isRecording {
            stopRecording()
        } else {
            await startRecording()
        }
    }

    func resetTranscript() {
        transcribedText = ""
    }

    private func startRecording() async {
        let hasPermission = await requestPermissions()
        guard hasPermission else { return }

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }

        request = SFSpeechAudioBufferRecognitionRequest()
        guard let request = request else { return }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            return
        }

        recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            if let result = result {
                DispatchQueue.main.async {
                    self.transcribedText = result.bestTranscription.formattedString
                }
            }

            if error != nil || (result?.isFinal ?? false) {
                self.stopRecording()
            }
        }

        DispatchQueue.main.async {
            self.isRecording = true
        }
    }

    private func stopRecording() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognitionTask?.cancel()

        DispatchQueue.main.async {
            self.isRecording = false
        }
    }

    private func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return speechStatus == .authorized
    }
}

