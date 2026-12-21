import SwiftUI

struct CompetitionEntryCard: View {
    private let model: CompetitionModel

    init(model: CompetitionModel = .shared) {
        self.model = model
    }

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            CompetitionMedal(event: .weeklyActivity, size: 64)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Workout League").font(.headline)
                summary
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var summary: some View {
        let hasOnlyRunRank = model.ranking(event: .weeklyActivity, scope: .world, previous: false)?.localEntry == nil
            && model.ranking(event: .fiveK, scope: .world, previous: false)?.localEntry != nil
        let event: CompetitionEvent = model.enabledEvents == [.fiveK] || hasOnlyRunRank ? .fiveK : .weeklyActivity
        let ranking = model.ranking(event: event, scope: .world, previous: false)
        if model.connection == .connected, let ranking, let entry = ranking.localEntry {
            Text(verbatim: [event.leagueTitle, event.leagueValue(entry.score), CompetitionDisplay.rank(entry.rank)]
                .joined(separator: " · "))
            Text("Ends \(CompetitionDisplay.date(ranking.week.end))")
        } else if model.connection == .connected, model.enabledEvents.contains(event) || !model.publicationAvailable,
                  let scores = model.localScores, scores.week == .containing(.now),
                  let score = scores.score(for: event) {
            Text("Local score: \(event.leagueValue(score))")
        } else {
            Text("Compare this week’s workouts with friends.")
        }
    }
}

private enum CompetitionDestination: Hashable {
    case score, world, friends, previous, settings
}

struct CompetitionHubView: View {
    private let model: CompetitionModel
    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var event: CompetitionEvent = .weeklyActivity

    init(model: CompetitionModel = .shared) {
        self.model = model
    }

    private var isJoining: Bool {
        model.connection == .connected && model.canSubmit && model.publicationAvailable && model.enabledEvents.isEmpty
    }

    private var canViewEvent: Bool {
        !model.canSubmit || !model.publicationAvailable || model.enabledEvents.contains(event)
    }

