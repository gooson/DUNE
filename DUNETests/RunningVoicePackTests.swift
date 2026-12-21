import AVFoundation
import Foundation
import Testing
@testable import DUNE

@Suite("iPhone running voice resources")
@MainActor
struct RunningVoicePackTests {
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
