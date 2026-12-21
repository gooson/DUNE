import Foundation

/// The approved workout and equipment icon collection.
///
/// Definitions are keyed by stable library IDs, activity raw values, or equipment raw values.
/// Never persist an icon name as a replacement for those identifiers.
enum WorkoutSymbolCatalog {
    /// Resolves an actual exercise first, with a safe activity/equipment fallback for custom and historical records.
    static func exercise(
        id: String?,
        equipment: String?,
        activity: WorkoutActivityType? = nil
    ) -> WorkoutSymbol {
        if let id, let symbol = exerciseSymbols[id] {
            return symbol
        }
        if let id, let symbol = activitySymbols[id] {
            return symbol
        }
        let equipmentSymbol = equipment.flatMap { equipmentSymbols[$0] }
        let isGenericEquipment = equipment == "bodyweight" || equipment == "machine" || equipment == "other"
        if let activity,
           equipmentSymbol == nil || isGenericEquipment,
           activity != .traditionalStrengthTraining,
           activity != .functionalStrengthTraining,
           activity != .other {
            return self.activity(activity)
        }
        if let equipment {
            return self.equipment(equipment)
        }
        return activity.map { self.activity($0) } ?? .system("figure.strengthtraining.traditional")
    }

    /// Accessories are stored as generic equipment in some library entries. The exercise ID
    /// identifies the actual accessory without changing the persisted equipment enum.
    static func equipment(_ rawValue: String?, exerciseID: String? = nil) -> WorkoutSymbol {
        if rawValue == "other", let exerciseID, let accessory = accessoriesByExercise[exerciseID],
           let symbol = equipmentSymbols[accessory] {
            return symbol
        }
        guard let rawValue else { return .system("figure.strengthtraining.traditional") }
        return equipmentSymbols[rawValue] ?? .system("figure.strengthtraining.traditional")
    }

    static func activity(_ activity: WorkoutActivityType) -> WorkoutSymbol {
        activitySymbols[activity.rawValue] ?? .system("figure.stand")
    }

    private static let accessoriesByExercise: [String: String] = [
        "ab-wheel-rollout": "abWheel",
        "battle-ropes": "battleRopes",
        "box-jump": "box",
        "foam-rolling": "foamRoller",
        "sled-push": "sled"
    ]

