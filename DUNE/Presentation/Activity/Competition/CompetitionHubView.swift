import SwiftUI

/// League screens can be opened from any tab's navigation stack.
enum CompetitionDestination: Hashable {
    case hub
    case score(event: CompetitionEvent)
    case ranking(event: CompetitionEvent, scope: CompetitionScope, previous: Bool)
    case rankDetail(CompetitionRankRoute)
}

/// Resolves the route when its screen is shown, including account and event access checks.
struct CompetitionDestinationView: View {
    let destination: CompetitionDestination
    var canLoadHealthKitData = true

    @ViewBuilder
    var body: some View {
        switch destination {
        case .hub:
            CompetitionHubView(canLoadHealthKitData: canLoadHealthKitData)
        case .score(let event):
            availableDestination(event: event) {
                CompetitionScoreView(model: .shared, event: event)
            }
        case .ranking(let event, let scope, let previous):
            availableDestination(event: event) {
                CompetitionRankingView(model: .shared, event: event, scope: scope, previous: previous)
            }
        case .rankDetail(let route):
            if let entry = route.resolve(in: .shared) {
                CompetitionRankDetail(entry: entry, event: route.event, scope: route.scope, week: route.week)
            } else {
                ContentUnavailableView("Destination Unavailable", systemImage: "person.crop.circle.badge.xmark")
            }
        }
    }

    @ViewBuilder
    private func availableDestination<Content: View>(
        event: CompetitionEvent,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let model = CompetitionModel.shared
        if model.canBrowse(event) {
            content()
        } else {
            ContentUnavailableView("Game Center Disconnected", systemImage: "person.crop.circle.badge.xmark")
        }
    }
}

struct CompetitionEntryCard: View {
    private let model: CompetitionModel

    init(model: CompetitionModel = .shared) {
        self.model = model
    }

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            CompetitionMedal(event: model.summaryEvent, size: 64)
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
        let event = model.summaryEvent
        let ranking = model.ranking(event: event, scope: .world, previous: false)
        if model.connection == .connected, let ranking, let entry = ranking.localEntry, event != .ironTotal || entry.score > 0 {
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

struct CompetitionHubView: View {
    private let model: CompetitionModel
    private let canLoadHealthKitData: Bool
    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var event: CompetitionEvent = .weeklyActivity

    init(model: CompetitionModel = .shared, canLoadHealthKitData: Bool) {
        self.model = model
        self.canLoadHealthKitData = canLoadHealthKitData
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
                        Button("Cancel") { model.cancelConnection() }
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
                    NavigationLink {
                        CompetitionSettingsView()
                    } label: {
                        Label("Sharing Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("competition-settings")
                }
            }
        }
        .task {
            if model.connection != .connected { await model.restoreConnection() }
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
        if model.canSubmit, model.publicationAvailable, !model.canBrowse(event) {
            event = CompetitionEvent.allCases.first(where: model.enabledEvents.contains) ?? .weeklyActivity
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
                        Text("Connect to Game Center to compare weekly activity, 5K times and lifting totals.")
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
            } else if model.hasRememberedConnection {
                Button("Disconnect Game Center") { model.disconnect() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("competition-forget-connection")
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
                (.fiveK, CompetitionEvent.fiveK.leagueTitle, "competition-event-five-k"),
                (.ironTotal, CompetitionEvent.ironTotal.leagueTitle, "competition-event-iron-total")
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
            } else if event == .ironTotal, model.canSubmit {
                scoreLink
                NavigationLink {
                    CompetitionSettingsView(preselectedEvent: .ironTotal)
                } label: {
                    Text("Join Iron Total")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .accessibilityIdentifier("competition-enable")
                Label("Iron Total sharing is off on this iPhone.", systemImage: "lock")
                    .font(.footnote).foregroundStyle(.secondary)
                rankingLinks
                actions
            } else {
                NavigationLink {
                    CompetitionSettingsView()
                } label: {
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
                scoreLink
            }
            rankingLinks
        }
        .frame(maxWidth: .infinity)
    }

    private var scoreLink: some View {
        NavigationLink {
            CompetitionDestinationView(destination: .score(event: event))
        } label: {
            CompetitionScoreCard(event: event, scores: model.localScores, showLink: true, isRefreshing: model.isRefreshing)
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("competition-score")
    }

    private var rankingLinks: some View {
        StandardCard(padding: 0) {
            VStack(spacing: 0) {
                rankLink(.world, icon: "globe", id: "competition-world")
                Divider().padding(.horizontal, DS.Spacing.lg)
                rankLink(.friends, icon: "person.2.fill", id: "competition-friends")
            }
        }
    }

    private func rankLink(
        _ scope: CompetitionScope, icon: String, id: String
    ) -> some View {
        let entry = model.ranking(event: event, scope: scope, previous: false)?.localEntry
        let rank = event != .ironTotal || (canViewEvent && (entry?.score ?? 0) > 0) ? entry?.rank : nil
        return NavigationLink {
            CompetitionDestinationView(destination: .ranking(event: event, scope: scope, previous: false))
        } label: {
            CompetitionRow(title: scope.leagueTitle, icon: icon, value: rank.map(CompetitionDisplay.rank))
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func challengeSubtitle(ready: Bool) -> String {
        if ready { return String(localized: "Invite a friend in Game Center.") }
        if !model.isRefreshing, let scores = model.localScores, (scores.activityPoints ?? 0) <= 0 {
            return String(localized: "No score yet")
        }
        return String(localized: "You can invite a friend once your score syncs.")
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            if event == .weeklyActivity, model.canSubmit, model.publicationAvailable {
                StandardCard(padding: 0) {
                    if model.challengeEnabled {
                        let ready = model.canOpenChallenge
                        Button {
                            model.showGameCenter(event: .weeklyActivity, challenge: true)
                        } label: {
                            CompetitionRow(
                                title: String(localized: "Friend Challenge"), icon: "bolt.fill",
                                subtitle: challengeSubtitle(ready: ready)
                            )
                        }
                        .buttonStyle(CardNavigationButtonStyle())
                        .disabled(!ready)
                        .accessibilityIdentifier("competition-challenge")
                    } else {
                        NavigationLink {
                    CompetitionSettingsView()
                } label: {
                            CompetitionRow(
                                title: String(localized: "Friend Challenge"), icon: "bolt.fill",
                                subtitle: String(localized: "Choose whether to share scores for 1-on-1 challenges.")
                            )
                        }
                        .buttonStyle(CardNavigationButtonStyle())
                        .accessibilityIdentifier("competition-enable-challenge")
                    }
                }
            }
            StandardCard(padding: 0) {
                VStack(spacing: 0) {
                    NavigationLink {
                        CompetitionDestinationView(destination: .ranking(event: event, scope: .world, previous: true))
                    } label: {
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
        NavigationLink {
            SeasonalMissionHubView(model: .shared, initialScope: .workout, canLoadHealthKitData: canLoadHealthKitData)
        } label: {
            CompetitionRow(title: String(localized: "Badge Collection"), icon: "medal.fill")
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("competition-badges")
    }
}
