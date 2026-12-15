import Foundation
import SwiftData

/// Use the same current metadata for preview and the actual session, including legacy templates.
func resolvedWatchEntry(_ entry: TemplateEntry, exercise: WatchExerciseInfo?) -> TemplateEntry {
    var resolved = entry
    resolved.inputTypeRaw = TemplateExerciseProfile.normalizedInputTypeRaw(exercise?.inputType ?? entry.inputTypeRaw)
    resolved.cardioSecondaryUnitRaw = exercise?.cardioSecondaryUnit ?? entry.cardioSecondaryUnitRaw
    resolved.equipment = exercise?.equipment ?? entry.equipment
    return resolved
}

/// Resolves the same single-exercise cardio setup for the preview and the home Start button.
struct WatchCardioStartConfiguration {
    let activityType: WorkoutActivityType
    let secondaryUnit: CardioSecondaryUnit?

    var supportsOutdoor: Bool {
        secondaryUnit?.usesDistanceField == true && secondaryUnit?.isIndoorOnly != true
    }

    init?(entries: [TemplateEntry], exercise: WatchExerciseInfo?) {
        guard entries.count == 1, let first = entries.first else { return nil }
        let entry = resolvedWatchEntry(first, exercise: exercise)
        guard let activityType = WorkoutActivityType.resolveCardioActivity(
            from: entry.exerciseDefinitionID,
            name: entry.exerciseName,
            inputTypeRaw: entry.inputTypeRaw
        ) else { return nil }

        self.activityType = activityType
        secondaryUnit = entry.cardioSecondaryUnitRaw.flatMap(CardioSecondaryUnit.init(rawValue:))
            ?? Self.fallbackSecondaryUnit(for: activityType)
    }

    private static func fallbackSecondaryUnit(for activityType: WorkoutActivityType) -> CardioSecondaryUnit? {
        switch activityType {
        case .swimming, .rowing:
            return .meters
        case .stairClimbing, .stairStepper:
            return .floors
        case .jumpRope:
            return .count
        case .elliptical, .stepTraining, .mixedCardio, .crossTraining, .highIntensityIntervalTraining:
            return .timeOnly
        default:
            return activityType.isDistanceBased ? .km : nil
        }
    }
}

func lastWatchStairClimberLevel(in context: ModelContext) throws -> Int? {
    // Watch saves the activity ID; imported library records can carry the exercise definition ID.
    let watchID = WorkoutActivityType.stairClimbing.rawValue
    let libraryID = "stair-climber"
    let definitionIDs: [String?] = [watchID, libraryID]
    let legacyNames = [watchID, libraryID, WorkoutActivityType.stairClimbing.typeName]
    let matchesStairClimber = #Predicate<ExerciseRecord> { record in
        record.cardioMachineLevelChangesData != nil &&
        (definitionIDs.contains(record.exerciseDefinitionID) ||
         (record.exerciseDefinitionID == nil && legacyNames.contains(record.exerciseType)))
    }
    var descriptor = FetchDescriptor(
        predicate: matchesStairClimber,
        sortBy: [SortDescriptor(\.date, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]
    )
    descriptor.includePendingChanges = false
    let pageSize = 8
    descriptor.fetchLimit = pageSize
    while true {
        let records = try context.fetch(descriptor)
        for record in records {
            if let level = record.cardioMachineLevelChanges.last?.level { return level }
        }
        guard records.count == pageSize else { return nil }
        descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + pageSize
    }
}

// MARK: - Shared Exercise Helpers
// Used by CarouselHomeView and QuickStartAllExercisesView.
// Extracted per Correction #37/#167 to prevent drift between copies.

/// Builds subtitle: "3 sets · 10 reps" or "3 sets · 10 reps · 80.0kg"
func exerciseSubtitle(sets: Int, reps: Int, weight: Double?) -> String {
    var parts = String(localized: "\(sets) sets · \(reps) reps")
    if let w = weight, w > 0, w <= 500 {
        parts += " · \(w.formattedWeight)kg"
    }
    return parts
}

