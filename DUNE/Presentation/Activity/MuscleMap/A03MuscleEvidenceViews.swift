import Charts
import SwiftUI

struct A03MuscleRecoveryCard: View {
    let muscle: MuscleGroup
    let fatigue: MuscleFatigueState?
    let evidence: MuscleMapEvidence
    let openRecord: (MuscleMapEvidence.Record) -> Void

    @State private var showsEvidence = false

    private var level: FatigueLevel { fatigue?.fatigueLevel ?? .noData }
    private var contributions: [WorkoutContribution] { fatigue?.compoundScore?.breakdown.workoutContributions ?? [] }

    var body: some View {
        A03TrainingHero { palette in
            Text("\(muscle.displayName) · Recovery Estimate")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.heroHighlight)
                .accessibilityIdentifier("musclemap-detail-header")
            if level == .noData {
                Text("Not enough recent records")
                    .font(.title2.bold())
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) { recoveryLevel }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) { recoveryLevel }
                }
                if let date = fatigue?.lastTrainedDate {
                    Text("Last workout \(date.formatted(.dateTime.month().day().hour().minute()))")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                if let updated = evidence.recoveryCalculatedAt {
                    Text("Updated \(updated.formatted(.dateTime.month().day().hour().minute()))")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
            if !contributions.isEmpty {
                Button {
                    showsEvidence.toggle()
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Label("Recovery Evidence", systemImage: "list.bullet")
                        Spacer(minLength: 0)
                        Image(systemName: showsEvidence ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showsEvidence ? Text("Expanded") : Text("Collapsed"))
                .accessibilityIdentifier("a03-recovery-evidence")
                if showsEvidence { evidenceRows }
            }
        }
        .onChange(of: muscle) { showsEvidence = false }
    }

    @ViewBuilder
    private var recoveryLevel: some View {
        Text(level.displayName)
            .font(.title2.bold())
        Text("L\(level.rawValue) / L10")
            .font(.subheadline.weight(.semibold).monospacedDigit())
    }

    private var evidenceRows: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            let supportingShare = FatigueCalculationService.secondaryEngagement.formatted(.percent)
            Text("Recent workout load and elapsed time inform this estimate. Supporting muscles contribute \(supportingShare) of the workout load.")
                .font(.footnote)
                .accessibilityIdentifier("a03-recovery-evidence-description")
            let bySource = Dictionary(evidence.records.map { ($0.sourceID, $0) }, uniquingKeysWith: { first, _ in first })
            ForEach(contributions) { contribution in
                if let id = contribution.sourceID, let record = bySource[id] {
                    Button { openRecord(record) } label: {
                        contributionRow(contribution, supportingLabel: record.roleLabel(for: muscle), hasDetail: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("a03-recovery-workout-\(id)")
                } else {
                    contributionRow(contribution, supportingLabel: nil, hasDetail: false)
                }
            }
        }
    }

    private func contributionRow(_ contribution: WorkoutContribution, supportingLabel: String?, hasDetail: Bool) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(contribution.exerciseName ?? String(localized: "Workout"))
                    .font(.subheadline.weight(.medium))
                Text(contribution.date, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                if let supportingLabel {
                    Text(supportingLabel).font(.caption)
                }
            }
            Spacer(minLength: 0)
            if hasDetail {
                Image(systemName: "chevron.forward").font(.caption).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct A03RecordedVolumeCard: View {
    let muscle: MuscleGroup
    let evidence: MuscleMapEvidence
    @Binding var days: Int
    let openRecord: (MuscleMapEvidence.Record) -> Void

    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue
    @Environment(\.appTheme) private var theme
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var unit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .kg }

    var body: some View {
        let summary = evidence.summary(for: muscle, days: days, referenceDate: .now, calendar: calendar)
        StandardCard(padding: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                ViewThatFits(in: .horizontal) {
                    HStack { heading; Spacer(minLength: DS.Spacing.sm); periods }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) { heading; periods }
                }
                if let start = summary.daily.first?.date, let end = summary.daily.last?.date {
                    Text((start..<end).formatted(.interval.month().day()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                totals(summary)
                if !summary.records.isEmpty {
                    Text("Workout Records")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    recordRows(summary.records, mapped: true)
                }
                if !summary.unmappedRecords.isEmpty {
                    Text("Workouts Without a Muscle Group").font(.subheadline.weight(.semibold))
                    recordRows(summary.unmappedRecords, mapped: false)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("a03-recorded-volume")
    }

    private var heading: some View {
        Text("Recorded Training Volume")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private var periods: some View {
        HStack(spacing: DS.Spacing.xxs) {
            ForEach([7, 14, 28], id: \.self) { value in
                Button {
                    days = value
                } label: {
                    Text("\(value)d")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, DS.Spacing.sm)
                        .frame(minWidth: 44, minHeight: 44)
                        .background {
                            if days == value { Capsule().fill(.primary.opacity(0.10)) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(value) days"))
                .accessibilityAddTraits(days == value ? .isSelected : [])
                .accessibilityIdentifier("a03-volume-period-\(value)")
            }
        }
    }

    @ViewBuilder
    private func totals(_ summary: MuscleMapEvidence.Summary) -> some View {
        let missingOriginal = summary.records.contains { !$0.hasOriginalSets }
        if summary.completedSetCount > 0 {
            let weighted = summary.volumeKg > 0
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { summaryValues(summary, weighted: weighted) }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) { summaryValues(summary, weighted: weighted) }
            }
            if weighted || summary.reps > 0 { volumeChart(summary.daily, weighted: weighted) }
            if summary.records.contains(where: { $0.hasOriginalSets && $0.sets.contains { $0.isCompleted && $0.volumeKg == nil } }) {
                Text("Sets without a recorded weight or rep count are excluded from the weight total.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Completed warmups count. The same workout can appear under more than one muscle.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if missingOriginal {
            Label("Original sets unavailable", systemImage: "list.bullet.clipboard")
                .foregroundStyle(.secondary)
        } else if !summary.unmappedRecords.isEmpty {
            Text("Some workouts have no muscle group and are excluded from this total.")
                .foregroundStyle(.secondary)
        } else if summary.availability == .available {
            Text("0 completed sets").foregroundStyle(.secondary)
        }
        if missingOriginal && summary.completedSetCount > 0 {
            Text("Some workouts have no original sets.").font(.footnote).foregroundStyle(.secondary)
        }
        if summary.availability != .available {
            Group {
                if summary.completedSetCount > 0 {
                    Text("Some workout records could not be read.")
                } else {
                    Text("Workout records could not be fully read.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func summaryValues(_ summary: MuscleMapEvidence.Summary, weighted: Bool) -> some View {
        if weighted {
            Text(unit.volumeText(summary.volumeKg)).font(DS.Typography.cardScore.monospacedDigit())
        } else if summary.reps > 0 {
            Text("\(summary.reps) reps").font(DS.Typography.cardScore.monospacedDigit())
        }
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("\(summary.completedSetCount) sets completed")
            if weighted && summary.reps > 0 { Text("\(summary.reps) reps") }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
    }

    private func volumeChart(_ daily: [MuscleMapEvidence.Day], weighted: Bool) -> some View {
        Chart(daily, id: \.date) { day in
            let value = weighted ? unit.fromKg(day.volumeKg) : Double(day.reps)
            BarMark(x: .value("Date", day.date, unit: .day), y: .value("Total", value))
                .foregroundStyle(theme.accentColor)
                .accessibilityLabel(Text(day.date, format: .dateTime.month().day()))
                .accessibilityValue(weighted ? Text(unit.volumeText(day.volumeKg)) : Text("\(day.reps) reps"))
        }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: days == 7 ? 7 : 4)) }
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 150 : 110)
        .padding(.vertical, DS.Spacing.sm)
        .clipped()
        .accessibilityLabel(weighted ? Text("Training Volume by Day") : Text("Reps by Day"))
    }

    private func recordRows(_ records: [MuscleMapEvidence.Record], mapped: Bool) -> some View {
        ForEach(records, id: \.sourceID) { record in
            Divider().accessibilityHidden(true)
            Button { openRecord(record) } label: {
                HStack(spacing: DS.Spacing.sm) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(record.exerciseName).font(.subheadline.weight(.semibold))
                        Text(record.date, format: .dateTime.month().day().hour().minute()).font(.caption)
                        if mapped { Text(record.roleLabel(for: muscle)).font(.caption) }
                        if !record.hasOriginalSets { Text("Original sets unavailable").font(.caption) }
                    }
                    Spacer(minLength: 0)
                    if let volume = record.volumeKg {
                        Text(unit.volumeText(volume)).font(.subheadline.weight(.semibold).monospacedDigit())
                    } else if record.reps > 0 {
                        Text("\(record.reps) reps").font(.subheadline.weight(.semibold))
                    }
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("a03-volume-workout-\(record.sourceID)")
        }
    }
}

struct A03WorkoutRecordView: View {
    let record: MuscleMapEvidence.Record

    @AppStorage(WeightUnit.storageKey) private var weightUnitRaw = WeightUnit.kg.rawValue
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var unit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .kg }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                A03TrainingHero { palette in
                    Text(record.date, format: .dateTime.month().day().hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                    Text(record.exerciseName).font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("a03-set-record")
                    if let volume = record.volumeKg {
                        Text(unit.volumeText(volume)).font(DS.Typography.heroScore.monospacedDigit())
                    } else if record.reps > 0 {
                        Text("\(record.reps) reps").font(DS.Typography.heroScore.monospacedDigit())
                    } else if let duration = record.durationMinutes {
                        Text(Duration.seconds(duration * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                            .font(DS.Typography.heroScore.monospacedDigit())
                    }
                }
                StandardCard(padding: DS.Spacing.md) {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Original Sets").font(.headline).accessibilityAddTraits(.isHeader)
                        Text(record.origin == .healthKit ? "Apple Health" : "DUNE Workout Record")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if record.hasOriginalSets {
                            if record.isBodyweight {
                                Text("Bodyweight Workout").font(.caption).foregroundStyle(.secondary)
                            } else if record.volumeKg == nil && record.reps > 0 {
                                Text("Weight not recorded").font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(record.sets) { set in
                                Divider().accessibilityHidden(true)
                                setRow(set)
                            }
                            Divider().accessibilityHidden(true)
                            setTotals
                            if record.sets.contains(where: { $0.type == .warmup && $0.isCompleted }) {
                                Text("Completed warmups are included.").font(.footnote).foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Original sets unavailable")
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("a03-original-unavailable")
                        }
                    }
                }
                if !record.primaryMuscles.isEmpty {
                    Text("Primary muscles: \(record.primaryMuscles.map(\.displayName).formatted(.list(type: .and)))")
                }
                if !record.secondaryMuscles.isEmpty {
                    Text("Supporting muscles: \(record.secondaryMuscles.map(\.displayName).formatted(.list(type: .and)))")
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Workout Record")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func setRow(_ set: MuscleMapEvidence.Set) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Text("\(set.number)").font(.subheadline.weight(.medium)).monospacedDigit()
            Text(set.type.displayName).font(.subheadline).foregroundStyle(.secondary)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if let weight = set.weightKg, let reps = set.reps {
                Text("\(unit.volumeText(weight)) × \(reps)").monospacedDigit()
            } else if let reps = set.reps {
                Text("\(reps) reps").monospacedDigit()
            }
            if !set.isCompleted {
                Text("Incomplete").font(.caption).foregroundStyle(.secondary)
            } else if let volume = set.volumeKg {
                Text(unit.volumeText(volume)).fontWeight(.semibold).monospacedDigit()
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
        .padding(.vertical, DS.Spacing.xxs)
    }

    private var setTotals: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("\(record.completedSetCount) sets completed")
            if record.reps > 0 { Text("\(record.reps) reps") }
            if let volume = record.volumeKg { Text(unit.volumeText(volume)) }
        }
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("a03-set-totals")
    }
}

private struct A03TrainingHero<Content: View>: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: (ScoreHeroPalette) -> Content

    var body: some View {
        let palette = ScoreHeroPalette(theme: theme, colorScheme: colorScheme)
        let shape = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            content(palette)
        }
        .foregroundStyle(palette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .background {
            shape.fill(palette.surface)
                .overlay {
                    LinearGradient(colors: [palette.heroAccent.opacity(0.24), .clear],
                                   startPoint: .topTrailing, endPoint: .bottomLeading)
                    if palette.isDesert {
                        DesertDuneOverlayView(color: palette.heroHighlight, opacity: 0.14,
                                              amplitude: 0.12, frequency: 0.7, verticalOffset: 0.60,
                                              bottomFade: 0, driftDuration: 0,
                                              crestColor: palette.heroAccent, crestOpacity: 0.22)
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(palette.border) }
                .accessibilityHidden(true)
        }
    }
}

private extension WeightUnit {
    func volumeText(_ kg: Double) -> String {
        "\(fromKg(kg).formatted(.number.precision(.fractionLength(0...1)))) \(displayName)"
    }
}

private extension MuscleMapEvidence.Record {
    func roleLabel(for muscle: MuscleGroup) -> String {
        primaryMuscles.contains(muscle) ? String(localized: "Primary Muscle") : String(localized: "Supporting Muscle")
    }
}