    var body: some View {
        ScrollView {
            Group {
                switch model.connection {
                case .connected:
                    if isJoining {
                        CompetitionConsentView(model: model, joining: true)
                    } else {
                        league
                    }
                case .connecting:
                    VStack(spacing: DS.Spacing.lg) {
                        ProgressView("Connecting to Game Center…")
                        Button("Cancel") { model.disconnect() }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("competition-cancel")
                    }
                    .padding(DS.Spacing.xxl)
                case .disconnected, .unavailable:
                    connect
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Workout League")
        .toolbar {
            if model.connection == .connected, !isJoining {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.refresh() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isRefreshing)
                    .accessibilityIdentifier("competition-refresh")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: CompetitionDestination.settings) {
                        Label("Sharing Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("competition-settings")
                }
            }
        }
        .navigationDestination(for: CompetitionDestination.self) { route in
            destination(route)
        }
        .task(id: model.connection == .connected) {
            guard model.connection == .connected else { return }
            selectAvailableEvent()
            let last = model.localScores?.updatedAt
                ?? model.ranking(event: event, scope: .world, previous: false)?.updatedAt
            let week = CompetitionWeek.containing(.now)
            let fresh = last.map { $0 >= week.start && $0.timeIntervalSinceNow > -300 } ?? false
            if !fresh && !model.isRefreshing { await model.refresh() }
            await CompetitionDisplay.onWeekChange { await model.refresh() }
        }
        .onChange(of: model.enabledEvents) { _, _ in selectAvailableEvent() }
    }

    private func selectAvailableEvent() {
        if model.canSubmit, model.publicationAvailable, !model.enabledEvents.contains(event) {
            event = model.enabledEvents.contains(.fiveK) ? .fiveK : .weeklyActivity
        }
    }

    @ViewBuilder private func destination(_ route: CompetitionDestination) -> some View {
        if model.connection != .connected {
            ContentUnavailableView("Game Center Disconnected", systemImage: "person.crop.circle.badge.xmark")
        } else if route == .settings {
            ScrollView {
                CompetitionConsentView(model: model, joining: false)
                    .padding(DS.Spacing.lg)
                    .frame(maxWidth: DS.Layout.rootContentMaxWidth)
                    .frame(maxWidth: .infinity)
            }
            .background { DetailWaveBackground() }
            .navigationTitle("Sharing Settings")
        } else if canViewEvent {
            if route == .score {
                CompetitionScoreView(model: model, event: event)
            } else {
                CompetitionRankingView(
                    model: model, event: event,
                    scope: route == .friends ? .friends : .world,
                    previous: route == .previous
                )
            }
        }
    }

    private var connect: some View {
        VStack(spacing: DS.Spacing.lg) {
            HeroCard(tintColor: theme.accentColor) {
                VStack(spacing: DS.Spacing.md) {
                    CompetitionMedal(event: .weeklyActivity, size: 116)
                    if model.connection == .unavailable {
                        Text("Game Center Unavailable").font(DS.Typography.sectionTitle)
                        Text("Check your Game Center sign-in and restrictions in Settings, then try again.")
                            .accessibilityIdentifier("competition-unavailable")
                    } else {
                        Text("A Weekly League With Friends").font(DS.Typography.sectionTitle)
                        Text("Connect to Game Center to compare weekly activity and outdoor 5K times.")
                    }
                }
                .multilineTextAlignment(.center)
            }
            Button {
                Task { await model.connect() }
            } label: {
                Text("Connect to Game Center")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.accentColor)
            .accessibilityIdentifier("competition-connect")
            if model.hasSavedConsent {
                Button("Stop Sharing All Scores") { model.disconnect() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("competition-revoke")
            } else if model.canSubmit && !model.publicationAvailable {
                CompetitionPublicationNotice()
            } else {
                Text("Connecting does not publish your scores.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            badgeLink
        }
    }

    private var league: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            if !model.canSubmit {
                Text("View rankings here. Choose events and publish scores on iPhone.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("competition-read-only")
            } else if !model.publicationAvailable {
                CompetitionPublicationNotice()
            }
            CompetitionTabs(selection: $event, items: [
                (.weeklyActivity, CompetitionEvent.weeklyActivity.leagueTitle, "competition-event-weekly"),
                (.fiveK, CompetitionEvent.fiveK.leagueTitle, "competition-event-five-k")
            ])
            if canViewEvent {
                CompetitionStatusView(model: model)
                let columns = sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.lg))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.lg))
                columns {
                    standings
                    actions
                }
            } else {
                NavigationLink(value: CompetitionDestination.settings) {
                    CompetitionRow(title: String(localized: "Choose Events to Share"), icon: "lock")
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("competition-enable")
                badgeLink
            }
        }
    }

    private var standings: some View {
        VStack(spacing: DS.Spacing.lg) {
            if model.canSubmit {
                NavigationLink(value: CompetitionDestination.score) {
                    CompetitionScoreCard(event: event, scores: model.localScores, showLink: true)
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("competition-score")
            }
            StandardCard(padding: 0) {
                VStack(spacing: 0) {
                    rankLink(.world, route: .world, icon: "globe", id: "competition-world")
                    Divider().padding(.horizontal, DS.Spacing.lg)
                    rankLink(.friends, route: .friends, icon: "person.2.fill", id: "competition-friends")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func rankLink(
        _ scope: CompetitionScope, route: CompetitionDestination, icon: String, id: String
    ) -> some View {
        let rank = model.ranking(event: event, scope: scope, previous: false)?.localEntry?.rank
        return NavigationLink(value: route) {
            CompetitionRow(title: scope.leagueTitle, icon: icon, value: rank.map(CompetitionDisplay.rank))
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier(id)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            if event == .weeklyActivity, model.canSubmit, model.publicationAvailable {
                StandardCard(padding: 0) {
                    Button {
                        model.showGameCenter(event: event, challenge: true)
                    } label: {
                        CompetitionRow(
                            title: String(localized: "Friend Challenge"), icon: "bolt.fill",
                            subtitle: String(localized: "Invite a friend or check results in Game Center.")
                        )
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("competition-challenge")
                }
            }
            StandardCard(padding: 0) {
                VStack(spacing: 0) {
                    NavigationLink(value: CompetitionDestination.previous) {
                        CompetitionRow(title: String(localized: "Previous Results"), icon: "clock")
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("competition-previous")
                    Divider().padding(.horizontal, DS.Spacing.lg)
                    badgeLink
                    Divider().padding(.horizontal, DS.Spacing.lg)
                    Button {
                        model.showGameCenter(event: event, challenge: false)
                    } label: {
                        CompetitionRow(title: String(localized: "Game Center"), icon: "trophy")
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("competition-game-center")
                }
            }
            if let week = model.localScores?.week ?? model.ranking(event: event, scope: .world, previous: false)?.week {
                CompetitionPeriod(week: week)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var badgeLink: some View {
        NavigationLink(value: SeasonalMissionRoute.collection(.workout)) {
            CompetitionRow(title: String(localized: "Badge Collection"), icon: "medal.fill")
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("competition-badges")
    }
}
