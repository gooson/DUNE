import AVFoundation
import Foundation
import OSLog

@MainActor
final class AVRunningVoiceSpeaker: NSObject, @preconcurrency AVSpeechSynthesizerDelegate {
    private static let logger = Logger(subsystem: "com.raftel.dailve", category: "RunningVoiceFeedback")
    private let synthesizer = AVSpeechSynthesizer()
    private var onFinish: (@MainActor () -> Void)?
    private var currentUtterance: AVSpeechUtterance?
    private var isSessionActive = false
    private var requiresHeadphones = false
    private var headphoneSpeechDeadline: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
        #if os(iOS)
        NotificationCenter.default.addObserver(
            self, selector: #selector(outputRouteDidChange(_:)),
            name: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance()
        )
        #endif
    }

    static var hasHeadphoneRoute: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { port in
            [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE].contains(port.portType)
        }
    }

    func play(
        _ text: String, language: String, volume: Float, requiresHeadphones: Bool = false,
        onFinish: @escaping @MainActor () -> Void
    ) -> Bool {
        stop()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playback,
                mode: .voicePrompt,
                options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers]
            )
            try session.setActive(true)
            isSessionActive = true
        } catch {
            // Avoid queuing silent speech when the audio session cannot be activated.
            Self.logger.error("Could not activate running audio: \(error.localizedDescription, privacy: .public)")
            return false
        }

        guard !requiresHeadphones || Self.hasHeadphoneRoute else {
            restoreAudioSession()
            return false
        }
        self.onFinish = onFinish
        self.requiresHeadphones = requiresHeadphones
        let utterance = AVSpeechUtterance(string: text)
        currentUtterance = utterance
        utterance.voice = AVSpeechSynthesisVoice(language: language)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.volume = volume
        synthesizer.speak(utterance)
        if requiresHeadphones {
            headphoneSpeechDeadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { return }
                self?.stop(notifyCompletion: true)
            }
        }
        return true
    }

    func stop(notifyCompletion: Bool = false) {
        let completion = notifyCompletion ? onFinish : nil
        clearUtterance()
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        restoreAudioSession()
        completion?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        complete(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        complete(utterance)
    }

    private func complete(_ utterance: AVSpeechUtterance) {
        guard currentUtterance === utterance else { return }
        let completion = onFinish
        clearUtterance()
        restoreAudioSession()
        completion?()
    }

    private func clearUtterance() {
        currentUtterance = nil
        onFinish = nil
        requiresHeadphones = false
        headphoneSpeechDeadline?.cancel()
        headphoneSpeechDeadline = nil
    }

    #if os(iOS)
    @objc private nonisolated func outputRouteDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, self.requiresHeadphones, !Self.hasHeadphoneRoute else { return }
            self.stop(notifyCompletion: true)
        }
    }
    #endif

    private func restoreAudioSession() {
        guard isSessionActive else { return }
        isSessionActive = false
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            // Deactivation may fail if another audio owner changed the session.
            Self.logger.error("Could not restore running audio: \(error.localizedDescription, privacy: .public)")
        }
    }
}
