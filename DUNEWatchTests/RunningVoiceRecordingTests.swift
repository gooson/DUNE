import AVFoundation
import Foundation
import Testing
@testable import DUNEWatch

@Suite("Korean running recordings")
struct RunningVoiceRecordingTests {
    @Test("Style order and default are stable")
    func styles() {
        #expect(RunningVoiceStyle.allCases.map(\.rawValue) == ["M1", "M5", "F1", "F5"])
        #expect(RunningVoiceStyle.defaultStyle == .f5)
    }

    @Test("Simple cues use one clip")
    func simpleCues() {
        let prompts: [(RunningVoicePrompt, String)] = [
            (.started, "started"), (.paused, "paused"), (.resumed, "resumed"),
            (.ended, "ended"), (.tooFast, "too-fast"), (.tooSlow, "too-slow")
        ]
        for (prompt, expected) in prompts {
            #expect(RunningVoiceRecording(style: .f5, prompt: prompt).clipIDs == [expected])
        }
    }

    @Test("Split mapping handles boundaries and pace rules")
    func splits() {
        #expect(RunningVoiceRecording(style: .m1, prompt: .split(
            distanceMeters: 500, durationSeconds: 3_661, paceSecondsPerKm: 305
        )).clipIDs == ["distance-500", "hour-1", "minute-1", "second-1", "pace", "minute-5", "second-5"])
        #expect(RunningVoiceRecording(style: .m1, prompt: .split(
            distanceMeters: 1_000, durationSeconds: 60, paceSecondsPerKm: 300
        )).clipIDs == ["distance-1000", "minute-1"])
        #expect(RunningVoiceRecording(style: .m1, prompt: .split(
            distanceMeters: 2_000, durationSeconds: 86_400, paceSecondsPerKm: 3_600
        )).clipIDs == ["distance-2000", "hour-24", "pace", "hour-1"])
        for distance in [0, 499, 1_500, 2_001] {
            #expect(RunningVoiceRecording(style: .f5, prompt: .split(
                distanceMeters: distance, durationSeconds: 300, paceSecondsPerKm: 300
            )).clipIDs == nil)
        }
        for duration in [0, 86_401] {
            #expect(RunningVoiceRecording(style: .f5, prompt: .split(
                distanceMeters: 500, durationSeconds: duration, paceSecondsPerKm: 300
            )).clipIDs == nil)
        }
        for pace in [0, 3_601] {
            #expect(RunningVoiceRecording(style: .f5, prompt: .split(
                distanceMeters: 1_000, durationSeconds: 300, paceSecondsPerKm: pace
            )).clipIDs == nil)
        }
    }

    @Test("Pack lookup rejects missing and out of range entries")
    func packBounds() {
        let pack = RunningVoicePack(bytes: Data([1, 2, 3]), entries: [
            "valid": .init(offset: 1, length: 2),
            "negative": .init(offset: -1, length: 2),
            "overflow": .init(offset: 2, length: Int.max),
            "empty": .init(offset: 0, length: 0)
        ])
        #expect(pack.data(for: "valid") == Data([2, 3]))
        for id in ["missing", "negative", "overflow", "empty"] {
            #expect(pack.data(for: id) == nil)
        }
    }

    @Test("Every supplied style contains the full clip vocabulary")
    func packCoverage() throws {
        let ids = ["started", "paused", "resumed", "ended", "too-fast", "too-slow",
                   "distance-500", "distance-1000", "distance-2000", "pace"]
            + (1...24).map { "hour-\($0)" }
            + (1...59).map { "minute-\($0)" }
            + (1...59).map { "second-\($0)" }
        for style in RunningVoiceStyle.allCases {
            let pack = try #require(RunningVoicePack(style: style))
            for id in ids {
                #expect(pack.data(for: id) != nil, "\(style.rawValue): \(id)")
            }
            let sample = try #require(pack.data(for: RunningVoiceRecording(
                style: style,
                prompt: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312)
            )))
            #expect(sample.count == 3)
            for data in sample {
                let player = try AVAudioPlayer(data: data)
                #expect(player.duration > 0)
            }
        }
    }

    @Test("Recording survives transfer encoding")
    func codable() throws {
        let original = RunningVoiceRecording(style: .m5, prompt: .split(
            distanceMeters: 2_000, durationSeconds: 615, paceSecondsPerKm: 305
        ))
        let decoded = try JSONDecoder().decode(RunningVoiceRecording.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }
}
