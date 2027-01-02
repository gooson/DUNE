import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("Workout symbol catalog")
struct WorkoutSymbolCatalogTests {
    @Test("Every bundled exercise, HealthKit type, and equipment has a mapping")
    func completeCatalog() throws {
        let url = try #require(Bundle.main.url(forResource: "exercises", withExtension: "json"))
        let exercises = try JSONDecoder().decode([ExerciseDefinition].self, from: Data(contentsOf: url))
        #expect(Set(exercises.map(\.id)) == Set(WorkoutSymbolCatalog.exerciseSymbols.keys))
        #expect(Set(WorkoutActivityType.allCases.map(\.rawValue)) == Set(WorkoutSymbolCatalog.activitySymbols.keys))

        let accessories: Set<String> = ["foamRoller", "abWheel", "battleRopes", "box", "sled"]
        #expect(Set(Equipment.allCases.map(\.rawValue)).union(accessories) == Set(WorkoutSymbolCatalog.equipmentSymbols.keys))
    }

    @Test("Approved motions and existing system symbols stay distinct")
    func approvedMotions() {
        #expect(WorkoutSymbolCatalog.exercise(id: "barbell-bench-press", equipment: "barbell") == .custom("flat"))
        #expect(WorkoutSymbolCatalog.exercise(id: "barbell-squat", equipment: "barbell") == .custom("squat"))
        #expect(WorkoutSymbolCatalog.exercise(id: "conventional-deadlift", equipment: "barbell") == .custom("deadlift"))
        #expect(WorkoutSymbolCatalog.exercise(id: "running", equipment: "bodyweight") == .system("figure.run"))
        #expect(WorkoutSymbolCatalog.exercise(id: "foam-rolling", equipment: "other") == .system("figure.rolling"))
        #expect(WorkoutActivityType.swimBikeRun.workoutSymbol == .custom("sport-triathlon"))
        #expect(WorkoutActivityType.underwaterDiving.workoutSymbol == .custom("sport-diving"))
    }

    @Test("Unknown and historical records use safe fallbacks")
    func fallbackForUnknownExercises() {
        #expect(WorkoutSymbolCatalog.exercise(id: "custom-123", equipment: "dumbbell") == .system("dumbbell"))
        #expect(WorkoutSymbolCatalog.exercise(id: "custom-row", equipment: "dumbbell", activity: .rowing) == .system("dumbbell"))
        #expect(WorkoutSymbolCatalog.exercise(id: "legacy-cardio", equipment: "treadmill", activity: .running) == .system("figure.run"))
        #expect(WorkoutSymbolCatalog.exercise(id: nil, equipment: "machine", activity: .cycling) == .system("figure.outdoor.cycle"))
        #expect(WorkoutSymbolCatalog.exercise(id: nil, equipment: nil, activity: .swimBikeRun) == .custom("sport-triathlon"))
        #expect(WorkoutSymbolCatalog.exercise(id: "underwaterDiving", equipment: nil) == .custom("sport-diving"))
        #expect(WorkoutSymbolCatalog.exercise(id: nil, equipment: nil) == .system("figure.strengthtraining.traditional"))
        #expect(WorkoutSymbolCatalog.equipment(nil) == .system("figure.strengthtraining.traditional"))
        #expect(WorkoutSymbolCatalog.equipment("unknown") == .system("figure.strengthtraining.traditional"))
        #expect(WorkoutSymbolCatalog.equipment("other") == .system("ellipsis.circle"))
        #expect(WorkoutSymbolCatalog.equipment("other", exerciseID: "foam-rolling") == .custom("foam-roller"))
    }

    @Test("27.3 SF Symbols have explicit older-OS template alternatives")
    func availabilityFallbacks() {
        let all = Array(WorkoutSymbolCatalog.exerciseSymbols.values) + Array(WorkoutSymbolCatalog.equipmentSymbols.values)
        let newerSymbols = all.filter { $0.fallback != nil }
        #expect(newerSymbols.count == 15)
        #expect(WorkoutSymbolCatalog.exerciseSymbols["front-lat-pulldown-machine"] ==
                .system("lat.pulldown.machine", fallback: "lat-pulldown"))
        for symbol in newerSymbols {
            #expect(symbol.resolved(supportsNewSymbols: true) == symbol.primary)
            #expect(symbol.resolved(supportsNewSymbols: false) == symbol.fallback)
        }
        #expect(WorkoutSymbolCatalog.equipment("barbell").resolved(supportsNewSymbols: true) == .system("barbell"))
        #expect(WorkoutSymbolCatalog.equipment("barbell").resolved(supportsNewSymbols: false) == .asset("barbell"))
    }

    @Test("Every system symbol and custom artwork resolves in the real app asset bundle")
    func allImagesResolve() {
        let definitions = Array(WorkoutSymbolCatalog.exerciseSymbols.values)
            + Array(WorkoutSymbolCatalog.equipmentSymbols.values)
            + Array(WorkoutSymbolCatalog.activitySymbols.values)
        for definition in definitions {
            assertImage(definition.resolved(supportsNewSymbols: false))
            if #available(iOS 27.3, *) {
                assertImage(definition.resolved(supportsNewSymbols: true))
            }
        }
        for type in WorkoutActivityType.allCases {
            #expect(UIImage(systemName: type.iconName) != nil, "Missing system-only fallback for \(type.rawValue)")
        }
    }

    private func assertImage(_ source: WorkoutSymbol.Source) {
        switch source {
        case .system(let name):
            #expect(UIImage(systemName: name) != nil, "Missing SF Symbol \(name)")
        case .asset(let name):
            #expect(UIImage(named: "WorkoutSymbols/\(name)") != nil, "Missing asset \(name)")
        }
    }
}