func exerciseSubtitle(for exercise: WatchExerciseInfo) -> String {
    let profile = watchExerciseProfile(for: exercise)
    guard profile.showsStrengthDefaultsEditor else {
        return cardioSummary(for: profile)
    }

    let plannedSets = resolvedProcedureSets(for: exercise)
    let defaults = resolvedDefaults(for: exercise)
    return exerciseSubtitle(
        sets: plannedSetCount(for: plannedSets) ?? exercise.defaultSets,
        reps: defaults.reps,
        weight: defaults.weight
    )
}

/// Deduplicates exercises by canonical ID, keeping first occurrence.
func uniqueByCanonical(_ exercises: [WatchExerciseInfo]) -> [WatchExerciseInfo] {
    var seen = Set<String>()
    return exercises.filter { exercise in
        let canonical = RecentExerciseTracker.canonicalExerciseID(exerciseID: exercise.id)
        return seen.insert(canonical).inserted
    }
}

private func resolvedLastUsedTimestamp(
    for exercise: WatchExerciseInfo,
    lastUsedTimestamps: [String: Double]
) -> Double? {
    if let localTimestamp = lastUsedTimestamps[exercise.id] {
        return localTimestamp
    }

    return exercise.lastUsedAt?.timeIntervalSince1970
}

private func resolvedUsageCount(
    for exercise: WatchExerciseInfo,
    usageCounts: [String: Int]
) -> Int {
    usageCounts[exercise.id] ?? exercise.usageCount
}

func recentWatchExercises(
    from exercises: [WatchExerciseInfo],
    limit: Int,
    lastUsedTimestamps: [String: Double] = RecentExerciseTracker.lastUsedTimestamps()
) -> [WatchExerciseInfo] {
    guard limit > 0 else { return [] }

    return Array(
        uniqueByCanonical(
            exercises
                .filter { resolvedLastUsedTimestamp(for: $0, lastUsedTimestamps: lastUsedTimestamps) != nil }
                .sorted {
                    let lhs = resolvedLastUsedTimestamp(for: $0, lastUsedTimestamps: lastUsedTimestamps)
                        ?? Date.distantPast.timeIntervalSince1970
                    let rhs = resolvedLastUsedTimestamp(for: $1, lastUsedTimestamps: lastUsedTimestamps)
                        ?? Date.distantPast.timeIntervalSince1970
                    return lhs > rhs
                }
        )
        .prefix(limit)
    )
}

