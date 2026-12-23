import Charts
import SwiftUI

struct A03MuscleRecoveryCard: View {
    let muscle: MuscleGroup
    let fatigue: MuscleFatigueState?
    let evidence: MuscleMapEvidence
    @Binding var showsEvidence: Bool
    var weeklyMode = false
    let openRecord: (MuscleMapEvidence.Record) -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var level: FatigueLevel { fatigue?.fatigueLevel ?? .noData }
    private var contributions: [WorkoutContribution] { fatigue?.compoundScore?.breakdown.workoutContributions ?? [] }

    var body: some View {
        let palette = ScoreHeroPalette(theme: theme, colorScheme: colorScheme)
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            status(palette)
        }
    }

    @ViewBuilder
    var expandedEvidence: some View {
        if showsEvidence, !weeklyMode, !contributions.isEmpty { evidenceRows }
    }

    @ViewBuilder
    private func status(_ palette: ScoreHeroPalette) -> some View {
        (weeklyMode ? Text("Weekly Volume") : Text("Recovery Estimate"))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.muted)
            .accessibilityIdentifier("musclemap-detail-header")
        if weeklyMode {
            if let sets = fatigue?.weeklyVolume, sets > 0 {
                Text("\(sets) sets").font(.title2.bold().monospacedDigit())
            } else if evidence.availability(for: 7) == .available {
                Text("0 completed sets").font(.headline)
            } else {
                Text("Not enough recent records").font(.headline)
            }
        } else {
            if level == .noData {
                Text("Not enough recent records").font(.headline)
            } else {
                Text(level.displayName)
                    .font(.title2.bold())
                    .foregroundStyle(level.color(for: colorScheme))
                Text("L\(level.rawValue, specifier: "%lld") / L10")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.muted)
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
                    HStack(spacing: DS.Spacing.xs) {
                        Text("Recovery Evidence")
                        Image(systemName: showsEvidence ? "chevron.up" : "chevron.down")
                            .font(.caption).accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.heroHighlight)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showsEvidence ? Text("Expanded") : Text("Collapsed"))
                .accessibilityIdentifier("a03-recovery-evidence")
            }
        }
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
    @State private var showsMore = false
    @State private var showsUnmapped = false

    private let visibleRecordCount = 3

    private var unit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .kg }

    var body: some View {
        let referenceDate = Date.now
        let summary = evidence.summary(for: muscle, days: days, referenceDate: referenceDate, calendar: calendar)
        StandardCard(padding: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                ViewThatFits(in: .horizontal) {
                    HStack { heading.fixedSize(); Spacer(minLength: DS.Spacing.sm); periods.fixedSize() }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) { heading; periods }
                }
                HStack(spacing: DS.Spacing.xs) {
                    Text(muscle.displayName)
                    if let start = summary.daily.first?.date, let end = summary.daily.last?.date {
                        Text("·").accessibilityHidden(true)
                        Text((start..<end).formatted(.interval.month().day()))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                totals(summary)
                PeriodShareFooter(snapshot: shareSnapshot(summary), tint: theme.accentColor)
                if !summary.records.isEmpty {
                    Divider().accessibilityHidden(true)
                    workoutSummary(summary)
                    recordRows(
                        Array(summary.records.prefix(showsMore ? summary.records.count : visibleRecordCount)),
                        showsSetAvailability: summary.records.contains(where: \.hasOriginalSets)
                    )
                    if summary.records.count > visibleRecordCount {
                        disclosure(
                            showsMore ? Text("Show Less") : Text("Show \(summary.records.count - visibleRecordCount, specifier: "%lld") more"),
                            isExpanded: $showsMore, id: "a03-volume-more"
                        )
                    }
                }
                if !summary.unmappedRecords.isEmpty {
                    Divider().accessibilityHidden(true)
                    disclosure(
                        Text("Workouts without a muscle group (\(summary.unmappedRecords.count, specifier: "%lld"))"),
                        isExpanded: $showsUnmapped, id: "a03-unmapped"
                    )
                    if showsUnmapped {
                        recordRows(summary.unmappedRecords,
                                   showsSetAvailability: summary.unmappedRecords.contains(where: \.hasOriginalSets))
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("a03-recorded-volume")
        .onChange(of: days) { resetDisclosures() }
        .onChange(of: muscle) { resetDisclosures() }
    }

    private func shareSnapshot(_ summary: MuscleMapEvidence.Summary) -> PeriodShareSnapshot? {
        let weighted = summary.volumeKg > 0
        guard summary.completedSetCount > 0, weighted || summary.reps > 0,
              let start = summary.daily.first?.date, let last = summary.daily.last?.date,
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return nil }
        let missingOriginal = summary.records.contains { !$0.hasOriginalSets }
        let knownDays = Set(summary.records.filter { $0.hasOriginalSets }.map { calendar.startOfDay(for: $0.date) })
        let visibleDays = summary.daily.filter { day in
            day.volumeKg > 0 || day.reps > 0 || knownDays.contains(day.date) ||
                (summary.availability == .available && !missingOriginal)
        }
        let label = weighted ? String(localized: "Volume") : String(localized: "Reps")
        let value = weighted ? unit.fromKg(summary.volumeKg) : Double(summary.reps)
        let points = visibleDays.map { ChartDataPoint(date: $0.date, value: weighted ? unit.fromKg($0.volumeKg) : Double($0.reps)) }
        let previousChange: String?
        if summary.availability == .available, !missingOriginal,
           let previousEnd = calendar.date(byAdding: .day, value: -1, to: start),
           let previousStart = calendar.date(byAdding: .day, value: -days, to: start),
           let coverageStart = evidence.authorizedCoverageStart, coverageStart <= previousStart {
            let previous = evidence.summary(for: muscle, days: days, referenceDate: start.addingTimeInterval(-0.001), calendar: calendar)
            if previous.daily.last?.date == previousEnd && !previous.records.contains(where: { !$0.hasOriginalSets }) {
                previousChange = ActivityDailyHistoryShare.changeLabel(
                    current: value, previous: weighted ? unit.fromKg(previous.volumeKg) : Double(previous.reps)
                )
            } else {
                previousChange = nil
            }
        } else {
            previousChange = nil
        }
        let facts = [
            HeroShareSnapshot.Fact(title: String(localized: "Sets"), value: summary.completedSetCount.formattedWithSeparator),
            HeroShareSnapshot.Fact(title: String(localized: "Reps"), value: summary.reps.formattedWithSeparator),
            HeroShareSnapshot.Fact(title: String(localized: "Workout Records"), value: summary.records.count.formattedWithSeparator)
        ]
        let notice = summary.availability != .available ? String(localized: "Some workout records could not be read.") :
            (missingOriginal ? String(localized: "Some workouts have no original sets.") : nil)
        return PeriodShareSnapshot(
            title: String(localized: "Recorded Training Volume") + " · " + muscle.displayName,
            rangeLabel: (start..<last).formatted(.interval.month().day()), basis: label,
            primaryLabel: String(localized: "Total"), primaryValue: value.formattedWithSeparator(),
            unit: weighted ? unit.displayName : "", start: start, end: end,
            series: [.init(label: label, kind: .bar, points: points)], facts: facts,
            comparison: previousChange, notice: notice, preset: .train
        )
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
                    Text("\(value, specifier: "%lld")d")
                        .font(.subheadline.weight(days == value ? .bold : .medium))
                        .foregroundStyle(days == value ? .primary : .secondary)
                        .padding(.horizontal, DS.Spacing.xs)
                        .frame(minWidth: 44, minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if days == value {
                                Capsule()
                                    .fill(theme.accentColor)
                                    .frame(width: 24, height: 3)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(value, specifier: "%lld") days"))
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
            if missingOriginal {
                Text("Some workouts have no original sets.").font(.footnote).foregroundStyle(.secondary)
            }
            if summary.availability != .available {
                Text("Some workout records could not be read.").font(.footnote).foregroundStyle(.secondary)
            }
        } else if missingOriginal {
            volumeStatus(
                "Original sets unavailable",
                note: summary.availability == .available ? nil : "Workout records could not be fully read.",
                id: "a03-volume-no-original"
            )
        } else if summary.availability == .unavailable {
            volumeStatus("Workout records could not be loaded.", note: nil, id: "a03-volume-unavailable")
        } else if summary.availability == .partial {
            volumeStatus("Workout records could not be fully read.", note: nil, id: "a03-volume-unavailable")
        } else {
            Text("0 completed sets").font(.headline)
        }
    }

    private func volumeStatus(_ title: LocalizedStringKey, note: LocalizedStringKey?, id: String) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.sm) {
            recordIcon(.system("list.bullet.clipboard"), tint: .secondary)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title)
                    .font(.headline)
                    .accessibilityIdentifier(id)
                if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    private func workoutSummary(_ summary: MuscleMapEvidence.Summary) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            HStack(spacing: DS.Spacing.xs) {
                Text("Workout Records")
                Text(summary.records.count, format: .number).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("a03-workout-summary")

            if let duration = summary.workoutDuration {
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Group {
                    if duration.isPartial {
                        Text("\(durationText(duration.seconds)) with recorded time")
                    } else {
                        Text(durationText(duration.seconds))
                    }
                }
                .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                .accessibilityIdentifier("a03-workout-duration")
            }
        }
    }

    private func disclosure(_ title: Text, isExpanded: Binding<Bool>, id: String) -> some View {
        Button {
            isExpanded.wrappedValue.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                title
                Spacer(minLength: 0)
                Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded.wrappedValue ? Text("Expanded") : Text("Collapsed"))
        .accessibilityIdentifier(id)
    }

    private func resetDisclosures() {
        showsMore = false
        showsUnmapped = false
    }

    @ViewBuilder
    private func summaryValues(_ summary: MuscleMapEvidence.Summary, weighted: Bool) -> some View {
        if weighted {
            Text(unit.volumeText(summary.volumeKg)).font(DS.Typography.cardScore.monospacedDigit())
        } else if summary.reps > 0 {
            Text("\(summary.reps) reps").font(DS.Typography.cardScore.monospacedDigit())
        }
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("\(summary.completedSetCount, specifier: "%lld") sets completed")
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

    private func recordRows(_ records: [MuscleMapEvidence.Record], showsSetAvailability: Bool) -> some View {
        ForEach(Array(records.enumerated()), id: \.element.sourceID) { index, record in
            if index > 0 { Divider().accessibilityHidden(true) }
            Button { openRecord(record) } label: {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
                HStack(spacing: DS.Spacing.sm) {
                    recordIcon(
                        (record.activityType ?? .other).workoutSymbol,
                        tint: record.activityType == .walking ? DS.Color.positive : theme.accentColor
                    )
                    layout {
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(record.exerciseName).font(.subheadline.weight(.semibold))
                            Text(record.date, format: .dateTime.month().day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            if record.secondaryMuscles.contains(muscle) && !record.primaryMuscles.contains(muscle) {
                                Text("Supporting Muscle").font(.caption).foregroundStyle(.secondary)
                            }
                            if showsSetAvailability && !record.hasOriginalSets {
                                Text("Original sets unavailable").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        recordValue(record)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    Image(systemName: "chevron.forward")
                        .font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .padding(.vertical, DS.Spacing.xxs)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("a03-volume-workout-\(record.sourceID)")
        }
    }

    @ViewBuilder
    private func recordValue(_ record: MuscleMapEvidence.Record) -> some View {
        if let volume = record.volumeKg {
            Text(unit.volumeText(volume))
        } else if record.reps > 0 {
            Text("\(record.reps) reps")
        } else if let seconds = record.recordedDurationSeconds {
            Text(durationText(seconds))
        }
    }

    private func recordIcon(_ symbol: WorkoutSymbol, tint: Color) -> some View {
        WorkoutSymbolView(symbol: symbol, size: 24)
            .foregroundStyle(tint)
            .frame(width: 36, height: 36)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .accessibilityHidden(true)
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
                    } else if let seconds = record.recordedDurationSeconds {
                        Text(durationText(seconds))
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

struct A03TrainingHero<Content: View>: View {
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

private func durationText(_ seconds: Double) -> String {
    let duration = Duration.seconds(seconds)
    return if duration < .seconds(60) {
        duration.formatted(.units(allowed: [.seconds], width: .abbreviated))
    } else {
        duration.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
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
