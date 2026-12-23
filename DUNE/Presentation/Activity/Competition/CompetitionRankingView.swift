import SwiftUI

/// A window's navigation path must never retain a player's nickname or score.
/// Row identifiers are local to a ranking and can recur after a different account signs in.
struct CompetitionRankRoute: Hashable {
    let generation: UUID
    let entryID: String
    let event: CompetitionEvent
    let scope: CompetitionScope
    let previous: Bool
    let week: CompetitionWeek

    @MainActor
    func resolve(in model: CompetitionModel) -> CompetitionRank? {
        guard generation == model.generation, model.canBrowse(event),
              let ranking = model.ranking(event: event, scope: scope, previous: previous),
              ranking.week == week else { return nil }
        if let mine = ranking.localEntry, mine.id == entryID { return mine }
        return ranking.entries.first { $0.id == entryID }
    }
}

struct CompetitionRankingView: View {
    let model: CompetitionModel
    let event: CompetitionEvent
    let previous: Bool
    @State private var scope: CompetitionScope
    @State private var loading = false
    @State private var externalOpenFailed = false
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(model: CompetitionModel, event: CompetitionEvent, scope: CompetitionScope, previous: Bool) {
        self.model = model
        self.event = event
        self.previous = previous
        _scope = State(initialValue: scope)
    }

    private var ranking: CompetitionRanking? {
        model.ranking(event: event, scope: scope, previous: previous)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(event.leagueTitle).font(DS.Typography.sectionTitle)
                if event == .ironTotal {
                    Text("Self-reported sets").font(.footnote).foregroundStyle(.secondary)
                }
                CompetitionTabs(selection: $scope, items: [
                    (.world, String(localized: "Worldwide"), "competition-scope-world"),
                    (.friends, String(localized: "Friends"), "competition-scope-friends")
                ])
                if scope == .friends {
                    Text("The friends filter does not make scores private.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if loading {
                    ProgressView("Updating rankings…")
                } else if let failure = model.rankingFailure(event: event, scope: scope, previous: previous) {
                    CompetitionStatusView(model: model, statusOverride: failure)
                } else if externalOpenFailed || (ranking == nil && model.connection != .connected) {
                    CompetitionStatusView(model: model, statusOverride: .unavailable)
                }
                if let ranking {
                    results(ranking)
                }
                if !previous {
                    Button {
                        externalOpenFailed = !model.showGameCenter(event: event, challenge: false, reportFailure: false)
                    } label: {
                        Text("View Global Rankings in Game Center")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .tint(theme.accentColor)
                    .accessibilityIdentifier("competition-leaderboard-open")
                }
                Text(event.leagueRules)
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle(previous ? String(localized: "Previous Results") : String(localized: "Rankings"))
        .task(id: scope) {
            loading = false
            externalOpenFailed = false
            if ranking == nil || (previous && (ranking?.updatedAt ?? .distantPast) < CompetitionWeek.containing(.now).start) {
                await reload()
            }
            await CompetitionDisplay.onWeekChange { await reload() }
        }
        .refreshable { await reload() }
    }

    private func reload() async {
        guard !loading else { return }
        loading = true
        let requestedScope = scope
        _ = await model.loadRanking(event: event, scope: requestedScope, previous: previous)
        guard !Task.isCancelled, requestedScope == scope else { return }
        loading = false
    }

    @ViewBuilder private func results(_ result: CompetitionRanking) -> some View {
        CompetitionPeriod(week: result.week)
        let entries = result.entries.filter { event != .ironTotal || $0.score > 0 }
        let localEntry = result.localEntry.flatMap { event != .ironTotal || $0.score > 0 ? $0 : nil }
        if let mine = localEntry {
            StandardCard(padding: 0) {
                rankLink(mine, week: result.week, identifier: "competition-my-rank")
            }
        }
        let leaders = Array(entries.prefix(3))
        if leaders.count == 3, !dynamicTypeSize.isAccessibilitySize {
            StandardCard {
                HStack(alignment: .bottom, spacing: DS.Spacing.xs) {
                    podium(leaders[1], week: result.week, height: 50)
                    podium(leaders[0], week: result.week, height: 68)
                    podium(leaders[2], week: result.week, height: 40)
                }
            }
        }
        let showAll = leaders.count < 3 || dynamicTypeSize.isAccessibilitySize
        let rows = entries.filter { entry in
            if entry.isLocalPlayer, localEntry != nil { return false }
            if showAll { return true }
            if leaders.contains(where: { $0.id == entry.id }) { return false }
            guard let mine = localEntry else { return true }
            return abs(entry.rank - mine.rank) <= 2
        }
        if !rows.isEmpty {
            StandardCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(rows) { entry in
                        if entry.id != rows.first?.id {
                            Divider().padding(.horizontal, DS.Spacing.lg)
                        }
                        rankLink(entry, week: result.week, identifier: "competition-rank-\(entry.rank)")
                    }
                }
            }
        } else if entries.isEmpty && localEntry == nil {
            Text("No rankings available for this round.")
                .accessibilityIdentifier("competition-ranking-empty")
        }
        Text("Updated \(CompetitionDisplay.date(result.updatedAt))")
            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityIdentifier("competition-ranking-updated")
    }

