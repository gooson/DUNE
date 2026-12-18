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
    private var voicesByLanguage: [String: AVSpeechSynthesisVoice] = [:]

    override init() {
        super.init()
        synthesizer.delegate = self
        NotificationCenter.default.addObserver(
            self, selector: #selector(availableVoicesDidChange(_:)),
            name: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil
        )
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

    static func preferredVoice(language: String) -> AVSpeechSynthesisVoice? {
        let defaultVoice = AVSpeechSynthesisVoice(language: language)
        // Siri voices aren't exposed to speech synthesis. Prefer the highest
        // installed quality for this language, retaining the default on ties.
        let bestVoice = AVSpeechSynthesisVoice.speechVoices()
            .filter {
                $0.language == language
                    && !$0.voiceTraits.contains(.isNoveltyVoice)
                    && !$0.voiceTraits.contains(.isPersonalVoice)
            }
            .max { $0.quality.rawValue < $1.quality.rawValue }
        if let bestVoice, bestVoice.quality.rawValue > (defaultVoice?.quality.rawValue ?? 0) {
            return bestVoice
        }
        return defaultVoice ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    private func voice(for language: String) -> AVSpeechSynthesisVoice? {
        if let cached = voicesByLanguage[language] { return cached }
        let voice = Self.preferredVoice(language: language)
        voicesByLanguage[language] = voice
        return voice
    }

    @objc private nonisolated func availableVoicesDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.voicesByLanguage.removeAll()
        }
    }

    func play(
        _ text: String, language: String, volume: Float, requiresHeadphones: Bool = false,
        onFinish: @escaping @MainActor () -> Void
    ) -> Bool {
        stop()
        guard let voice = voice(for: language) else { return false }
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
        utterance.voice = voice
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
