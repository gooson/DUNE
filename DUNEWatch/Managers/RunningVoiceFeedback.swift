import Foundation
import Observation

@MainActor
protocol RunningVoiceSpeaking: AnyObject {
    func speak(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void)
    func speakDistance(_ text: String, language: String, volume: Float, recording: RunningVoiceRecording?, onFinish: @escaping @MainActor () -> Void)
    func stop()
}

/// Short, optional spoken cues for a running workout on this Watch.
@MainActor
@Observable
final class RunningVoiceFeedback {
    enum Event {
        case started
        case paused
        case resumed
        case ended
        case split(distanceMeters: Int, durationSeconds: Double, paceSecondsPerKm: Double)
        case tooFast
        case tooSlow

        var isProgressCue: Bool {
            switch self {
            case .split, .tooFast, .tooSlow: true
            case .started, .paused, .resumed, .ended: false
            }
        }
    }

    private static let enabledKey = "runningVoiceFeedbackEnabled"
    private static let settingsPrefix = "runningFeedback."
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let speaker: any RunningVoiceSpeaking
    @ObservationIgnored private let cueBundle: Bundle
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let language: String
    @ObservationIgnored private lazy var distanceFormatter: MeasurementFormatter = {
        let formatter = MeasurementFormatter()
        formatter.locale = Locale(identifier: language)
        formatter.unitStyle = .long
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 3
        return formatter
    }()
    @ObservationIgnored private lazy var durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: language)
        formatter.calendar = calendar
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = .dropAll
        return formatter
    }()
    private var isSpeaking = false
    private(set) var previewingStyle: RunningVoiceStyle?
    private var pendingProgress: Event?
    @ObservationIgnored private var tracker: RunningFeedbackTracker
    private var speechGeneration = 0

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if !isEnabled { stop() }
            if isEnabled, !oldValue { tracker.restartPaceFeedback() }
        }
    }

    var settings: RunningFeedbackSettings {
        didSet {
            let normalized = settings.normalized
            if settings != normalized { settings = normalized }
            if oldValue.distanceIntervalMeters != normalized.distanceIntervalMeters {
                if case .some(.split) = pendingProgress { pendingProgress = nil }
            }
            if oldValue.paceAlertsEnabled != normalized.paceAlertsEnabled
                || oldValue.targetPaceSecondsPerKm != normalized.targetPaceSecondsPerKm
                || oldValue.paceToleranceSecondsPerKm != normalized.paceToleranceSecondsPerKm {
                if case .some(.tooFast) = pendingProgress { pendingProgress = nil }
                if case .some(.tooSlow) = pendingProgress { pendingProgress = nil }
            }
            if oldValue.voiceStyle != normalized.voiceStyle,
               RunningVoicePreference.read(from: defaults)?.style != normalized.voiceStyle {
                _ = RunningVoicePreference.select(normalized.voiceStyle, in: defaults)
            }
            persistSettings()
            tracker.updateSettings(normalized)
            if normalized.volume == 0 { stop() }
            if oldValue.volume == 0, normalized.volume > 0 {
                tracker.restartPaceFeedback()
            }
        }
    }

    init(
        defaults: UserDefaults = .standard,
        speaker: any RunningVoiceSpeaking,
        locale: Locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    ) {
        self.defaults = defaults
        self.speaker = speaker
        self.locale = locale
        switch locale.language.languageCode?.identifier {
        case "ko": self.language = "ko-KR"
        case "ja": self.language = "ja-JP"
        default: self.language = "en-US"
        }
        // String(localized:locale:) formats values with that locale, but resolves
        // translations using the bundle's preferred language.
        let voiceLocale = Locale(identifier: language)
        let localization = voiceLocale.language.languageCode?.identifier ?? "en"
        self.cueBundle = Bundle.main.url(forResource: localization, withExtension: "lproj")
            .flatMap(Bundle.init(url:)) ?? .main
        self.isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        let loadedSettings = Self.loadSettings(from: defaults)
        self.settings = loadedSettings
        self.tracker = RunningFeedbackTracker(settings: loadedSettings)
    }

    func resetProgress(distanceMeters: Double = 0, activeElapsed: Double = 0) {
        pendingProgress = nil
        tracker.resetProgress(distanceMeters: distanceMeters, activeElapsed: activeElapsed)
    }

    func processProgress(distanceMeters: Double, activeElapsed: Double) {
        for cue in tracker.processProgress(distanceMeters: distanceMeters, activeElapsed: activeElapsed) {
            switch cue {
            case .split(let distance, let duration, let pace):
                announce(event: .split(distanceMeters: distance, durationSeconds: duration, paceSecondsPerKm: pace))
            case .tooFast:
                announce(event: .tooFast)
            case .tooSlow:
                announce(event: .tooSlow)
            }
        }
    }

    func suspendProgress() {
        pendingProgress = nil
        tracker.suspendProgress()
    }

    func resumeProgress(distanceMeters: Double, activeElapsed: Double) {
        tracker.resumeProgress(distanceMeters: distanceMeters, activeElapsed: activeElapsed)
    }

    func announce(event: Event) {
        guard isEnabled, settings.volume > 0, let text = message(for: event) else { return }

        if isSpeaking {
            if event.isProgressCue {
                if case .some(.split) = pendingProgress, case .tooFast = event { return }
                if case .some(.split) = pendingProgress, case .tooSlow = event { return }
                pendingProgress = event
                return
            }
            speechGeneration += 1
            speaker.stop()
            isSpeaking = false
            pendingProgress = nil
        }

        isSpeaking = true
        previewingStyle = nil
        speechGeneration += 1
        let generation = speechGeneration
        let onFinish: @MainActor () -> Void = { [weak self] in
            guard let self, self.speechGeneration == generation else { return }
            self.isSpeaking = false
            self.previewingStyle = nil
            guard let pending = self.pendingProgress else { return }
            self.pendingProgress = nil
            self.announce(event: pending)
        }
        if case .split = event {
            speaker.speakDistance(text, language: language, volume: Float(settings.volume), recording: recording(for: event), onFinish: onFinish)
        } else {
            speaker.speak(text, language: language, volume: Float(settings.volume), recording: recording(for: event), onFinish: onFinish)
        }
    }

    /// Plays the fixed Korean sample through the same audio owner as workout cues.
    func preview(style: RunningVoiceStyle? = nil) {
        guard settings.volume > 0, !isSpeaking || previewingStyle != nil else { return }
        speechGeneration += 1
        if previewingStyle != nil { speaker.stop() }

        let style = style ?? settings.voiceStyle
        let text = "일 킬로미터, 오 분 십이 초."
        let recording = RunningVoiceRecording(style: style,
            prompt: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312))
        isSpeaking = true
        previewingStyle = style
        let generation = speechGeneration
        speaker.speak(text, language: "ko-KR", volume: Float(settings.volume), recording: recording) { [weak self] in
            guard let self, self.speechGeneration == generation else { return }
            self.isSpeaking = false
            self.previewingStyle = nil
            if let pending = self.pendingProgress {
                self.pendingProgress = nil
                self.announce(event: pending)
            }
        }
    }

    /// Stops only a sample, allowing queued workout feedback to continue.
    func stopPreview() {
        guard previewingStyle != nil else { return }
        speechGeneration += 1
        previewingStyle = nil
        isSpeaking = false
        speaker.stop()
        if let pending = pendingProgress {
            pendingProgress = nil
            announce(event: pending)
        }
    }

    func recording(for event: Event) -> RunningVoiceRecording? {
        guard language == "ko-KR" else { return nil }
        let prompt: RunningVoicePrompt
        switch event {
        case .started: prompt = .started
        case .paused: prompt = .paused
        case .resumed: prompt = .resumed
        case .ended: prompt = .ended
        case .tooFast: prompt = .tooFast
        case .tooSlow: prompt = .tooSlow
        case .split(let distance, let duration, let pace):
            guard distance > 0, duration.isFinite, duration > 0, duration <= 86_400,
                  pace.isFinite, pace > 0, pace < 3_600 else { return nil }
            prompt = .split(distanceMeters: distance,
                            durationSeconds: Int(max(1, duration.rounded())),
                            paceSecondsPerKm: Int(max(1, pace.rounded())))
        }
        let recording = RunningVoiceRecording(style: settings.voiceStyle, prompt: prompt)
        return recording.clipIDs == nil ? nil : recording
    }

    func stop() {
        speechGeneration += 1
        pendingProgress = nil
        isSpeaking = false
        previewingStyle = nil
        speaker.stop()
    }

    func message(for event: Event) -> String? {
        switch event {
        case .started:
            return String(localized: "Run started.", bundle: cueBundle, locale: locale)
        case .paused:
            return String(localized: "Run paused.", bundle: cueBundle, locale: locale)
        case .resumed:
            return String(localized: "Run resumed.", bundle: cueBundle, locale: locale)
        case .ended:
            return String(localized: "Run finished.", bundle: cueBundle, locale: locale)
        case .split(let distance, let duration, let pace):
            guard distance > 0, duration.isFinite, duration > 0, duration <= 86_400,
                  pace.isFinite, pace > 0, pace < 3_600 else { return nil }
            let measurement = distance >= 1_000
                ? Measurement(value: Double(distance) / 1_000, unit: UnitLength.kilometers)
                : Measurement(value: Double(distance), unit: UnitLength.meters)
            let distanceText = distanceFormatter.string(from: measurement)

            guard let splitTime = durationFormatter.string(from: max(1, duration.rounded())) else { return nil }

            // For a one-kilometer split the pace is identical to the split time.
            if distance == 1_000 {
                return String(localized: "\(distanceText) in \(splitTime).", bundle: cueBundle, locale: locale)
            }
            guard let paceTime = durationFormatter.string(from: max(1, pace.rounded())) else { return nil }
            return String(localized: "\(distanceText) in \(splitTime). Pace \(paceTime) per kilometer.", bundle: cueBundle, locale: locale)
        case .tooFast:
            return String(localized: "Slow down. You are faster than your target pace.", bundle: cueBundle, locale: locale)
        case .tooSlow:
            return String(localized: "Speed up. You are slower than your target pace.", bundle: cueBundle, locale: locale)
        }
    }

    private static func loadSettings(from defaults: UserDefaults) -> RunningFeedbackSettings {
        let standard = RunningFeedbackSettings()
        func number(_ key: String, fallback: Double) -> Double {
            defaults.object(forKey: settingsPrefix + key) as? Double ?? fallback
        }
        return RunningFeedbackSettings(
            distanceIntervalMeters: number("distanceIntervalMeters", fallback: standard.distanceIntervalMeters),
            volume: number("volume", fallback: standard.volume),
            voiceStyle: RunningVoicePreference.read(from: defaults)?.style ?? (defaults.string(forKey: settingsPrefix + "voiceStyle")
                .flatMap(RunningVoiceStyle.init(rawValue:))) ?? .defaultStyle,
            paceAlertsEnabled: defaults.object(forKey: settingsPrefix + "paceAlertsEnabled") as? Bool
                ?? standard.paceAlertsEnabled,
            targetPaceSecondsPerKm: number("targetPaceSecondsPerKm", fallback: standard.targetPaceSecondsPerKm),
            paceToleranceSecondsPerKm: number("paceToleranceSecondsPerKm", fallback: standard.paceToleranceSecondsPerKm)
        )
    }

    private func persistSettings() {
        defaults.set(settings.distanceIntervalMeters, forKey: Self.settingsPrefix + "distanceIntervalMeters")
        defaults.set(settings.volume, forKey: Self.settingsPrefix + "volume")
        defaults.set(settings.voiceStyle.rawValue, forKey: Self.settingsPrefix + "voiceStyle")
        defaults.set(settings.paceAlertsEnabled, forKey: Self.settingsPrefix + "paceAlertsEnabled")
        defaults.set(settings.targetPaceSecondsPerKm, forKey: Self.settingsPrefix + "targetPaceSecondsPerKm")
        defaults.set(settings.paceToleranceSecondsPerKm, forKey: Self.settingsPrefix + "paceToleranceSecondsPerKm")
    }
}