    static let exerciseSymbols: [String: WorkoutSymbol] = [
        "barbell-bench-press": .custom("flat"),
        "incline-barbell-bench-press": .custom("incline"),
        "decline-barbell-bench-press": .custom("decline"),
        "dumbbell-bench-press": .custom("db-bench"),
        "dumbbell-fly": .custom("db-fly"),
        "cable-crossover": .custom("crossover"),
        "chest-press-machine": .custom("chest-press"),
        "pec-deck": .custom("pec-deck"),
        "push-up": .custom("pushup"),
        "dip-chest": .custom("chest-dip"),
        "conventional-deadlift": .custom("deadlift"),
        "sumo-deadlift": .custom("sumo"),
        "barbell-row": .custom("row"),
        "pull-up": .custom("pullup"),
        "chin-up": .custom("pullup"),
        "lat-pulldown": .system("lat.pulldown.machine", fallback: "lat-pulldown"),
        "seated-cable-row": .custom("seated-row"),
        "dumbbell-row": .custom("db-row"),
        "t-bar-row": .system("anchored.barbell", fallback: "t-bar"),
        "face-pull": .custom("face-pull"),
        "overhead-press": .custom("press"),
        "dumbbell-shoulder-press": .custom("db-press"),
        "lateral-raise": .custom("lateral"),
        "front-raise": .custom("front-raise"),
        "rear-delt-fly": .custom("rear-fly"),
        "arnold-press": .custom("db-press"),
        "upright-row": .custom("upright"),
        "shoulder-press-machine": .custom("shoulder-press"),
        "barbell-curl": .custom("bar-curl"),
        "dumbbell-curl": .custom("curl"),
        "hammer-curl": .custom("curl"),
        "preacher-curl": .custom("preacher"),
        "cable-curl": .custom("cable-curl"),
        "tricep-pushdown": .custom("pushdown"),
        "skull-crusher": .custom("skull"),
        "overhead-tricep-extension": .custom("overhead-extension"),
        "dip-triceps": .custom("dip"),
        "close-grip-bench-press": .custom("flat"),
        "barbell-squat": .custom("squat"),
        "front-squat": .custom("front-squat"),
        "goblet-squat": .custom("goblet"),
        "leg-press": .custom("leg-press"),
        "leg-extension": .custom("leg-extension"),
        "leg-curl": .custom("lying-curl"),
        "romanian-deadlift": .custom("rdl"),
        "walking-lunge": .system("figure.strengthtraining.functional"),
        "bulgarian-split-squat": .custom("split-squat"),
        "hip-thrust": .custom("thrust"),
        "calf-raise": .custom("calf"),
        "hack-squat": .custom("hack-squat"),
        "step-up": .system("figure.step.training"),
        "good-morning": .custom("good-morning"),
        "plank": .custom("plank"),
        "crunch": .custom("crunch"),
        "hanging-leg-raise": .custom("leg-raise"),
        "russian-twist": .custom("twist"),
        "ab-wheel-rollout": .custom("ab-wheel"),
        "cable-crunch": .custom("cable-crunch"),
        "mountain-climber": .custom("climber"),
        "dead-bug": .custom("dead-bug"),
        "barbell-shrug": .system("figure.strengthtraining.traditional"),
        "wrist-curl": .custom("wrist"),
        "clean-and-press": .custom("press"),
        "power-clean": .custom("clean"),
        "thruster": .custom("thruster"),
        "kettlebell-swing": .custom("swing"),
        "turkish-get-up": .custom("getup"),
        "running": .system("figure.run"),
        "walking": .system("figure.walk"),
        "cycling": .system("figure.outdoor.cycle"),
        "swimming": .system("figure.pool.swim"),
        "rowing-machine": .system("figure.indoor.rowing"),
        "elliptical": .system("figure.elliptical"),
        "stair-climber": .system("figure.stair.stepper"),
        "hiking": .system("figure.hiking"),
        "jump-rope": .system("figure.jumprope"),
        "stationary-bike": .system("figure.indoor.cycle"),
        "burpee": .custom("burpee"),
        "box-jump": .system("figure.cross.training"),
        "battle-ropes": .custom("battle-ropes"),
        "tabata": .system("figure.highintensity.intervaltraining"),
        "sled-push": .custom("sled"),
        "yoga": .system("figure.yoga"),
        "pilates": .system("figure.pilates"),
        "stretching": .system("figure.cooldown"),
        "foam-rolling": .system("figure.rolling"),
        "mobility-work": .system("figure.flexibility"),
        "band-pull-apart": .custom("band-spread"),
        "band-squat": .custom("band-squat"),
        "inverted-row": .custom("inverted"),
        "pike-push-up": .custom("pike"),
        "bodyweight-squat": .custom("air-squat"),
        "single-leg-deadlift": .custom("single-rdl"),
        "cable-lateral-raise": .custom("cable-lateral"),
        "concentration-curl": .custom("concentration"),
        "tricep-kickback": .custom("kickback"),
        "incline-dumbbell-curl": .custom("incline-curl"),
        "reverse-fly": .custom("rear-fly"),
        "lat-pullover": .custom("pullover"),
        "hip-abduction-machine": .custom("abduct"),
        "hip-adduction-machine": .custom("adduct"),
        "glute-bridge": .custom("bridge"),
        "farmers-walk": .custom("carry"),
        "ezbar-preacher-curl": .custom("preacher"),
        "ezbar-skull-crusher": .custom("skull"),
        "trap-bar-deadlift": .custom("trap-bar"),
        "trap-bar-carry": .custom("carry"),
        "smith-machine-squat": .custom("smith"),
        "smith-machine-incline-press": .custom("incline"),
        "narrow-stance-leg-press": .custom("leg-press"),
        "reverse-hack-squat-machine": .custom("reverse-hack"),
        "hack-squat-calf-raise": .custom("calf"),
        "incline-chest-press-machine": .custom("incline-machine"),
        "neutral-grip-chest-press-machine": .custom("chest-press"),
        "seated-shoulder-press-machine": .custom("shoulder-press"),
        "neutral-lat-pulldown-machine": .system("lat.pulldown.machine", fallback: "lat-pulldown"),
        "close-grip-lat-pulldown-machine": .system("lat.pulldown.machine", fallback: "lat-pulldown"),
        "tempo-leg-extension-machine": .custom("leg-extension"),
        "seated-leg-curl-machine": .custom("seated-curl"),
        "reverse-pec-deck-machine": .custom("reverse-deck"),
        "pec-deck-isometric-hold": .custom("pec-deck"),
        "cable-machine-woodchop": .custom("chop"),
        "cable-machine-pull-through": .custom("pullthrough"),
        "hanging-knee-raise-bar": .custom("knee-raise"),
        "pull-up-bar-isometric-hold": .custom("pullup"),
        "dip-station-knee-raise": .custom("dip-knees"),
        "dip-station-support-hold": .custom("support"),
        "trx-row": .custom("trx-row"),
        "trx-chest-press": .custom("trx-press"),
        "medicine-ball-slam": .custom("slam"),
        "medicine-ball-russian-twist": .custom("twist"),
        "stability-ball-crunch": .custom("ball-crunch"),
        "stability-ball-hamstring-curl": .custom("ball-curl")
    ]

