import SwiftUI

struct CompetitionScoreCard: View {
    let event: CompetitionEvent
    let scores: CompetitionScores?
    let showLink: Bool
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
        let number = event == .weeklyActivity ? (value?.formattedWithSeparator ?? "—") : event.leagueValue(value)
        return HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            Text(verbatim: number)
                .font(.system(size: scoreSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.57)
            if event == .weeklyActivity {
                Text(verbatim: "/ 700").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var subtitle: some View {
        if scores?.score(for: event) == nil {
            Text("No score yet")
        } else if event == .fiveK {
            Text("Fastest outdoor 5K")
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                CompetitionScoreCard(event: event, scores: model.localScores, showLink: false)
                    .accessibilityIdentifier("competition-score-summary")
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
                    }
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("How Scores Work").font(.headline)
                        Text(event.leagueRules)
                        Text("Regular rounds start every Monday at midnight (KST). Daily points reset at midnight (KST).")
                        Text("Workouts from other apps in Apple Health can count. Manual, duplicate and unverified records are excluded.")
                            .foregroundStyle(.secondary)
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
}
