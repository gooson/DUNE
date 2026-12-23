import SwiftUI

struct CompetitionScoreCard: View {
    let event: CompetitionEvent
    let scores: CompetitionScores?
    let showLink: Bool
    var isRefreshing = false
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 42

    var body: some View {
        HeroCard(tintColor: theme.accentColor) {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                HStack(spacing: DS.Spacing.sm) {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(event.leagueTitle).foregroundStyle(theme.accentColor).font(.headline)
                        score
                        subtitle.font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !dynamicTypeSize.isAccessibilitySize {
                        CompetitionMedal(event: event, size: 86)
                    }
                }
                if event == .weeklyActivity, let days = scores?.days, !days.isEmpty {
                    rings(days)
                }
                if event == .ironTotal, let strength = scores?.strength, strength.setCount > 0 {
                    Text("Self-reported · \(strength.setCount) sets")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("competition-iron-count")
                }
                if showLink {
                    Divider()
                    HStack {
                        if let updated = scores?.updatedAt {
                            Text("Updated \(CompetitionDisplay.date(updated))")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: DS.Spacing.xs)
                        Text("Score Details").font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .foregroundStyle(theme.accentColor)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private var score: some View {
        let value = scores?.score(for: event)
        let number: String = switch event {
        case .weeklyActivity: value?.formattedWithSeparator ?? "—"
        case .fiveK: event.leagueValue(value)
        case .ironTotal:
            value.map { (Double($0) / 1_000).formatted(.number.precision(.fractionLength(0...3))) } ?? "—"
        }
        return HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            Text(verbatim: number)
                .font(.system(size: scoreSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.57)
            if event == .weeklyActivity {
                Text(verbatim: "/ 700").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            } else if event == .ironTotal, value != nil {
                Text(verbatim: "t").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var subtitle: some View {
        if event == .ironTotal {
            if let kilograms = scores?.strength?.kilograms {
                Text("This week’s total · \(CompetitionEvent.ironTotal.leagueValue(kilograms))")
                    .accessibilityIdentifier("competition-iron-kilograms")
            } else if scores?.strength != nil {
                Text("No completed weighted sets this week")
                    .accessibilityIdentifier("competition-iron-empty")
            } else if isRefreshing {
                Text("Updating scores…")
            } else {
                Text("Saved sets unavailable")
            }
        } else if isRefreshing && scores == nil {
            Text("Updating scores…")
        } else if scores?.canPreview(event) == false {
            Text("Workout records unavailable")
        } else if scores?.score(for: event) == nil {
            Text("No score yet")
        } else if event == .fiveK {
            Text("Fastest 5K")
        } else if let minutes = scores?.days.last(where: { $0.date <= .now && Date.now < $0.date.addingTimeInterval(86_400) })?.activeMinutes {
            Text("\(minutes.formattedWithSeparator) min · 30 min daily goal")
        } else {
            Text("Daily goal of 30 minutes")
        }
    }

    private func rings(_ days: [CompetitionDay]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Spacing.xs) {
                ForEach(days, id: \.date) { day in
                    dayRing(day).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 50))], spacing: DS.Spacing.sm) {
                ForEach(days, id: \.date) { day in dayRing(day) }
            }
        }
    }

    private func dayRing(_ day: CompetitionDay) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Text(day.date, format: CompetitionDisplay.day.weekday(.narrow))
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ZStack {
                ProgressRingView(
                    progress: Double(day.points ?? 0) / 100,
                    ringColor: day.points == 100 ? DS.Color.activity : theme.accentColor,
                    lineWidth: 3, size: 30
                )
                Text(verbatim: day.points?.formattedWithSeparator ?? "–")
                    .font(.caption2.bold().monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.55).frame(width: 25)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day.date, format: CompetitionDisplay.day.weekday(.wide)))
        .accessibilityValue(CompetitionEvent.weeklyActivity.leagueValue(day.points))
    }
}

struct CompetitionScoreView: View {
    let model: CompetitionModel
    let event: CompetitionEvent
    @Environment(\.appTheme) private var theme
    @State private var expandedStrengthRecords: Set<UUID> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                scoreSummary
                if let scores = model.localScores {
                    CompetitionPeriod(week: scores.week)
                    if event == .weeklyActivity {
                        StandardCard {
                            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                                Text("Eligible Activity").font(.headline)
                                ForEach(scores.days, id: \.date) { day in
                                    dayBreakdown(day)
                                }
                            }
                        }
                    } else if event == .ironTotal, let strength = scores.strength, !strength.contributions.isEmpty {
                        strengthBreakdown(strength)
                    } else if event == .ironTotal, scores.strength != nil {
                        StandardCard {
                            Text("Log weight and reps in DUNE and complete your sets to see a total here.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("How Scores Work").font(.headline)
                        Text(event.leagueRules)
                        if event == .ironTotal {
                            Text("Regular rounds start every Monday at midnight (KST).")
                            Text("Only saved DUNE sets count, including synced Watch records. Weights and reps are self-reported.")
                                .foregroundStyle(.secondary)
                            Text("Incomplete sets, missing or zero weights and duplicate sets are excluded. Pounds are converted to kg.")
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Regular rounds start every Monday at midnight (KST). Daily points reset at midnight (KST).")
                            Text("Workouts from other apps in Apple Health can count. Manual, duplicate and unverified records are excluded.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("competition-score-rules")
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Score Details")
        .task { await CompetitionDisplay.onWeekChange { await model.refresh() } }
    }

    @ViewBuilder private var scoreSummary: some View {
        let card = CompetitionScoreCard(event: event, scores: model.localScores, showLink: false, isRefreshing: model.isRefreshing)
        if event == .ironTotal {
            card.accessibilityElement(children: .contain)
                .accessibilityIdentifier("competition-score-summary")
        } else {
            card.accessibilityIdentifier("competition-score-summary")
        }
    }

    private func dayBreakdown(_ day: CompetitionDay) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Text(day.date, format: CompetitionDisplay.day.month().day().weekday(.abbreviated))
            Spacer(minLength: 0)
            if let minutes = day.activeMinutes {
                Text("\(minutes.formattedWithSeparator) min").foregroundStyle(.secondary)
            }
            Text(event.leagueValue(day.points)).bold()
        }
        .font(.subheadline.monospacedDigit())
        .accessibilityElement(children: .combine)
    }

    private func strengthBreakdown(_ strength: CompetitionStrengthScore) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Weight by Workout").font(DS.Typography.sectionTitle)
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    let total = strength.contributions.reduce(0) { $0 + $1.volumeKg }
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            ForEach(Array(strength.contributions.enumerated()), id: \.element.id) { index, contribution in
                                Rectangle().fill(strengthColor(index))
                                    .frame(width: geometry.size.width * CGFloat(contribution.volumeKg / total))
                            }
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: 10)
                    .accessibilityHidden(true)
                    ForEach(Array(strength.contributions.enumerated()), id: \.element.id) { index, contribution in
                        if index > 0 { Divider() }
                        let expanded = expandedStrengthRecords.contains(contribution.id)
                        Button {
                            if expanded {
                                expandedStrengthRecords.remove(contribution.id)
                            } else {
                                expandedStrengthRecords.insert(contribution.id)
                            }
                        } label: {
                            HStack(alignment: .center, spacing: DS.Spacing.sm) {
                                Circle().fill(strengthColor(index)).frame(width: 10, height: 10)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                    Text(verbatim: contribution.exerciseName).font(.subheadline.weight(.semibold))
                                    Text("\(contribution.date, format: CompetitionDisplay.day.month().day()) · \(contribution.sets.count) sets")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: DS.Spacing.xs)
                                Text(verbatim: weight(contribution.volumeKg)).font(.subheadline.bold().monospacedDigit())
                                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(theme.accentColor)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
                        .accessibilityIdentifier("competition-iron-contribution-\(index)")
                        if expanded {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                ForEach(Array(contribution.sets.enumerated()), id: \.element.id) { setIndex, set in
                                    HStack {
                                        Text(verbatim: "\(weight(set.weightKg)) × \(set.reps.formattedWithSeparator)")
                                        Spacer()
                                        Text(verbatim: weight(set.volumeKg)).bold()
                                    }
                                    .font(.subheadline.monospacedDigit())
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("competition-iron-set-\(index)-\(setIndex)")
                                }
                            }
                            .padding(.top, DS.Spacing.sm)
                        }
                    }
                }
            }
        }
    }

    private func weight(_ kilograms: Double) -> String {
        String(localized: "\(kilograms.formatted(.number.precision(.fractionLength(0...3)))) kg")
    }

    private func strengthColor(_ index: Int) -> Color {
        let colors = [theme.accentColor, DS.Color.steps, DS.Color.sleep, DS.Color.caution]
        return colors[index % colors.count]
    }
}
