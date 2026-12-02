import Foundation
import HealthKit
import SwiftData
import Testing
@testable import DUNEWatch

@Suite("Watch machine level history", .serialized)
@MainActor
struct WorkoutManagerMachineLevelTests {
    @Test("A new stair climber workout recalls the last recorded level across days")
    func recallsSavedStairClimberLevel() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try ModelContainer(
            for: ExerciseRecord.self, WorkoutSet.self,
            configurations: ModelConfiguration(url: directory.appending(path: "workouts.store"), cloudKitDatabase: .none)
        )
        let writer = ModelContext(container)
        let yesterday = Date.now.addingTimeInterval(-86_400)
        let watchID = WorkoutActivityType.stairClimbing.rawValue
        let stairName = WorkoutActivityType.stairClimbing.typeName
        let peak = try #require(CardioMachineLevelChange(elapsedSeconds: 0, level: 14))
        let last = try #require(CardioMachineLevelChange(elapsedSeconds: 60, level: 8))

        func recalledLevel() throws -> Int? {
            try WorkoutPreviewView.lastStairClimberLevel(in: ModelContext(container))
        }
        #expect(try recalledLevel() == nil)
        let libraryRecord = ExerciseRecord(date: yesterday.addingTimeInterval(-86_400), exerciseType: "stair-climber",
                                          cardioMachineLevelChanges: [peak], exerciseDefinitionID: "stair-climber")
        writer.insert(libraryRecord)
        try writer.save()
        #expect(try recalledLevel() == 14)

        writer.insert(ExerciseRecord(date: yesterday, exerciseType: stairName, cardioMachineLevelAverage: 11,
                                     cardioMachineLevelMax: 14, cardioMachineLevelChanges: [peak, last],
                                     exerciseDefinitionID: watchID))
        // Summary-only records have no known final level. Stair Stepper is a separate activity.
        writer.insert(ExerciseRecord(exerciseType: stairName, cardioMachineLevelMax: 18, exerciseDefinitionID: watchID))
        writer.insert(ExerciseRecord(exerciseType: stairName, cardioMachineLevelChanges: [peak],
                                     exerciseDefinitionID: WorkoutActivityType.stairStepper.rawValue))
        // An unreadable page of newer blobs must not hide the latest valid level.
        for seconds in 1...9 {
            let incomplete = ExerciseRecord(date: yesterday.addingTimeInterval(Double(seconds)),
                                            exerciseType: stairName, exerciseDefinitionID: watchID)
            incomplete.cardioMachineLevelChangesData = Data("invalid".utf8)
            writer.insert(incomplete)
        }
        try writer.save()
        #expect(try recalledLevel() == 8)

        writer.insert(ExerciseRecord(exerciseType: stairName, cardioMachineLevelChanges: [peak]))
        try writer.save()
        #expect(try recalledLevel() == 14)
    }

    @Test("Machine cardio classified as walking keeps its level history")
    func walkingMachineWorkoutKeepsItsLevelHistory() async throws {
        let manager = WorkoutManager.shared
        manager.reset()
        defer { manager.reset() }

        try await manager.startCardioSession(
            activityType: .walking, isOutdoor: false, secondaryUnit: .floors,
            initialLevel: 5, initialIncline: 10
        )
        manager.setTreadmillIncline(15)

        #expect(manager.treadmillIncline == nil)
        #expect(manager.machineLevelChanges.map(\.level) == [5])
    }

    @Test("Stair climber stores initial and changed levels at active times")
    func stairClimberChanges() async throws {
        let manager = WorkoutManager.shared
        manager.reset()
        defer { manager.reset() }

        try await manager.startCardioSession(
            activityType: .stairClimbing,
            isOutdoor: false,
            secondaryUnit: .floors,
            initialLevel: 5
        )
        manager.adjustMachineLevel(by: 2)
        manager.setMachineLevel(7)
        #expect(manager.machineLevelChanges.map(\.level) == [5, 7])

        manager.pause()
        try? await Task.sleep(for: .milliseconds(100))
        manager.resume()
        manager.pause()
        let pausedTime = manager.activeElapsedTime(at: Date())
        try? await Task.sleep(for: .milliseconds(100))
        manager.setMachineLevel(8)
        #expect(manager.machineLevelChanges.last?.elapsedSeconds == pausedTime)
        #expect(manager.machineLevelChanges.map(\.level) == [5, 7, 8])

        struct RecoverySnapshot: Decodable {
            let machineLevelChanges: [CardioMachineLevelChange]?
            let machineLevelEventCount: Int?
        }
        let data = try #require(UserDefaults.standard.data(forKey: "com.raftel.dailve.workoutRecovery"))
        let historyData = try Data(contentsOf: WorkoutManager.recoveryHistoryURL)
        let recovered = try JSONDecoder().decode(RecoverySnapshot.self, from: data)
        #expect(recovered.machineLevelChanges == nil)
        #expect(recovered.machineLevelEventCount == 3)
        #expect(historyData.split(separator: 0x0A).count == 3)

        // Recreate the manager's transient state, then restore the saved paused workout.
        manager.reset()
        try await manager.startCardioSession(
            activityType: .stairClimbing,
            isOutdoor: false,
            secondaryUnit: .floors,
            initialLevel: 1
        )
        UserDefaults.standard.set(data, forKey: "com.raftel.dailve.workoutRecovery")
        try historyData.write(to: WorkoutManager.recoveryHistoryURL, options: .atomic)
        manager.restoreRecoveredSessionState(.paused, at: Date())
        #expect(manager.isPaused)
        #expect(manager.machineLevelChanges.map(\.level) == [5, 7, 8])

        try? await Task.sleep(for: .milliseconds(100))
        let handle = try FileHandle(forWritingTo: WorkoutManager.recoveryHistoryURL)
        _ = try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"incomplete\"".utf8))
        try handle.close()
        manager.setMachineLevel(9)
        let recoveredTime = try #require(manager.machineLevelChanges.last?.elapsedSeconds)
        #expect(abs(recoveredTime - pausedTime) < 0.2)
        #expect(manager.machineLevelChanges.map(\.level) == [5, 7, 8, 9])
        let compactState = try #require(UserDefaults.standard.data(forKey: "com.raftel.dailve.workoutRecovery"))
        #expect(compactState.count < 64_000)
        #expect(try JSONDecoder().decode(RecoverySnapshot.self, from: compactState).machineLevelEventCount == 4)
        let historyLines = try Data(contentsOf: WorkoutManager.recoveryHistoryURL).split(separator: 0x0A)
        #expect(historyLines.count == 4)
        #expect(historyLines.allSatisfy { (try? JSONSerialization.jsonObject(with: Data($0))) != nil })

        // If the last disk append fails, the newer snapshot still owns the current level.
        manager.reset()
        try await manager.startCardioSession(
            activityType: .stairClimbing,
            isOutdoor: false,
            secondaryUnit: .floors,
            initialLevel: 1
        )
        UserDefaults.standard.set(compactState, forKey: "com.raftel.dailve.workoutRecovery")
        try historyData.write(to: WorkoutManager.recoveryHistoryURL, options: .atomic)
        manager.restoreRecoveredSessionState(.paused, at: Date())
        #expect(manager.currentMachineLevel == 9)
    }
}
