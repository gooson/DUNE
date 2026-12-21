import AVFoundation
import Foundation
import Testing
@testable import DUNE

@Suite("iPhone running voice resources")
@MainActor
struct RunningVoicePackTests {
    @Test("Voice preference uses a bounded validated transport payload")
    func voicePreferenceEncoding() throws {
        let preference = RunningVoicePreference(style: .m5, updatedAt: 42)
        #expect(RunningVoicePreference.decode(preference.encoded()) == preference)
        #expect(RunningVoicePreference.decode(Data(repeating: 0, count: 513)) == nil)
        #expect(RunningVoicePreference.decode(Data("bad".utf8)) == nil)
        #expect(RunningVoicePreference(style: .f5, updatedAt: .infinity).encoded() == nil)
        #expect(RunningVoicePreference(style: .f5, updatedAt: -1).encoded() == nil)
        #expect(RunningVoicePreference(style: .f5, updatedAt: .greatestFiniteMagnitude).encoded() == nil)
        let negative = Data(#"{"style":"F5","updatedAt":-1}"#.utf8)
        #expect(RunningVoicePreference.decode(negative) == nil)
        let giant = Data(#"{"style":"F5","updatedAt":1e308}"#.utf8)
        #expect(RunningVoicePreference.decode(giant) == nil)
    }

    @Test("Legacy voice choice migrates to versioned storage")
    func voicePreferenceMigration() throws {
        let suite = "VoicePreferenceMigration.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("M1", forKey: RunningVoicePreference.legacyStyleKey)
        #expect(RunningVoicePreference.read(from: defaults) == .init(style: .m1, updatedAt: 0))
        let selected = RunningVoicePreference.select(.m1, in: defaults)
        #expect(selected.style == .m1)
        #expect(RunningVoicePreference.decode(defaults.data(forKey: RunningVoicePreference.storageKey)) == selected)
        defaults.set("invalid", forKey: RunningVoicePreference.legacyStyleKey)
        #expect(RunningVoicePreference.read(from: defaults) == selected)
    }

    @Test("Local selection remains monotonic when the clock moves backward")
    func voicePreferenceTimestamp() throws {
        let suite = "VoicePreferenceTimestamp.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = RunningVoicePreference.select(.f5, in: defaults, now: Date(timeIntervalSince1970: 100))
        let unchanged = RunningVoicePreference.select(.f5, in: defaults, now: Date(timeIntervalSince1970: 200))
        let changed = RunningVoicePreference.select(.m1, in: defaults, now: Date(timeIntervalSince1970: 50))
        #expect(first == unchanged)
        #expect(changed.updatedAt > first.updatedAt)
        #expect(defaults.string(forKey: RunningVoicePreference.legacyStyleKey) == "M1")
    }

    @Test("Newest preference wins and equal timestamps converge deterministically")
    func voicePreferenceApply() throws {
        let suite = "VoicePreferenceApply.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(RunningVoicePreference.apply(.init(style: .m1, updatedAt: 10), in: defaults))
        #expect(!RunningVoicePreference.apply(.init(style: .f1, updatedAt: 9), in: defaults))
        #expect(!RunningVoicePreference.apply(.init(style: .m1, updatedAt: 10), in: defaults))
        #expect(RunningVoicePreference.apply(.init(style: .m5, updatedAt: 10), in: defaults))
        #expect(!RunningVoicePreference.apply(.init(style: .f5, updatedAt: 10), in: defaults))
        #expect(RunningVoicePreference.apply(.init(style: .f1, updatedAt: 11), in: defaults))
        #expect(RunningVoicePreference.read(from: defaults) == .init(style: .f1, updatedAt: 11))
        #expect(defaults.string(forKey: RunningVoicePreference.legacyStyleKey) == "F1")
        #expect(!RunningVoicePreference.apply(.init(style: .m5, updatedAt: .nan), in: defaults))
    }

    @Test("All four Watch-selected recordings are bundled and decodable on iPhone")
    func phoneVoicePacks() throws {
        for style in RunningVoiceStyle.allCases {
            let recording = RunningVoiceRecording(
                style: style,
                prompt: .split(distanceMeters: 500, durationSeconds: 156, paceSecondsPerKm: 312)
            )
            let pack = try #require(RunningVoicePack(style: style))
            let clips = try #require(pack.data(for: recording))
            #expect(clips.count == 6)
            var duration: TimeInterval = 0
            for data in clips {
                let player = try AVAudioPlayer(data: data)
                #expect(player.duration > 0)
                duration += player.duration
            }
            #expect(duration < 15)
        }
    }

    @Test("Watch choice and split values survive phone transport")
    func phoneCue() throws {
        let now = Date()
        let recording = RunningVoiceRecording(
            style: .m5,
            prompt: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312)
        )
        let cue = WatchRunningVoiceCue(id: UUID(), text: "일 킬로미터, 오 분 십이 초.", language: "ko-KR",
                                      volume: 0.7, sentAt: now, recording: recording)
        let decoded = try JSONDecoder().decode(WatchRunningVoiceCue.self, from: JSONEncoder().encode(cue))
        #expect(decoded.canPlay(at: now))
        #expect(decoded.recording == recording)
    }
}
