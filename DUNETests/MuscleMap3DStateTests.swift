import Foundation
import Testing
import simd
@testable import DUNE

@Suite("MuscleMap3DState volume scale mapping")
struct MuscleMap3DStateTests {

    @Test("volumeScale returns identity for .none")
    func volumeScaleNone() {
        let scale = MuscleMap3DState.volumeScale(for: .none)
        #expect(scale == SIMD3<Float>(1.0, 1.0, 1.0))
    }

    @Test("volumeScale returns light expansion")
    func volumeScaleLight() {
        let scale = MuscleMap3DState.volumeScale(for: .light)
        #expect(scale == SIMD3<Float>(1.02, 1.01, 1.02))
    }

    @Test("volumeScale returns moderate expansion")
    func volumeScaleModerate() {
        let scale = MuscleMap3DState.volumeScale(for: .moderate)
        #expect(scale == SIMD3<Float>(1.05, 1.02, 1.05))
    }

    @Test("volumeScale returns high expansion")
    func volumeScaleHigh() {
        let scale = MuscleMap3DState.volumeScale(for: .high)
        #expect(scale == SIMD3<Float>(1.09, 1.03, 1.09))
    }

    @Test("volumeScale returns veryHigh expansion")
    func volumeScaleVeryHigh() {
        let scale = MuscleMap3DState.volumeScale(for: .veryHigh)
        #expect(scale == SIMD3<Float>(1.14, 1.04, 1.14))
    }

    @Test("X/Z expand more than Y for all non-none intensities")
    func xzExpandMoreThanY() {
        for intensity in MuscleMap3DVolumeIntensity.allCases where intensity != .none {
            let scale = MuscleMap3DState.volumeScale(for: intensity)
            #expect(scale.x > scale.y, "X should be greater than Y for \(intensity)")
            #expect(scale.z > scale.y, "Z should be greater than Y for \(intensity)")
            #expect(scale.x == scale.z, "X and Z should be equal for \(intensity)")
        }
    }

    @Test("volumeScale increases monotonically with intensity")
    func monotonicallyIncreasing() {
        let intensities = MuscleMap3DVolumeIntensity.allCases.sorted { $0.rawValue < $1.rawValue }
        for i in 1..<intensities.count {
            let prev = MuscleMap3DState.volumeScale(for: intensities[i - 1])
            let curr = MuscleMap3DState.volumeScale(for: intensities[i])
            #expect(curr.x >= prev.x, "X should increase from \(intensities[i-1]) to \(intensities[i])")
            #expect(curr.y >= prev.y, "Y should increase from \(intensities[i-1]) to \(intensities[i])")
        }
    }

    @Test("selection scale combined with volume scale is multiplicative")
    func selectionTimesVolumeIsMultiplicative() {
        let volumeScale = MuscleMap3DState.volumeScale(for: .high)
        let selectionScale = MuscleMap3DState.selectedScale
        let combined = volumeScale * selectionScale

        #expect(combined.x == volumeScale.x * selectionScale)
        #expect(combined.y == volumeScale.y * selectionScale)
        #expect(combined.z == volumeScale.z * selectionScale)
    }
}

@Suite("MuscleMap3DState Fatigue Intensity")
struct MuscleMap3DStateFatigueIntensityTests {

    private func makeFatigueState(
        muscle: MuscleGroup,
        weeklyVolume: Int = 0,
        recoveryPercent: Double = 1.0,
        lastTrainedDate: Date? = nil
    ) -> MuscleFatigueState {
        MuscleFatigueState(
            muscle: muscle,
            lastTrainedDate: lastTrainedDate,
            hoursSinceLastTrained: lastTrainedDate.map { Date().timeIntervalSince($0) / 3600 },
            weeklyVolume: weeklyVolume,
            recoveryPercent: recoveryPercent,
            compoundScore: nil
        )
    }

    @Test("Default selection prefers highlighted muscle")
    func defaultSelectionPrefersHighlight() {
        let selection = MuscleMap3DState.defaultSelectedMuscle(
            highlighted: .traps,
            fatigueStates: [
                makeFatigueState(muscle: .chest, weeklyVolume: 16),
                makeFatigueState(muscle: .back, weeklyVolume: 8),
            ]
        )

        #expect(selection == .traps)
    }

    @Test("Default selection falls back to the highest weekly volume")
    func defaultSelectionPrefersHighestVolume() {
        let selection = MuscleMap3DState.defaultSelectedMuscle(
            highlighted: nil,
            fatigueStates: [
                makeFatigueState(muscle: .chest, weeklyVolume: 8),
                makeFatigueState(muscle: .quadriceps, weeklyVolume: 18),
                makeFatigueState(muscle: .back, weeklyVolume: 12),
            ]
        )

        #expect(selection == .quadriceps)
    }