    static let equipmentSymbols: [String: WorkoutSymbol] = [
        "barbell": .system("barbell", fallback: "barbell"),
        "dumbbell": .system("dumbbell"),
        "kettlebell": .system("kettlebell", fallback: "kettlebell"),
        "ezBar": .system("curl.bar", fallback: "ez-bar"),
        "trapBar": .custom("trap-bar"),
        "smithMachine": .custom("smith"),
        "legPressMachine": .custom("leg-press"),
        "hackSquatMachine": .custom("hack-squat"),
        "chestPressMachine": .custom("chest-press"),
        "shoulderPressMachine": .custom("shoulder-press"),
        "latPulldownMachine": .system("lat.pulldown.machine", fallback: "lat-pulldown"),
        "legExtensionMachine": .custom("leg-extension"),
        "legCurlMachine": .custom("lying-curl"),
        "pecDeckMachine": .custom("pec-deck"),
        "cableMachine": .system("cable.pulley.machine", fallback: "cable-stack"),
        "machine": .custom("machine"),
        "cable": .system("cable.pulley.machine", fallback: "cable-stack"),
        "bodyweight": .system("figure.arms.open"),
        "pullUpBar": .system("pullup.bar", fallback: "pullup-bar"),
        "dipStation": .custom("dip-station"),
        "band": .system("resistance.band", fallback: "band"),
        "trx": .system("suspension.trainer", fallback: "trx"),
        "medicineBall": .custom("medicine-ball"),
        "stabilityBall": .custom("stability-ball"),
        "other": .system("ellipsis.circle"),
        "foamRoller": .custom("foam-roller"),
        "abWheel": .custom("ab-wheel"),
        "battleRopes": .custom("battle-ropes"),
        "box": .system("plyometric.box", fallback: "box"),
        "sled": .custom("sled")
    ]

