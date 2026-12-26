import Foundation

/// Only a short numeric snapshot crosses WatchConnectivity. History stays on the phone.
struct NextSetRequest: Codable, Equatable, Sendable {
    static let messageKey = "nextSetCoach"
    let id: UUID
    let exerciseID: String
    let setNumber: Int
    let current: SetResult
    let earlier: SetResult?
    let plan: Target
    let incrementKg: Double
    // Phone editing state is absent in Watch requests. A planned rep count alone
    // cannot detect edits to the performed-reps field or a replaced set.
    var targetSetID: UUID? = nil
    var enteredReps: Int? = nil

    struct Target: Codable, Equatable, Sendable {
        let kg: Double
        let reps: Int

        var isValid: Bool {
            kg.isFinite && (0...500).contains(kg) && (1...1000).contains(reps)
        }
    }

    struct SetResult: Codable, Equatable, Sendable {
        let actual: Target
        let plannedReps: Int?
        let rpe: Double?
        let estimated: Bool

        init(_ input: ProgressionSetInput) {
            actual = Target(kg: input.weight ?? 0, reps: input.reps ?? 0)
            plannedReps = input.plannedReps
            rpe = input.rpe.flatMap(RPELevel.validate)
            estimated = input.rpeSourceRaw != "user"
        }

        var isValid: Bool {
            actual.isValid && (plannedReps.map { (1...1000).contains($0) } ?? true)
                && (rpe.map { RPELevel.validate($0) == $0 } ?? true)
        }
    }

    var isValid: Bool {
        !exerciseID.isEmpty && exerciseID.utf8.count <= 256 && (1...1000).contains(setNumber)
            && current.isValid && earlier?.isValid != false && plan.isValid
            && (enteredReps.map { (1...1000).contains($0) } ?? true)
            && incrementKg.isFinite && incrementKg > 0 && incrementKg <= 5
    }

    var missed: Bool { current.actual.reps < (current.plannedReps ?? plan.reps) }
    var hard: Bool { !current.estimated && (current.rpe ?? 0) >= 9 }

    var fallback: Target {
        guard current.actual.kg > 0, let suggestion = WorkoutProgressionService().nextSet(
            after: ProgressionSetInput(
                weight: current.actual.kg, reps: current.actual.reps, plannedReps: current.plannedReps,
                rpe: current.rpe, rpeSourceRaw: current.estimated ? "estimated" : "user",
                setType: .working, isCompleted: true
            ), incrementKg: incrementKg
        ) else { return plan }
        return Target(kg: min(plan.kg, suggestion.weight), reps: plan.reps)
    }

    func reason(for reply: NextSetReply?) -> String {
        if let previous = reply?.previous {
            let difference = current.actual.reps - previous.actual.reps
            if difference < 0 {
                return String(localized: "\(-difference) fewer reps at the same load.")
            }
            if let old = previous.rpe, let new = current.rpe, !current.estimated, !previous.estimated, new > old {
                return String(localized: "RPE rose from \(RPELevel.format(old)) to \(RPELevel.format(new)).")
            }
        }
        if hard, let rpe = current.rpe {
            return String(localized: "High effort in the last set (RPE \(RPELevel.format(rpe))).")
        }
        if missed {
            let shortfall = (current.plannedReps ?? plan.reps) - current.actual.reps
            return String(localized: "\(shortfall) reps short of the target.")
        }
        if (reply?.target ?? fallback).kg < plan.kg && current.actual.kg < plan.kg {
            return String(localized: "The last set was lighter than planned.")
        }
        if current.rpe == nil || current.estimated { return String(localized: "RPE is unconfirmed.") }
        return String(localized: "Target reached at a manageable effort.")
    }

    /// The model chooses among legal targets. It cannot invent a load, increase it,
    /// or treat an estimated RPE as confirmation of high effort.
    var options: [Target] {
        guard isValid else { return [] }
        let actual = current.actual
        let base = Target(kg: min(plan.kg, actual.kg), reps: min(plan.reps, current.plannedReps ?? plan.reps))
        let fewer = Target(kg: base.kg, reps: min(base.reps, actual.reps))
        guard hard || missed else { return [base] }
        var result: [Target] = []
        if fewer != base { result.append(fewer) }
        if base.kg > 0 {
            let step = incrementKg >= 2.5 ? 2.5 : 1.0
            let lighter = floor((base.kg - step + 1e-9) / step) * step
            if lighter >= base.kg * 0.9 && lighter < base.kg {
                result.append(Target(kg: lighter, reps: base.reps))
                if hard && fewer != base { result.append(Target(kg: lighter, reps: fewer.reps)) }
            }
        }
        // The user can always keep the plan. When adjustment is possible, the model
        // must recommend a change instead of repeating a missed, high-effort target.
        return result.isEmpty ? [base] : result
    }

    func accepts(_ reply: NextSetReply) -> Bool {
        reply.id == id && options.contains(reply.target)
            && reply.previous?.isValid != false
            && (reply.previous == nil || reply.previous?.actual.kg == current.actual.kg)
    }
}

struct NextSetReply: Codable, Equatable, Sendable {
    let id: UUID
    let target: NextSetRequest.Target
    let previous: NextSetRequest.SetResult?
}
