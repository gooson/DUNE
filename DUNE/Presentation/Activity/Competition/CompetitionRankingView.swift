import SwiftUI

struct CompetitionRankingView: View {
    let model: CompetitionModel
    let event: CompetitionEvent
    let previous: Bool
    @State private var scope: CompetitionScope
    @State private var loading = false
    private struct Selection: Hashable {
        let entry: CompetitionRank
        let week: CompetitionWeek
        let scope: CompetitionScope
    }
    @State private var selected: Selection?
    @State private var failed = false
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
                } else if model.status == .offline || model.status == .unavailable {
                    CompetitionStatusView(model: model)
                }
                if let ranking {
                    results(ranking)
                } else if !loading && !failed && model.status != .offline && model.status != .unavailable {
                    Text("No rankings available for this round.")
                        .accessibilityIdentifier("competition-ranking-empty")
                }
                if !previous {
                    Button {
                        model.showGameCenter(event: event, challenge: false)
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
        .navigationDestination(item: $selected) { selection in
            if model.connection == .connected,
               !model.canSubmit || !model.publicationAvailable || model.enabledEvents.contains(event) {
                CompetitionRankDetail(entry: selection.entry, event: event, scope: selection.scope, week: selection.week)
            } else {
                ContentUnavailableView("Game Center Disconnected", systemImage: "person.crop.circle.badge.xmark")
            }
        }
        .task(id: scope) {
            loading = false
            failed = false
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
        let result = await model.loadRanking(event: event, scope: requestedScope, previous: previous)
        guard !Task.isCancelled, requestedScope == scope else { return }
        failed = result == nil
        loading = false
    }

    private func select(_ entry: CompetitionRank) {
        guard let ranking else { return }
        selected = Selection(entry: entry, week: ranking.week, scope: scope)
    }

    @ViewBuilder private func results(_ result: CompetitionRanking) -> some View {
        CompetitionPeriod(week: result.week)
        if let mine = result.localEntry {
            StandardCard(padding: 0) {
                rankButton(mine, identifier: "competition-my-rank")
            }
        }
        let leaders = Array(result.entries.prefix(3))
        if leaders.count == 3, !dynamicTypeSize.isAccessibilitySize {
            StandardCard {
                HStack(alignment: .bottom, spacing: DS.Spacing.xs) {
                    podium(leaders[1], height: 50)
                    podium(leaders[0], height: 68)
                    podium(leaders[2], height: 40)
                }
            }
        }
        let showAll = leaders.count < 3 || dynamicTypeSize.isAccessibilitySize
        let rows = result.entries.filter { entry in
            if entry.isLocalPlayer, result.localEntry != nil { return false }
            if showAll { return true }
            if leaders.contains(where: { $0.id == entry.id }) { return false }
            guard let mine = result.localEntry else { return true }
            return abs(entry.rank - mine.rank) <= 2
        }
        if !rows.isEmpty {
            StandardCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(rows) { entry in
                        if entry.id != rows.first?.id {
                            Divider().padding(.horizontal, DS.Spacing.lg)
                        }
                        rankButton(entry, identifier: "competition-rank-\(entry.rank)")
                    }
                }
            }
        } else if result.entries.isEmpty && result.localEntry == nil {
            Text("No rankings available for this round.")
                .accessibilityIdentifier("competition-ranking-empty")
        }
        Text("Updated \(CompetitionDisplay.date(result.updatedAt))")
            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityIdentifier("competition-ranking-updated")
    }

    private func podium(_ entry: CompetitionRank, height: CGFloat) -> some View {
        let color = entry.rank == 1 ? theme.accentColor : DS.Color.activity
        return Button {
            select(entry)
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

    private func rankButton(_ entry: CompetitionRank, identifier: String) -> some View {
        Button { select(entry) } label: {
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

private struct CompetitionRankDetail: View {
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