    private func detailRoute(_ entry: CompetitionRank, week: CompetitionWeek) -> CompetitionDestination {
        .rankDetail(CompetitionRankRoute(
            generation: model.generation, entryID: entry.id, event: event,
            scope: scope, previous: previous, week: week
        ))
    }

    private func podium(_ entry: CompetitionRank, week: CompetitionWeek, height: CGFloat) -> some View {
        let color = entry.rank == 1 ? theme.accentColor : DS.Color.activity
        return NavigationLink {
            CompetitionDestinationView(destination: detailRoute(entry, week: week))
        } label: {
            VStack(spacing: DS.Spacing.sm) {
                if entry.rank == 1 {
                    Image(systemName: "crown.fill").foregroundStyle(color).accessibilityHidden(true)
                }
                CompetitionAvatar(entry: entry, size: entry.rank == 1 ? 62 : 48)
                Text(entry.nickname)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1).truncationMode(.tail)
                Text(event.leagueValue(entry.score)).font(.caption.bold().monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(verbatim: entry.rank.formattedWithSeparator)
                    .font(DS.Typography.cardScore)
                    .accessibilityLabel(CompetitionDisplay.rank(entry.rank))
                    .frame(maxWidth: .infinity, minHeight: height)
                    .background(
                        color.opacity(DS.Opacity.border).gradient,
                        in: RoundedRectangle(cornerRadius: DS.Radius.md)
                    )
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("competition-rank-\(entry.rank)")
    }

    private func rankLink(_ entry: CompetitionRank, week: CompetitionWeek, identifier: String) -> some View {
        NavigationLink {
            CompetitionDestinationView(destination: detailRoute(entry, week: week))
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                CompetitionAvatar(entry: entry, size: 34)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(entry.isLocalPlayer ? String(localized: "My Rank") : entry.nickname)
                        .font(.headline).lineLimit(2)
                    Text(CompetitionDisplay.rank(entry.rank))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(event.leagueValue(entry.score))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(entry.isLocalPlayer ? theme.accentColor : Color.primary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .padding(.vertical, DS.Spacing.sm)
            .padding(.horizontal, DS.Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

private struct CompetitionAvatar: View {
    let entry: CompetitionRank
    let size: CGFloat
    @Environment(\.appTheme) private var theme

    var body: some View {
        let color = entry.isLocalPlayer ? theme.accentColor : DS.Color.activity
        Text(verbatim: String(entry.nickname.prefix(1)).uppercased())
            .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
            .lineLimit(1)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(DS.Opacity.border).gradient, in: Circle())
            .overlay { Circle().strokeBorder(color, lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

struct CompetitionRankDetail: View {
    let entry: CompetitionRank
    let event: CompetitionEvent
    let scope: CompetitionScope
    let week: CompetitionWeek
    @Environment(\.appTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                HeroCard(tintColor: theme.accentColor) {
                    VStack(spacing: DS.Spacing.md) {
                        CompetitionAvatar(entry: entry, size: 84)
                        Text(entry.nickname).font(.title2.bold())
                        Text(verbatim: event.leagueTitle + " · " + scope.leagueTitle)
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text(CompetitionDisplay.rank(entry.rank))
                            .font(DS.Typography.heroScore).foregroundStyle(theme.accentColor)
                        Text(event.leagueValue(entry.score)).font(DS.Typography.cardScore)
                    }
                    .multilineTextAlignment(.center)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("competition-rank-detail")
                CompetitionPeriod(week: week)
                Text(event.leagueRules).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Rank Details")
    }
}