    @Test("Display state uses fatigue level in recovery mode")
    func recoveryDisplayState() {
        let fatigueByMuscle = [
            MuscleGroup.chest: makeFatigueState(
                muscle: .chest,
                weeklyVolume: 6,
                recoveryPercent: 0.55,
                lastTrainedDate: Date().addingTimeInterval(-3600 * 8)
            )
        ]

        let state = MuscleMap3DState.displayState(
            for: .chest,
            fatigueByMuscle: fatigueByMuscle,
            mode: .recovery
        )

        #expect(state == .recovery(.moderateFatigue))
    }

    @Test("Display state uses volume intensity in volume mode")
    func volumeDisplayState() {
        let fatigueByMuscle = [
            MuscleGroup.back: makeFatigueState(muscle: .back, weeklyVolume: 14)
        ]

        let state = MuscleMap3DState.displayState(
            for: .back,
            fatigueByMuscle: fatigueByMuscle,
            mode: .volume
        )

        #expect(state == .volume(.high))
    }

    @Test("Anatomy layer keeps a minimal shell for spatial context")
    func anatomyLayerShellOpacity() {
        #expect(
            MuscleMap3DState.effectiveShellOpacity(
                for: .skin,
                configuredShellOpacity: 0.24
            ) == 0.24
        )
        #expect(
            MuscleMap3DState.effectiveShellOpacity(
                for: .muscles,
                configuredShellOpacity: 0.24
            ) == MuscleMap3DState.defaultShellOpacity
        )
        #expect(
            MuscleMap3DState.effectiveShellOpacity(
                for: .focus,
                configuredShellOpacity: 0.24
            ) == MuscleMap3DState.defaultShellOpacity
        )
    }

    @Test("Focus layer dims non-selected muscles")
    func focusLayerMuscleAlpha() {
        #expect(MuscleMap3DState.effectiveMuscleAlpha(for: .skin, isSelected: false) == 1)
        #expect(MuscleMap3DState.effectiveMuscleAlpha(for: .muscles, isSelected: false) == 1)
        #expect(MuscleMap3DState.effectiveMuscleAlpha(for: .focus, isSelected: true) == 1)
        #expect(
            MuscleMap3DState.effectiveMuscleAlpha(for: .focus, isSelected: false)
                == MuscleMap3DState.focusDimmedMuscleAlpha
        )
    }

    @Test("Zoom scale is clamped to viewer bounds")
    func zoomScaleClamped() {
        #expect(MuscleMap3DState.clampedZoomScale(0.2) == MuscleMap3DState.minZoomScale)
        #expect(MuscleMap3DState.clampedZoomScale(6.0) == MuscleMap3DState.maxZoomScale)
    }

    @Test("Yaw normalization keeps angles in 0 to 360 degrees")
    func yawNormalized() {
        #expect(abs(MuscleMap3DState.normalizedYaw(-.pi / 2) - 270) < 0.001)
        #expect(abs(MuscleMap3DState.normalizedYaw(.pi * 3) - 180) < 0.001)
    }

    @Test("Back muscles prefer a rear-facing camera angle")
    func preferredYawForRearMuscles() {
        let chestYaw = MuscleMap3DState.preferredYaw(for: .chest)
        let backYaw = MuscleMap3DState.preferredYaw(for: .back)

        #expect(chestYaw == MuscleMap3DState.defaultYaw)
        #expect(backYaw == .pi)
    }

    @Test("USDZ entity naming covers all muscle groups")
    func usdzEntityNamingCoversAllMuscles() {
        for muscle in MuscleGroup.allCases {
            let entityName = "muscle_\(muscle.rawValue)"
            let parsed = MuscleMap3DState.muscle(from: entityName)
            #expect(parsed == muscle)
        }
    }

    @Test("Muscle entity name parsing rejects non-muscle names")
    func muscleParsingRejectsInvalidNames() {
        #expect(MuscleMap3DState.muscle(from: "body_shell") == nil)
        #expect(MuscleMap3DState.muscle(from: "shell-0") == nil)
        #expect(MuscleMap3DState.muscle(from: "") == nil)
    }

    @Test("USDZ asset exists in bundle")
    func usdzAssetExistsInBundle() {
        let bundle = Bundle(for: MuscleMap3DScene.self)
        let url = bundle.url(forResource: "muscle_body", withExtension: "usdz")
        #expect(url != nil)
    }
}
