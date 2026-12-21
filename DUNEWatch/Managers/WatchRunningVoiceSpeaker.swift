import AVFoundation
import Foundation

@MainActor
final class WatchRunningVoiceSpeaker: RunningVoiceSpeaking {
    private let localSpeaker = AVRunningVoiceSpeaker()
    private var phoneCueID: UUID?
    private var phoneReplyDeadline: Task<Void, Never>?

    func speak(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void) {
        stop()
        if !localSpeaker.play(text, language: language, volume: volume, recording: recording, onFinish: onFinish) {
            onFinish()
        }
    }

    func speakDistance(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void) {
        stop()
        let cue = WatchRunningVoiceCue(id: UUID(), text: text, language: language, volume: volume, sentAt: Date(), recording: recording)
        phoneCueID = cue.id

        // An idle Watch may remember a headset that is currently playing iPhone media.
        let isPlayingWatchMedia = AVAudioSession.sharedInstance().isOtherAudioPlaying
            && AVRunningVoiceSpeaker.hasHeadphoneRoute
        guard !isPlayingWatchMedia,
              WatchConnectivityManager.shared.requestRunningVoice(cue, completion: { [weak self] mayHavePlayed in
                  guard let self, self.phoneCueID == cue.id else { return }
                  self.clearPhoneCue()
                  if !mayHavePlayed, cue.canPlay(at: Date()) {
                      self.speak(text, language: language, volume: volume, recording: recording, onFinish: onFinish)
                  } else {
                      onFinish()
                  }
              }) else {
            clearPhoneCue()
            speak(text, language: language, volume: volume, recording: recording, onFinish: onFinish)
            return
        }

        // A missing reply may follow completed speech, so don't replay it locally.
        phoneReplyDeadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self, self.phoneCueID == cue.id else { return }
            self.clearPhoneCue()
            WatchConnectivityManager.shared.cancelRunningVoice(cue.id)
            onFinish()
        }
    }

    func stop() {
        let cancelledID = phoneCueID
        clearPhoneCue()
        if let cancelledID { WatchConnectivityManager.shared.cancelRunningVoice(cancelledID) }
        localSpeaker.stop()
    }

    private func clearPhoneCue() {
        phoneCueID = nil
        phoneReplyDeadline?.cancel()
        phoneReplyDeadline = nil
    }
}