func preferredWatchExercises(
    from exercises: [WatchExerciseInfo],
    excludingCanonical excludedCanonical: Set<String> = [],
    lastUsedTimestamps: [String: Double] = RecentExerciseTracker.lastUsedTimestamps()
) -> [WatchExerciseInfo] {
    uniqueByCanonical(
        exercises
            .filter { $0.isPreferred }
            .sorted { lhs, rhs in
                let lhsTime = resolvedLastUsedTimestamp(for: lhs, lastUsedTimestamps: lastUsedTimestamps)
                    ?? Date.distantPast.timeIntervalSince1970
                let rhsTime = resolvedLastUsedTimestamp(for: rhs, lastUsedTimestamps: lastUsedTimestamps)
                    ?? Date.distantPast.timeIntervalSince1970
                if lhsTime != rhsTime { return lhsTime > rhsTime }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    )
    .filter { exercise in
        !excludedCanonical.contains(RecentExerciseTracker.canonicalExerciseID(exerciseID: exercise.id))
    }
}

func popularWatchExercises(
    from exercises: [WatchExerciseInfo],
    limit: Int,
    excludingCanonical excludedCanonical: Set<String> = [],
    usageCounts: [String: Int] = RecentExerciseTracker.usageCounts(),
    lastUsedTimestamps: [String: Double] = RecentExerciseTracker.lastUsedTimestamps()
) -> [WatchExerciseInfo] {
    guard limit > 0 else { return [] }

    struct CanonicalStats {
        var count: Int = 0
        var lastUsedAt: Double = Date.distantPast.timeIntervalSince1970
        var representative: WatchExerciseInfo?
        var representativeCount: Int = 0
        var representativeLastUsed: Double = Date.distantPast.timeIntervalSince1970
    }

    var grouped: [String: CanonicalStats] = [:]
    for exercise in exercises {
        let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: exercise.id)
        var stats = grouped[canonicalID] ?? CanonicalStats()
        let count = resolvedUsageCount(for: exercise, usageCounts: usageCounts)
        let timestamp = resolvedLastUsedTimestamp(for: exercise, lastUsedTimestamps: lastUsedTimestamps)
            ?? Date.distantPast.timeIntervalSince1970

        if usageCounts[exercise.id] != nil {
            stats.count += count
        } else {
            stats.count = max(stats.count, count)
        }
        stats.lastUsedAt = max(stats.lastUsedAt, timestamp)

        let shouldReplaceRepresentative: Bool
        if stats.representative == nil {
            shouldReplaceRepresentative = true
        } else if count != stats.representativeCount {
            shouldReplaceRepresentative = count > stats.representativeCount
        } else if timestamp != stats.representativeLastUsed {
            shouldReplaceRepresentative = timestamp > stats.representativeLastUsed
        } else {
            shouldReplaceRepresentative =
                exercise.name.localizedCaseInsensitiveCompare(
                    stats.representative?.name ?? exercise.name
                ) == .orderedAscending
        }

        if shouldReplaceRepresentative {
            stats.representative = exercise
            stats.representativeCount = count
            stats.representativeLastUsed = timestamp
        }

        grouped[canonicalID] = stats
    }

    let ranked = grouped
        .sorted { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count > rhs.value.count }
            if lhs.value.lastUsedAt != rhs.value.lastUsedAt { return lhs.value.lastUsedAt > rhs.value.lastUsedAt }
            return lhs.key < rhs.key
        }
        .compactMap(\.value.representative)
        .filter { exercise in
            let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: exercise.id)
            guard !excludedCanonical.contains(canonicalID) else { return false }
            return resolvedUsageCount(for: exercise, usageCounts: usageCounts) > 0
                || resolvedLastUsedTimestamp(for: exercise, lastUsedTimestamps: lastUsedTimestamps) != nil
        }

    var results = Array(ranked.prefix(limit))
    if results.count < limit {
        let existingCanonical = Set(results.map { RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id) })
        let exerciseByID = Dictionary(
            exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let curatedFallback = RecentExerciseTracker.defaultPopularExerciseIDs.compactMap { exerciseByID[$0] }
            .filter {
                let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id)
                return !excludedCanonical.contains(canonicalID) && !existingCanonical.contains(canonicalID)
            }
        results.append(contentsOf: curatedFallback.prefix(limit - results.count))
    }

    if results.count < limit {
        let updatedCanonical = Set(results.map { RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id) })
        let alphabetical = RecentExerciseTracker.sorted(exercises).filter {
            let canonicalID = RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id)
            return !excludedCanonical.contains(canonicalID) && !updatedCanonical.contains(canonicalID)
        }
        results.append(contentsOf: alphabetical.prefix(limit - results.count))
    }

    return Array(results.prefix(limit))
}

