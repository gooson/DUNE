import Foundation

enum RunningVoiceStyle: String, Codable, CaseIterable, Sendable {
    case m1 = "M1"
    case m5 = "M5"
    case f1 = "F1"
    case f5 = "F5"

    static let defaultStyle: Self = .f5
    static let selectionOrder: [Self] = [.f5, .f1, .m1, .m5]

    var displayName: String {
        switch self {
        case .f5: String(localized: "Arin")
        case .f1: String(localized: "Seoha")
        case .m1: String(localized: "Ian")
        case .m5: String(localized: "Taeo")
        }
    }

    var genderName: String {
        switch self {
        case .f1, .f5: String(localized: "Female")
        case .m1, .m5: String(localized: "Male")
        }
    }
}

struct RunningVoicePreference: Codable, Equatable, Sendable {
    let style: RunningVoiceStyle
    let updatedAt: TimeInterval

    static let storageKey = "runningFeedback.voicePreferenceV1"
    static let legacyStyleKey = "runningFeedback.voiceStyle"
    static let messageKey = "runningVoicePreference"
    private static let maximumUpdatedAt = Date.distantFuture.timeIntervalSince1970

    private static func isValid(_ timestamp: TimeInterval) -> Bool {
        timestamp.isFinite && timestamp >= 0 && timestamp < maximumUpdatedAt
    }

    static func decode(_ data: Data?) -> Self? {
        guard let data, data.count <= 512,
              let preference = try? JSONDecoder().decode(Self.self, from: data),
              isValid(preference.updatedAt) else { return nil }
        return preference
    }

    func encoded() -> Data? {
        guard Self.isValid(updatedAt),
              let data = try? JSONEncoder().encode(self), data.count <= 512 else { return nil }
        return data
    }

    static func read(from defaults: UserDefaults = .standard) -> Self? {
        if let stored = decode(defaults.data(forKey: storageKey)) { return stored }
        guard let raw = defaults.string(forKey: legacyStyleKey),
              let style = RunningVoiceStyle(rawValue: raw) else { return nil }
        return Self(style: style, updatedAt: 0)
    }

    @discardableResult
    static func select(_ style: RunningVoiceStyle, in defaults: UserDefaults = .standard,
                       now: Date = .now) -> Self {
        if let current = read(from: defaults), current.style == style {
            persist(current, in: defaults)
            return current
        }
        let wallTime = now.timeIntervalSince1970
        let validWallTime = isValid(wallTime) ? wallTime : 0
        let prior = read(from: defaults)?.updatedAt ?? 0
        let next = isValid(prior.nextUp) ? prior.nextUp : prior
        let selected = Self(style: style, updatedAt: max(validWallTime, next))
        persist(selected, in: defaults)
        return selected
    }

    @discardableResult
    static func apply(_ incoming: Self, in defaults: UserDefaults = .standard) -> Bool {
        guard incoming.encoded() != nil else { return false }
        if let current = read(from: defaults) {
            guard incoming.updatedAt > current.updatedAt
                    || (incoming.updatedAt == current.updatedAt
                        && incoming.style.rawValue > current.style.rawValue) else { return false }
        }
        persist(incoming, in: defaults)
        return true
    }

    private static func persist(_ preference: Self, in defaults: UserDefaults) {
        guard let data = preference.encoded() else { return }
        defaults.set(data, forKey: storageKey)
        defaults.set(preference.style.rawValue, forKey: legacyStyleKey)
    }
}

enum RunningVoicePrompt: Codable, Equatable, Sendable {
    case started, paused, resumed, ended, tooFast, tooSlow
    case split(distanceMeters: Int, durationSeconds: Int, paceSecondsPerKm: Int)
}

struct RunningVoiceRecording: Codable, Equatable, Sendable {
    let style: RunningVoiceStyle
    let prompt: RunningVoicePrompt

    var clipIDs: [String]? {
        switch prompt {
        case .started: return ["started"]
        case .paused: return ["paused"]
        case .resumed: return ["resumed"]
        case .ended: return ["ended"]
        case .tooFast: return ["too-fast"]
        case .tooSlow: return ["too-slow"]
        case let .split(distance, duration, pace):
            guard [500, 1_000, 2_000].contains(distance),
                  (1...86_400).contains(duration), (1...3_600).contains(pace) else { return nil }
            var result = ["distance-\(distance)"]
            result += Self.timeClips(duration)
            if distance != 1_000 {
                result.append("pace")
                result += Self.timeClips(pace)
            }
            return result
        }
    }

    private static func timeClips(_ seconds: Int) -> [String] {
        var result: [String] = []
        let hours = seconds / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60
        if hours > 0 { result.append("hour-\(hours)") }
        if minutes > 0 { result.append("minute-\(minutes)") }
        if remainder > 0 { result.append("second-\(remainder)") }
        return result
    }
}

struct RunningVoicePack {
    struct Entry: Decodable {
        let offset: Int
        let length: Int
    }

    let bytes: Data
    let entries: [String: Entry]

    init?(style: RunningVoiceStyle, bundle: Bundle = .main) {
        guard let binaryURL = bundle.url(forResource: style.rawValue, withExtension: "bin", subdirectory: "RunningVoices"),
              let indexURL = bundle.url(forResource: style.rawValue, withExtension: "json", subdirectory: "RunningVoices"),
              let bytes = try? Data(contentsOf: binaryURL, options: .mappedIfSafe),
              let index = try? Data(contentsOf: indexURL),
              let entries = try? JSONDecoder().decode([String: Entry].self, from: index) else { return nil }
        self.bytes = bytes
        self.entries = entries
    }

    init(bytes: Data, entries: [String: Entry]) {
        self.bytes = bytes
        self.entries = entries
    }

    func data(for clipID: String) -> Data? {
        guard let entry = entries[clipID], entry.offset >= 0, entry.length > 0,
              entry.offset <= bytes.count, entry.length <= bytes.count - entry.offset else { return nil }
        return bytes[entry.offset..<(entry.offset + entry.length)]
    }

    func data(for recording: RunningVoiceRecording) -> [Data]? {
        guard let ids = recording.clipIDs else { return nil }
        let clips = ids.compactMap { data(for: $0) }
        return clips.count == ids.count ? clips : nil
    }
}
