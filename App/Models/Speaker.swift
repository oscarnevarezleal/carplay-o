import AVFoundation

/// Speaks over music, lowering it only while talking.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    var isMuted = false {
        didSet { if isMuted { stop() } }
    }
    /// While the microphone is open, prompts would be heard as commands.
    var isHeldForMicrophone = false

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String, evenIfMuted: Bool = false) {
        guard evenIfMuted || !isMuted, !isHeldForMicrophone else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt,
                                 options: [.interruptSpokenAudioAndMixWithOthers, .duckOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func releaseAudio() {
        guard !synthesizer.isSpeaking, !isHeldForMicrophone else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in releaseAudio() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in releaseAudio() }
    }
}
