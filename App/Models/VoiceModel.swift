import AVFoundation
import Observation
import Speech

/// Push-to-talk: listens for one command and stops after a short silence.
@MainActor
@Observable
final class VoiceModel {
    private(set) var isListening = false
    private(set) var transcript = ""
    /// Shown briefly after a command.
    var message: String? {
        didSet { scheduleMessageClear() }
    }

    @ObservationIgnored var onTranscript: (String) -> Void = { _ in }
    @ObservationIgnored var onListeningChange: (Bool) -> Void = { _ in }

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silenceTimer: Task<Void, Never>?
    @ObservationIgnored private var clearTimer: Task<Void, Never>?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var sessionID = 0

    func listen() async {
        guard !isListening, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        message = nil

        guard await Self.requestAccess() else {
            message = "Allow Microphone and Speech Recognition in iPhone Settings to use voice."
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            message = "Voice isn't available right now."
            return
        }

        transcript = ""
        sessionID += 1
        let id = sessionID
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request
        onListeningChange(true)

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.duckOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
            try Self.start(engine, feeding: request)
        } catch {
            close()
            message = "The microphone couldn't start."
            return
        }

        isListening = true
        restartSilenceTimer(seconds: 5)
        task = Self.recognize(request, with: recognizer) { [weak self] text, ended in
            Task { @MainActor in self?.receive(text, ended: ended, id: id) }
        }
    }

    func finish() {
        guard isListening else { return }
        let text = transcript
        close()
        onTranscript(text)
    }

    private func receive(_ text: String?, ended: Bool, id: Int) {
        guard isListening, id == sessionID else { return }
        if let text, !text.isEmpty, text != transcript {
            transcript = text
            restartSilenceTimer(seconds: 1.5)
        }
        if ended { finish() }
    }

    private func close() {
        silenceTimer?.cancel()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        onListeningChange(false)
    }

    private func restartSilenceTimer(seconds: Double) {
        silenceTimer?.cancel()
        silenceTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.finish() }
        }
    }

    private func scheduleMessageClear() {
        clearTimer?.cancel()
        guard message != nil else { return }
        clearTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.message = nil }
        }
    }

    // The callbacks below run on background threads, so they are created
    // outside the main actor.

    nonisolated private static func requestAccess() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    nonisolated private static func start(
        _ engine: AVAudioEngine, feeding request: SFSpeechAudioBufferRecognitionRequest
    ) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        try engine.start()
    }

    nonisolated private static func recognize(
        _ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer,
        update: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.bestTranscription.formattedString, error != nil || result?.isFinal == true)
        }
    }
}
