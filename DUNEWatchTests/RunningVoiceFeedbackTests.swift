import AVFoundation
import Foundation
import Testing
@testable import DUNEWatch

@Suite("Running voice feedback")
@MainActor
struct RunningVoiceFeedbackTests {
    @Test("Running events produce short localized cues")
    func eventMessages() {
        let (feedback, _) = makeFeedback()
        #expect(feedback.message(for: .started) == "Run started.")
        #expect(feedback.message(for: .paused) == "Run paused.")
        #expect(feedback.message(for: .resumed) == "Run resumed.")
        #expect(feedback.message(for: .ended) == "Run finished.")
        #expect(feedback.message(for: .split(distanceMeters: 3_000, durationSeconds: 915, paceSecondsPerKm: 305)) ==
            "3 kilometers in 15 minutes, 15 seconds. Pace 5 minutes, 5 seconds per kilometer.")
    }

    @Test("Spoken text follows the voice language",
          arguments: [("ko-KR", "러닝을 시작합니다."), ("ja-JP", "ランニングを開始します。")])
    func localizedStartCue(language: String, expected: String) {
        let (feedback, _) = makeFeedback(locale: Locale(identifier: language))
        #expect(feedback.message(for: .started) == expected)
    }

    @Test("Invalid distance cues are not spoken")
    func invalidSplit() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .split(distanceMeters: 0, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: .nan))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 0))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 3_600))
        feedback.announce(event: .split(distanceMeters: -1_000, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: .infinity))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: -.infinity))
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: -300))
        #expect(speaker.messages.isEmpty)
    }

    @Test("Only the newest split cue waits behind active speech")
    func replacesPendingSplit() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.announce(event: .split(distanceMeters: 2_000, durationSeconds: 300, paceSecondsPerKm: 330))
        #expect(speaker.messages.count == 1)
        speaker.finish()
        #expect(speaker.messages.count == 2)
        #expect(speaker.messages[1].contains("2 kilometers"))
    }

    @Test("A session event interrupts a pending distance cue")
    func interruptsPendingDistance() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.announce(event: .paused)
        #expect(speaker.stopCount >= 1)
        speaker.finish()
        #expect(speaker.messages == ["Run started.", "Run paused."])
    }

    @Test("Stopping removes pending distance announcements")
    func stopClearsPendingDistance() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.stop()
        speaker.finish()
        #expect(speaker.messages == ["Run started."])
        feedback.announce(event: .resumed)
        #expect(speaker.messages.last == "Run resumed.")
    }

    @Test("Disabling feedback persists and cancels speech")
    func disablingPersists() throws {
        let suite = "RunningVoiceFeedbackTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let speaker = MockRunningVoiceSpeaker()
        let feedback = RunningVoiceFeedback(defaults: defaults, speaker: speaker, locale: Locale(identifier: "en"))
        #expect(feedback.isEnabled)
        feedback.announce(event: .started)
        feedback.isEnabled = false
        feedback.announce(event: .paused)
        #expect(speaker.messages == ["Run started."])
        #expect(speaker.stopCount >= 1)
        #expect(!RunningVoiceFeedback(defaults: defaults, speaker: speaker).isEnabled)
    }

    @Test("Settings persist and volume is forwarded without changing system volume")
    func settingsAndVolume() throws {
        let suite = "RunningVoiceSettingsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let speaker = MockRunningVoiceSpeaker()
        let feedback = RunningVoiceFeedback(defaults: defaults, speaker: speaker, locale: Locale(identifier: "en"))
        feedback.settings = RunningFeedbackSettings(
            distanceIntervalMeters: 500,
            volume: 0.4,
            paceAlertsEnabled: true,
            targetPaceSecondsPerKm: 330,
            paceToleranceSecondsPerKm: 30
        )
        feedback.announce(event: .started)
        #expect(speaker.volumes == [0.4])
        let restored = RunningVoiceFeedback(defaults: defaults, speaker: speaker)
        #expect(restored.settings.distanceIntervalMeters == 500)
        #expect(restored.settings.volume == 0.4)
        #expect(restored.settings.voiceStyle == .f5)
        #expect(restored.settings.paceAlertsEnabled)
        #expect(restored.settings.targetPaceSecondsPerKm == 330)
        #expect(restored.settings.paceToleranceSecondsPerKm == 30)
        feedback.settings.volume = 0
        feedback.announce(event: .resumed)
        #expect(speaker.messages == ["Run started."])
    }

    @Test("Voice style defaults, persists, and rejects unknown saved values")
    func voiceStylePersistence() throws {
        let suite = "RunningVoiceStyleTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let speaker = MockRunningVoiceSpeaker()
        let feedback = RunningVoiceFeedback(defaults: defaults, speaker: speaker)
        #expect(feedback.settings.voiceStyle == .f5)
        feedback.settings.voiceStyle = .m1
        let selected = try #require(RunningVoicePreference.read(from: defaults))
        #expect(selected.style == .m1)
        #expect(selected.updatedAt > 0)
        #expect(RunningVoicePreference.decode(defaults.data(forKey: RunningVoicePreference.storageKey)) == selected)
        feedback.preview(style: .f5)
        #expect(RunningVoicePreference.read(from: defaults) == selected)
        feedback.stopPreview()
        #expect(RunningVoiceFeedback(defaults: defaults, speaker: speaker).settings.voiceStyle == .m1)
        let remote = RunningVoicePreference(style: .f1, updatedAt: selected.updatedAt + 1)
        #expect(RunningVoicePreference.apply(remote, in: defaults))
        feedback.settings.voiceStyle = .f1
        #expect(RunningVoicePreference.read(from: defaults) == remote)
        defaults.set("unknown", forKey: "runningFeedback.voiceStyle")
        #expect(RunningVoiceFeedback(defaults: defaults, speaker: speaker).settings.voiceStyle == .f1)
        defaults.removeObject(forKey: RunningVoicePreference.storageKey)
        #expect(RunningVoiceFeedback(defaults: defaults, speaker: speaker).settings.voiceStyle == .f5)

        defaults.set("F1", forKey: RunningVoicePreference.legacyStyleKey)
        let legacy = RunningVoiceFeedback(defaults: defaults, speaker: speaker)
        #expect(legacy.settings.voiceStyle == .f1)
        legacy.settings.voiceStyle = .m5
        let migrated = try #require(RunningVoicePreference.decode(defaults.data(forKey: RunningVoicePreference.storageKey)))
        #expect(migrated.style == .m5)
        #expect(migrated.updatedAt > 0)
    }

    @Test("Preview uses the selected Korean recording while feedback is disabled and replaces itself")
    func previewOwnership() {
        let (feedback, speaker) = makeFeedback()
        feedback.isEnabled = false
        feedback.settings.voiceStyle = .m1
        feedback.preview()
        #expect(feedback.previewingStyle == .m1)
        #expect(speaker.messages.last == "일 킬로미터, 오 분 십이 초.")
        #expect(speaker.recordings.last == RunningVoiceRecording(style: .m1,
            prompt: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312)))
        feedback.preview(style: .f5)
        #expect(speaker.messages.count == 2)
        #expect(speaker.recordings.last.flatMap { $0 }?.style == .f5)
        #expect(feedback.previewingStyle == .f5)
        #expect(feedback.settings.voiceStyle == .m1)
        speaker.finish()
        #expect(feedback.previewingStyle == nil)
        feedback.preview(style: .f1)
        feedback.stopPreview()
        #expect(feedback.previewingStyle == nil)
        feedback.settings.volume = 0
        feedback.preview()
        #expect(speaker.messages.count == 3)
    }

    @Test("Preview does not interrupt a running workout cue")
    func previewRespectsWorkoutAudio() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        let stopsBefore = speaker.stopCount
        feedback.preview()
        feedback.stopPreview()
        #expect(feedback.previewingStyle == nil)
        #expect(speaker.stopCount == stopsBefore)
        #expect(speaker.messages == ["Run started."])
    }

    @Test("Stopping a sample forwards queued workout feedback without changing voice preference")
    func stopPreviewResumesProgressCue() {
        let (feedback, speaker) = makeFeedback(locale: Locale(identifier: "ko-KR"))
        feedback.settings.voiceStyle = .m1
        feedback.preview(style: .f1)
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312))
        #expect(speaker.messages.count == 1)
        feedback.stopPreview()
        #expect(feedback.previewingStyle == nil)
        #expect(feedback.settings.voiceStyle == .m1)
        #expect(speaker.recordings.last.flatMap { $0 }?.style == .m1)
        #expect(speaker.messages.count == 2)
    }

    @Test("Only Korean cues request recordings with rounded split values")
    func recordedCueSelection() {
        let (korean, speaker) = makeFeedback(locale: Locale(identifier: "ko-KR"))
        korean.settings.voiceStyle = .m5
        korean.announce(event: .split(distanceMeters: 500, durationSeconds: 150.6, paceSecondsPerKm: 301.6))
        #expect(speaker.recordings.last == RunningVoiceRecording(style: .m5,
            prompt: .split(distanceMeters: 500, durationSeconds: 151, paceSecondsPerKm: 302)))
        let (english, englishSpeaker) = makeFeedback()
        english.announce(event: .started)
        #expect(englishSpeaker.recordings == [nil])
    }

    @Test("Legacy phone cue decodes without a recording")
    func legacyPhoneCue() throws {
        let cue = WatchRunningVoiceCue(id: UUID(), text: "러닝", language: "ko-KR", volume: 1, sentAt: Date())
        let data = try JSONEncoder().encode(cue)
        let decoded = try JSONDecoder().decode(WatchRunningVoiceCue.self, from: data)
        #expect(decoded.recording == nil)
        #expect(decoded.canPlay(at: cue.sentAt))
    }

    @Test("Phone cue rejects invalid recording values while accepting legacy text")
    func phoneCueRecordingValidation() throws {
        let date = Date(timeIntervalSince1970: 1_000)
        let invalid = RunningVoiceRecording(style: .f5,
            prompt: .split(distanceMeters: 3_000, durationSeconds: 312, paceSecondsPerKm: 312))
        let cue = WatchRunningVoiceCue(id: UUID(), text: "sample", language: "ko-KR",
            volume: 1, sentAt: date, recording: invalid)
        #expect(!cue.canPlay(at: date))
        let decoded = try JSONDecoder().decode(WatchRunningVoiceCue.self, from: JSONEncoder().encode(cue))
        #expect(!decoded.canPlay(at: date))
        let wrongLanguage = WatchRunningVoiceCue(id: UUID(), text: "sample", language: "en-US",
            volume: 1, sentAt: date, recording: RunningVoiceRecording(style: .f5, prompt: .started))
        #expect(!wrongLanguage.canPlay(at: date))
        let legacy = WatchRunningVoiceCue(id: UUID(), text: "sample", language: "en-US",
            volume: 1, sentAt: date)
        #expect(legacy.canPlay(at: date))
    }

    @Test("Interval changes remove queued splits from the old setting")
    func intervalChangeClearsQueuedSplit() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        feedback.announce(event: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 300))
        feedback.settings.distanceIntervalMeters = 500
        speaker.finish()
        #expect(speaker.messages == ["Run started."])
    }

    @Test("Pace setting changes remove queued hints based on old targets")
    func paceChangeClearsQueuedHint() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        feedback.announce(event: .tooFast)
        feedback.settings.targetPaceSecondsPerKm = 330
        speaker.finish()
        #expect(speaker.messages == ["Run started."])

        feedback.settings.paceAlertsEnabled = true
        feedback.announce(event: .resumed)
        feedback.announce(event: .tooSlow)
        feedback.settings.paceAlertsEnabled = false
        speaker.finish()
        #expect(speaker.messages == ["Run started.", "Run resumed."])
    }

    @Test("Split and pace alerts use localized cue text")
    func newCueText() {
        let (feedback, _) = makeFeedback()
        #expect(feedback.message(for: .split(distanceMeters: 500, durationSeconds: 150, paceSecondsPerKm: 300)) ==
            "500 meters in 2 minutes, 30 seconds. Pace 5 minutes per kilometer.")
        #expect(feedback.message(for: .tooFast) == "Slow down. You are faster than your target pace.")
        #expect(feedback.message(for: .tooSlow) == "Speed up. You are slower than your target pace.")
    }

    @Test("Kilometer cues speak the split once and omit zero seconds",
          arguments: [
              ("en-US", "1 kilometer in 5 minutes.", "1 kilometer in 5 minutes, 12 seconds."),
              ("ko-KR", "1킬로미터 구간, 5분 걸렸어요.", "1킬로미터 구간, 5분 12초 걸렸어요."),
              ("ja-JP", "1キロメートルの区間、5分でした。", "1キロメートルの区間、5分 12秒でした。")
          ])
    func localizedKilometer(language: String, wholeMinute: String, withSeconds: String) {
        let (feedback, _) = makeFeedback(locale: Locale(identifier: language))
        #expect(feedback.message(for: .split(distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: 300)) == wholeMinute)
        #expect(feedback.message(for: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312)) == withSeconds)
    }

    @Test("Korean half- and two-kilometer cues retain the distinct pace")
    func localizedOtherIntervals() {
        let (feedback, _) = makeFeedback(locale: Locale(identifier: "ko-KR"))
        #expect(feedback.message(for: .split(distanceMeters: 500, durationSeconds: 150, paceSecondsPerKm: 300)) ==
            "500미터 구간, 2분 30초 걸렸어요. 1킬로미터당 5분 페이스예요.")
        #expect(feedback.message(for: .split(distanceMeters: 2_000, durationSeconds: 600, paceSecondsPerKm: 300)) ==
            "2킬로미터 구간, 10분 걸렸어요. 1킬로미터당 5분 페이스예요.")
    }

    @Test("Spoken duration handles rounding and hours naturally")
    func localizedDurationBoundaries() {
        let (feedback, _) = makeFeedback(locale: Locale(identifier: "ko-KR"))
        #expect(feedback.message(for: .split(distanceMeters: 1_000, durationSeconds: 59.9, paceSecondsPerKm: 59.9)) ==
            "1킬로미터 구간, 1분 걸렸어요.")
        #expect(feedback.message(for: .split(distanceMeters: 2_000, durationSeconds: 3_600, paceSecondsPerKm: 1_800)) ==
            "2킬로미터 구간, 1시간 걸렸어요. 1킬로미터당 30분 페이스예요.")
    }

    @Test("The best available voice matches the cue language", arguments: ["en-US", "ko-KR", "ja-JP"])
    func preferredVoice(language: String) {
        let defaultVoice = AVSpeechSynthesisVoice(language: language)
        let availableVoices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language == language
                && !$0.voiceTraits.contains(.isNoveltyVoice)
                && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        let highestQuality = availableVoices.map(\.quality.rawValue).max() ?? 0
        let selected = AVRunningVoiceSpeaker.preferredVoice(language: language)

        if defaultVoice == nil, availableVoices.isEmpty {
            #expect(selected?.identifier == AVSpeechSynthesisVoice(language: "en-US")?.identifier)
            return
        }
        #expect((selected?.quality.rawValue ?? 0) == max(highestQuality, defaultVoice?.quality.rawValue ?? 0))
        if let selected {
            #expect(selected.language == language)
        }
        if let defaultVoice, defaultVoice.quality.rawValue >= highestQuality {
            #expect(selected?.identifier == defaultVoice.identifier)
        }
    }

    @Test("Unavailable languages use the explicit English fallback when available")
    func unavailableVoiceLanguage() {
        let selected = AVRunningVoiceSpeaker.preferredVoice(language: "zz-ZZ")
        #expect(selected?.identifier == AVSpeechSynthesisVoice(language: "en-US")?.identifier)
    }

    @Test("A kilometer uses the distance speaker while workout events stay local")
    func kilometerUsesDistanceSpeaker() {
        let (feedback, speaker) = makeFeedback()
        feedback.announce(event: .started)
        speaker.finish()
        feedback.processProgress(distanceMeters: 990, activeElapsed: 297)
        #expect(speaker.distanceMessages.isEmpty)
        feedback.processProgress(distanceMeters: 1_010, activeElapsed: 303)
        #expect(speaker.distanceMessages == [
            "1 kilometer in 5 minutes."
        ])
    }

    @Test("Expired, future-dated, and muted cues cannot be played on the phone",
          arguments: [(0.0, Float(1), true), (5.0, 1, false), (-2.0, 1, false), (0.0, 0, false)])
    func phoneCueEligibility(age: TimeInterval, volume: Float, shouldPlay: Bool) throws {
        let sentAt = Date(timeIntervalSince1970: 1_000)
        let cue = WatchRunningVoiceCue(
            id: UUID(), text: "1 kilometer in 5 minutes.", language: "en-US", volume: volume, sentAt: sentAt
        )
        let received = try JSONDecoder().decode(WatchRunningVoiceCue.self, from: JSONEncoder().encode(cue))
        #expect(received.id == cue.id)
        #expect(received.canPlay(at: sentAt.addingTimeInterval(age)) == shouldPlay)
    }

    @Test("A later cancellation does not allow an older cancelled request to replay")
    func keepsOverlappingPhoneCueCancellations() {
        let now = Date(timeIntervalSince1970: 1_000)
        let first = UUID()
        let second = UUID()
        var cancellations = WatchRunningVoiceCancellations()
        cancellations.record(first, at: now)
        cancellations.record(second, at: now.addingTimeInterval(2))

        #expect(cancellations.contains(first, at: now.addingTimeInterval(3)))
        #expect(cancellations.contains(second, at: now.addingTimeInterval(3)))
        #expect(!cancellations.contains(first, at: now.addingTimeInterval(6)))
        #expect(cancellations.contains(second, at: now.addingTimeInterval(6)))
    }

    @Test("Audible feedback restarts pace readiness without losing split progress", arguments: [false, true])
    func unmutingRestartsPaceAlerts(useVolume: Bool) {
        let (feedback, speaker) = makeFeedback()
        feedback.settings = RunningFeedbackSettings(paceAlertsEnabled: true)
        if useVolume { feedback.settings.volume = 0 } else { feedback.isEnabled = false }
        for second in stride(from: 10.0, through: 40, by: 10) {
            feedback.processProgress(distanceMeters: second * 1_000 / 300, activeElapsed: second)
        }
        #expect(speaker.messages.isEmpty)
        if useVolume { feedback.settings.volume = 0.7 } else { feedback.isEnabled = true }
        for second in stride(from: 50.0, through: 80, by: 10) {
            feedback.processProgress(distanceMeters: second * 1_000 / 300, activeElapsed: second)
        }
        #expect(speaker.messages == ["Slow down. You are faster than your target pace."])
        speaker.finish()
        feedback.processProgress(distanceMeters: 1_000, activeElapsed: 300)
        #expect(speaker.messages.last ==
            "1 kilometer in 5 minutes.")
    }

    private func makeFeedback(locale: Locale = Locale(identifier: "en")) -> (RunningVoiceFeedback, MockRunningVoiceSpeaker) {
        let speaker = MockRunningVoiceSpeaker()
        let defaults = UserDefaults(suiteName: "RunningVoiceFeedbackTests.\(UUID().uuidString)")!
        return (RunningVoiceFeedback(defaults: defaults, speaker: speaker, locale: locale), speaker)
    }
}

@MainActor
private final class MockRunningVoiceSpeaker: RunningVoiceSpeaking {
    var messages: [String] = []
    var distanceMessages: [String] = []
    var volumes: [Float] = []
    var recordings: [RunningVoiceRecording?] = []
    var stopCount = 0
    private var completion: (@MainActor () -> Void)?

    func speak(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void) {
        messages.append(text)
        volumes.append(volume)
        recordings.append(recording)
        completion = onFinish
    }

    func speakDistance(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void) {
        distanceMessages.append(text)
        speak(text, language: language, volume: volume, recording: recording, onFinish: onFinish)
    }

    func stop() {
        stopCount += 1
        completion = nil
    }

    func finish() {
        let current = completion
        completion = nil
        current?()
    }
}