func prioritizedWatchExercises(
    _ exercises: [WatchExerciseInfo],
    recent: [WatchExerciseInfo],
    preferred: [WatchExerciseInfo],
    popular: [WatchExerciseInfo]
) -> [WatchExerciseInfo] {
    let orderedCanonicalIDs = (recent + preferred + popular).map {
        RecentExerciseTracker.canonicalExerciseID(exerciseID: $0.id)
    }
    let priorityByCanonicalID = Dictionary(
        orderedCanonicalIDs.enumerated().map { ($1, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    return exercises.sorted { lhs, rhs in
        let lhsKey = RecentExerciseTracker.canonicalExerciseID(exerciseID: lhs.id)
        let rhsKey = RecentExerciseTracker.canonicalExerciseID(exerciseID: rhs.id)
        let lhsPriority = priorityByCanonicalID[lhsKey]
        let rhsPriority = priorityByCanonicalID[rhsKey]

        switch (lhsPriority, rhsPriority) {
        case let (.some(l), .some(r)):
            if l != r { return l < r }
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        case (.none, .none):
            break
        }

        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}

/// Resolves weight/reps defaults from latest set or exercise defaults.
func resolvedDefaults(for exercise: WatchExerciseInfo) -> (weight: Double?, reps: Int) {
    if let firstPlannedSet = resolvedProcedureSets(for: exercise)?.first {
        let reps = firstPlannedSet.plannedReps ?? firstPlannedSet.reps ?? exercise.defaultReps ?? 10
        return (weight: firstPlannedSet.weight, reps: reps)
    }

    let latest = RecentExerciseTracker.latestSet(exerciseID: exercise.id)
    let reps = latest?.reps ?? exercise.defaultReps ?? 10
    let weight: Double? = if let latest { latest.weight } else { exercise.defaultWeightKg }
    return (weight: weight, reps: reps)
}

func resolvedProcedureSets(for exercise: WatchExerciseInfo) -> [WatchProcedureSetSnapshot]? {
    let local = RecentExerciseTracker.latestProcedure(exerciseID: exercise.id)
    let syncedUpdatedAt = exercise.procedureUpdatedAt?.timeIntervalSince1970 ?? .leastNormalMagnitude

    let baseSets: [WatchProcedureSetSnapshot]?
    if let local, local.updatedAt >= syncedUpdatedAt {
        baseSets = local.sets
    } else {
        baseSets = exercise.procedureSets
    }

    guard let baseSets, !baseSets.isEmpty else { return nil }
    return applyingProgressionOverlay(to: baseSets, incrementKg: exercise.progressionIncrementKg)
}

private func applyingProgressionOverlay(
    to sets: [WatchProcedureSetSnapshot],
    incrementKg: Double?
) -> [WatchProcedureSetSnapshot] {
    guard let incrementKg else { return sets }
    let inputs = sets.map { set in
        ProgressionSetInput(
            weight: set.weight,
            reps: set.reps,
            plannedReps: set.plannedReps,
            rpe: set.rpe,
            rpeSourceRaw: set.rpeSourceRaw,
            setType: set.setTypeRaw.flatMap(SetType.init(rawValue:)) ?? .working,
            isCompleted: true
        )
    }
    guard let recommendation = WorkoutProgressionService().nextSession(
        sets: inputs,
        plannedSetCount: sets.first?.plannedSetCount,
        incrementKg: incrementKg
    ), recommendation.reason == .readyToProgress else { return sets }

    guard let firstWorkingIndex = sets.firstIndex(where: {
        ($0.setTypeRaw.flatMap(SetType.init(rawValue:)) ?? .working) == .working
    }) else { return sets }
    let first = sets[firstWorkingIndex]

    var updatedSets = sets
    updatedSets[firstWorkingIndex] = WatchProcedureSetSnapshot(
        setNumber: first.setNumber,
        weight: recommendation.weight,
        reps: first.reps,
        plannedReps: first.plannedReps,
        rpe: first.rpe,
        rpeSourceRaw: first.rpeSourceRaw,
        setTypeRaw: first.setTypeRaw,
        plannedSetCount: first.plannedSetCount
    )
    return updatedSets
}

func routineMetaLabel(
    entries: [TemplateEntry],
    exerciseLibraryByID: [String: WatchExerciseInfo],
    globalRestSeconds: TimeInterval
) -> String {
    let count = entries.count
    let base = count == 1
        ? String(localized: "\(count) exercise")
        : String(localized: "\(count) exercises")
    guard !entries.isEmpty else { return base }

    let profiles = entries.map { templateEntryProfile(for: $0, exerciseLibraryByID: exerciseLibraryByID) }
    guard profiles.allSatisfy(\.showsStrengthDefaultsEditor) else {
        return base
    }

    let totalSets = entries.reduce(0) { $0 + $1.defaultSets }
    var meta = String(localized: "\(base) · \(totalSets) sets")
    if let mins = estimateStrengthRoutineMinutes(entries: entries, globalRestSeconds: globalRestSeconds) {
        meta += " · ~\(mins)min"
    }
    return meta
}

/// Creates a single-exercise template snapshot for navigation.
func snapshotFromExercise(_ exercise: WatchExerciseInfo) -> WorkoutSessionTemplate {
    let plannedSets = resolvedProcedureSets(for: exercise)
    let defaults = resolvedDefaults(for: exercise)
    let entry = TemplateEntry(
        exerciseDefinitionID: exercise.id,
        exerciseName: exercise.name,
        defaultSets: plannedSetCount(for: plannedSets) ?? exercise.defaultSets,
        defaultReps: defaults.reps,
        defaultWeightKg: defaults.weight,
        equipment: exercise.equipment,
        inputTypeRaw: exercise.inputType,
        cardioSecondaryUnitRaw: exercise.cardioSecondaryUnit
    )
    return WorkoutSessionTemplate(
        name: exercise.name,
        entries: [entry],
        procedureSetsByExerciseID: plannedSets.map { [exercise.id: $0] }
    )
}

private func plannedSetCount(for sets: [WatchProcedureSetSnapshot]?) -> Int? {
    guard let sets, !sets.isEmpty else { return nil }
    let savedCount = sets.first?.plannedSetCount
    if let savedCount, savedCount >= sets.count, savedCount <= 20,
       sets.allSatisfy({ $0.plannedSetCount == savedCount }) {
        return savedCount
    }
    return min(sets.count, 20)
}

/// Lightweight view snapshot used to render routine cards from either SwiftData or WatchConnectivity.
struct WatchRoutineTemplateSnapshot: Sendable {
    let id: UUID
    let name: String
    let entries: [TemplateEntry]
    let updatedAt: Date
}

/// Merges local (CloudKit-backed) templates with WatchConnectivity templates.
/// Local templates take precedence when IDs overlap.
func mergedRoutineTemplates(
    local: [WorkoutTemplate],
    synced: [WatchWorkoutTemplateInfo],
    authoritative: Bool = false
) -> [WatchRoutineTemplateSnapshot] {
    var templatesByID: [UUID: WatchRoutineTemplateSnapshot] = [:]

    for template in synced {
        templatesByID[template.id] = WatchRoutineTemplateSnapshot(
            id: template.id,
            name: template.name,
            entries: template.entries,
            updatedAt: template.updatedAt
        )
    }

    for template in local where !authoritative {
        templatesByID[template.id] = WatchRoutineTemplateSnapshot(
            id: template.id,
            name: template.name,
            entries: template.exerciseEntries,
            updatedAt: template.updatedAt
        )
    }

    return templatesByID.values.sorted { lhs, rhs in
        lhs.updatedAt > rhs.updatedAt
    }
}

func watchExerciseProfile(for exercise: WatchExerciseInfo) -> TemplateExerciseProfile {
    TemplateExerciseProfile(
        inputTypeRaw: exercise.inputType,
        cardioSecondaryUnitRaw: exercise.cardioSecondaryUnit
    )
}

private func cardioSummary(for profile: TemplateExerciseProfile) -> String {
    if let secondary = profile.secondarySummaryLabel {
        return "\(profile.primarySummaryLabel) · \(secondary)"
    }
    return profile.primarySummaryLabel
}

private func templateEntryProfile(
    for entry: TemplateEntry,
    exerciseLibraryByID: [String: WatchExerciseInfo]
) -> TemplateExerciseProfile {
    let exercise = exerciseLibraryByID[entry.exerciseDefinitionID]
    return TemplateExerciseProfile(
        inputTypeRaw: exercise?.inputType ?? entry.inputTypeRaw,
        cardioSecondaryUnitRaw: exercise?.cardioSecondaryUnit ?? entry.cardioSecondaryUnitRaw
    )
}

private func estimateStrengthRoutineMinutes(
    entries: [TemplateEntry],
    globalRestSeconds: TimeInterval
) -> Int? {
    guard !entries.isEmpty else { return nil }
    let setExecutionSeconds: Double = 40
    var totalSeconds: Double = 0
    for entry in entries {
        let sets = Double(min(entry.defaultSets, 100))
        let rest = entry.restDuration ?? globalRestSeconds
        totalSeconds += sets * setExecutionSeconds + Swift.max(sets - 1, 0) * rest
    }
    guard totalSeconds.isFinite else { return nil }
    let minutes = min(Int((totalSeconds / 60).rounded()), 480)
    return minutes > 0 ? minutes : nil
}

// MARK: - Quick Start Search/Filter Helpers

enum WatchExerciseCategory: CaseIterable, Sendable {
    case strength
    case bodyweight
    case cardio
    case hiit
    case flexibility
    case other

    static var ordered: [WatchExerciseCategory] {
        [.strength, .bodyweight, .cardio, .hiit, .flexibility, .other]
    }

    init(inputTypeRaw: String) {
        switch inputTypeRaw {
        case "setsRepsWeight", "weight_reps":
            self = .strength
        case "setsReps", "bodyweight_reps":
            self = .bodyweight
        case "durationDistance", "duration":
            self = .cardio
        case "roundsBased":
            self = .hiit
        case "durationIntensity":
            self = .flexibility
        default:
            self = .other
        }
    }

    var displayName: String {
        switch self {
        case .strength: return String(localized: "Strength")
        case .bodyweight: return String(localized: "Bodyweight")
        case .cardio: return String(localized: "Cardio")
        case .hiit: return String(localized: "HIIT")
        case .flexibility: return String(localized: "Flexibility")
        case .other: return String(localized: "Other")
        }
    }
}

func groupedWatchExercisesByCategory(
    _ exercises: [WatchExerciseInfo]
) -> [(category: WatchExerciseCategory, exercises: [WatchExerciseInfo])] {
    let grouped = Dictionary(grouping: exercises) { WatchExerciseCategory(inputTypeRaw: $0.inputType) }
    return WatchExerciseCategory.ordered.compactMap { category in
        guard let items = grouped[category], !items.isEmpty else { return nil }
        return (category: category, exercises: items)
    }
}

func filterWatchExercises(
    exercises: [WatchExerciseInfo],
    query: String,
    category: WatchExerciseCategory?
) -> [WatchExerciseInfo] {
    let normalizedQuery = normalizedSearchToken(query)
    let queryTerms = normalizedQuery.split(separator: " ").map(String.init)

    return exercises.filter { exercise in
        if let category, WatchExerciseCategory(inputTypeRaw: exercise.inputType) != category {
            return false
        }
        guard !queryTerms.isEmpty else { return true }
        let tokens = searchTokens(for: exercise)
        return queryTerms.allSatisfy { term in
            tokens.contains(where: { $0.contains(term) })
        }
    }
}

private func searchTokens(for exercise: WatchExerciseInfo) -> Set<String> {
    var tokens: Set<String> = []
    let category = WatchExerciseCategory(inputTypeRaw: exercise.inputType)

    let baseCandidates = [exercise.name, exercise.id] + (exercise.aliases ?? [])
    for candidate in baseCandidates {
        let token = normalizedSearchToken(candidate)
        if !token.isEmpty {
            tokens.insert(token)
        }
    }

    tokens.formUnion(categorySearchKeywords(for: category))

    if let equipment = exercise.equipment {
        tokens.formUnion(equipmentSearchKeywords(for: equipment))
    }

    return tokens
}

private func normalizedSearchToken(_ raw: String) -> String {
    let camelSeparated = raw.replacingOccurrences(
        of: "([a-z0-9])([A-Z])",
        with: "$1 $2",
        options: .regularExpression
    )
    let punctSeparated = camelSeparated.replacingOccurrences(
        of: "[-_./]",
        with: " ",
        options: .regularExpression
    )
    let folded = punctSeparated.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    return folded
        .lowercased()
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private func categorySearchKeywords(for category: WatchExerciseCategory) -> Set<String> {
    switch category {
    case .strength:
        return normalizedKeywordSet(["strength", "weights", "근력", "웨이트"])
    case .bodyweight:
        return normalizedKeywordSet(["bodyweight", "맨몸", "체중", "calisthenics"])
    case .cardio:
        return normalizedKeywordSet(["cardio", "유산소", "러닝", "런닝", "endurance"])
    case .hiit:
        return normalizedKeywordSet(["hiit", "interval", "인터벌"])
    case .flexibility:
        return normalizedKeywordSet(["flexibility", "stretch", "스트레칭", "유연성"])
    case .other:
        return normalizedKeywordSet(["other", "기타"])
    }
}

private func equipmentSearchKeywords(for equipmentRaw: String) -> Set<String> {
    let base = normalizedKeywordSet([equipmentRaw])

    let knownKeywords: [String: [String]] = [
        "barbell": ["barbell", "바벨"],
        "dumbbell": ["dumbbell", "덤벨"],
        "kettlebell": ["kettlebell", "케틀벨"],
        "ezBar": ["ez bar", "이지바"],
        "trapBar": ["trap bar", "트랩바"],
        "smithMachine": ["smith machine", "스미스", "스미스 머신"],
        "legPressMachine": ["leg press", "레그프레스", "레그 프레스"],
        "hackSquatMachine": ["hack squat", "핵스쿼트", "핵 스쿼트"],
        "chestPressMachine": ["chest press", "체스트프레스", "체스트 프레스"],
        "shoulderPressMachine": ["shoulder press", "숄더프레스", "숄더 프레스"],
        "latPulldownMachine": ["lat pulldown", "랫풀다운", "랫 풀다운"],
        "legExtensionMachine": ["leg extension", "레그익스텐션", "레그 익스텐션"],
        "legCurlMachine": ["leg curl", "레그컬", "레그 컬"],
        "pecDeckMachine": ["pec deck", "펙덱", "펙 덱", "팩덱"],
        "cableMachine": ["cable", "케이블", "cable machine"],
        "machine": ["machine", "머신"],
        "cable": ["cable", "케이블"],
        "bodyweight": ["bodyweight", "맨몸", "체중"],
        "pullUpBar": ["pull up bar", "풀업바", "철봉", "턱걸이 바"],
        "dipStation": ["dip station", "딥스", "딥 스테이션"],
        "band": ["band", "밴드", "저항 밴드"],
        "trx": ["trx"],
        "medicineBall": ["medicine ball", "메디신볼", "메디신 볼"],
        "stabilityBall": ["stability ball", "짐볼"],
        "other": ["other", "기타"]
    ]

    guard let keywords = knownKeywords[equipmentRaw] else {
        return base
    }

    return base.union(normalizedKeywordSet(keywords))
}

private func normalizedKeywordSet(_ rawKeywords: [String]) -> Set<String> {
    Set(rawKeywords.map(normalizedSearchToken).filter { !$0.isEmpty })
}