    static let activitySymbols: [String: WorkoutSymbol] = [
        "running": .system("figure.run"),
        "walking": .system("figure.walk"),
        "cycling": .system("figure.outdoor.cycle"),
        "swimming": .system("figure.pool.swim"),
        "hiking": .system("figure.hiking"),
        "yoga": .system("figure.yoga"),
        "traditionalStrengthTraining": .system("figure.strengthtraining.traditional"),
        "functionalStrengthTraining": .system("figure.strengthtraining.functional"),
        "highIntensityIntervalTraining": .system("figure.highintensity.intervaltraining"),
        "elliptical": .system("figure.elliptical"),
        "rowing": .system("figure.indoor.rowing"),
        "coreTraining": .system("figure.core.training"),
        "flexibility": .system("figure.flexibility"),
        "socialDance": .system("figure.socialdance"),
        "cardioDance": .system("figure.dance"),
        "pilates": .system("figure.pilates"),
        "boxing": .system("figure.boxing"),
        "martialArts": .system("figure.martial.arts"),
        "wrestling": .system("figure.wrestling"),
        "kickboxing": .system("figure.kickboxing"),
        "fencing": .system("figure.fencing"),
        "basketball": .system("figure.basketball"),
        "soccer": .system("figure.soccer"),
        "tennis": .system("figure.tennis"),
        "badminton": .system("figure.badminton"),
        "tableTennis": .system("figure.table.tennis"),
        "volleyball": .system("figure.volleyball"),
        "baseball": .system("figure.baseball"),
        "softball": .system("figure.softball"),
        "americanFootball": .system("figure.american.football"),
        "rugby": .system("figure.rugby"),
        "hockey": .system("figure.hockey"),
        "lacrosse": .system("figure.lacrosse"),
        "cricket": .system("figure.cricket"),
        "handball": .system("figure.handball"),
        "racquetball": .system("figure.racquetball"),
        "squash": .system("figure.squash"),
        "pickleball": .system("figure.pickleball"),
        "bowling": .system("figure.bowling"),
        "golf": .system("figure.golf"),
        "discSports": .system("figure.disc.sports"),
        "australianFootball": .system("figure.australian.football"),
        "gymnastics": .system("figure.gymnastics"),
        "paddleSports": .system("oar.2.crossed"),
        "surfingSports": .system("figure.surfing"),
        "waterFitness": .system("figure.water.fitness"),
        "waterPolo": .system("figure.waterpolo"),
        "waterSports": .system("water.waves"),
        "sailing": .system("figure.sailing"),
        "downhillSkiing": .system("figure.skiing.downhill"),
        "snowboarding": .system("figure.snowboarding"),
        "crossCountrySkiing": .system("figure.skiing.crosscountry"),
        "snowSports": .system("snowflake"),
        "skating": .system("figure.skating"),
        "climbing": .system("figure.climbing"),
        "mountaineering": .system("mountain.2"),
        "equestrianSports": .system("figure.equestrian.sports"),
        "fishing": .system("figure.fishing"),
        "hunting": .system("figure.hunting"),
        "archery": .system("figure.archery"),
        "trackAndField": .system("figure.track.and.field"),
        "curling": .system("figure.curling"),
        "jumpRope": .system("figure.jumprope"),
        "stairClimbing": .system("figure.stair.stepper"),
        "stairStepper": .system("figure.stairs"),
        "stepTraining": .system("figure.step.training"),
        "mixedCardio": .system("figure.mixed.cardio"),
        "crossTraining": .system("figure.cross.training"),
        "handCycling": .system("figure.hand.cycling"),
        "taiChi": .system("figure.taichi"),
        "mindAndBody": .system("figure.mind.and.body"),
        "barre": .system("figure.barre"),
        "cooldown": .system("figure.cooldown"),
        "preparationAndRecovery": .system("figure.cooldown"),
        "swimBikeRun": .custom("sport-triathlon"),
        "transition": .system("arrow.triangle.2.circlepath"),
        "fitnessGaming": .system("gamecontroller.fill"),
        "play": .system("figure.play"),
        "underwaterDiving": .custom("sport-diving"),
        "wheelchairRunPace": .system("figure.roll.runningpace"),
        "wheelchairWalkPace": .system("figure.roll"),
        "other": .system("figure.stand")
    ]

}

extension ExerciseDefinition {
    var workoutSymbol: WorkoutSymbol {
        WorkoutSymbolCatalog.exercise(id: id, equipment: equipment.rawValue, activity: resolvedActivityType)
    }
}
