import SwiftUI
import UIKit

/// A dismissible discovery card. Its dismissal is scoped to the same competition round as the leaderboard.
struct TodayCompetitionCard: View {
    private let model = CompetitionModel.shared
    @AppStorage("competitionInvitationDismissedWeek") private var dismissedWeek = -1.0
    @Environment(\.appTheme) private var theme
    @State private var week = CompetitionWeek.containing(.now)

    var body: some View {
        Group {
            if model.hasSavedConsent {
                StandardCard {
                    Button(action: openLeague) {
                        CompetitionEngagementSummary(model: model, week: week, showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("today-competition-standing")
                }
            } else if dismissedWeek != week.start.timeIntervalSinceReferenceDate {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        HStack(alignment: .top, spacing: DS.Spacing.md) {
                            CompetitionMedal(event: .weeklyActivity, size: 56)
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text("This Week’s Workout League")
                                    .font(.headline)
                                    .accessibilityIdentifier("today-competition-invitation")
                                Text(model.canSubmit && model.connection == .disconnected
                                     ? LocalizedStringKey("Connect Game Center to compete with friends.")
                                     : LocalizedStringKey("Compare this week’s workouts with friends."))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            Button(action: dismissInvitation) {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Dismiss"))
                            .accessibilityIdentifier("today-competition-dismiss")
                        }
                        Button(action: openLeague) {
                            Text("View Workout League")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(theme.accentColor)
                        .accessibilityIdentifier("today-competition-join")
                    }
                }
            }
        }
        .task {
            week = .containing(.now)
            await CompetitionDisplay.onWeekChange { week = .containing(.now) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            week = .containing(.now)
        }
    }

    private func dismissInvitation() {
        dismissedWeek = week.start.timeIntervalSinceReferenceDate
    }

    private func openLeague() {
        NotificationInboxManager.shared.requestNavigation(itemID: UUID().uuidString, route: .competition)
    }
}

/// Displays current-week standings only, using the server-confirmed entry when available.
struct CompetitionEngagementSummary: View {
    let model: CompetitionModel
    let week: CompetitionWeek
    var showsChevron = false

    private var event: CompetitionEvent {
        model.enabledEvents == [.fiveK] ? .fiveK : .weeklyActivity
    }

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            CompetitionMedal(event: event, size: 56)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("This Week’s Workout League").font(.headline)
                if let ranking = model.ranking(event: event, scope: .world, previous: false),
                   ranking.week == week, let entry = ranking.localEntry {
                    Text(verbatim: [event.leagueValue(entry.score), CompetitionDisplay.rank(entry.rank)]
                        .joined(separator: " · "))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .accessibilityIdentifier("competition-engagement-rank")
                    if model.isRefreshing {
                        Text("Updating league standings…").font(.caption).foregroundStyle(.secondary)
                    } else if model.status != .loaded {
                        Text("Last confirmed ranking").font(.caption).foregroundStyle(.secondary)
                    }
                } else if let scores = model.localScores, scores.week == week,
                          let score = scores.score(for: event) {
                    Text("Local score: \(event.leagueValue(score))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    statusText
                } else {
                    statusText
                }
                Text("Ends \(CompetitionDisplay.date(week.end))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var statusText: some View {
        if model.isRefreshing || model.connection == .connecting {
            Text("Updating league standings…")
                .font(.subheadline).foregroundStyle(.secondary)
        } else if model.connection != .connected || model.status == .offline || model.status == .unavailable {
            Text("Ranking unavailable")
                .font(.subheadline).foregroundStyle(.secondary)
        } else if model.localScores?.week == week, model.localScores?.score(for: event) == nil {
            Text("No score yet")
                .font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text("Ranking not yet confirmed")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
