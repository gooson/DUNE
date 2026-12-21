import SwiftUI

/// A shared card with two independently tappable routes in each tab's own navigation stack.
struct SeasonalMissionEntryCard: View {
    let model: SeasonalMissionModel
    let entryIdentifier: String
    @Environment(\.appTheme) private var theme
    @State private var workoutBadges: [WorkoutCollectionBadge] = []
    private let universe = BadgeUniverseModel.shared

    private var latestUniverse: BadgeUniverseAward? { universe.awards.values.max { $0.earnedAt < $1.earnedAt } }

    private var workoutCount: Int {
        let byID = Dictionary(universe.definitions.map { ($0.id, $0.legacyKey) }, uniquingKeysWith: { first, _ in first })
        let represented = Set(universe.awards.values.compactMap { byID[$0.badgeID] }.filter { !$0.isEmpty })
        return workoutBadges.filter { !represented.contains($0.id) }.count
    }
    private var latestWorkout: WorkoutCollectionBadge? { workoutBadges.first }
    private var seasonalArtwork: SeasonalMissionOccurrence? {
        if let award = model.latestEarned {
            return award.occurrenceSnapshot ?? model.occurrences(year: award.year).first { $0.id == award.occurrenceID }
        }
        return model.featuredOccurrence
    }

    var body: some View {
        StandardCard(padding: 0) {
            VStack(spacing: 0) {
                NavigationLink(value: SeasonalMissionRoute.collection(.all)) {
                    HStack(spacing: DS.Spacing.md) {
                        collectionArtwork
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Badge Collection").font(.headline)
                            Text(String.localizedStringWithFormat(
                                String(localized: "Badges %lld · Events %lld"),
                                Int64(universe.awards.count + workoutCount), Int64(model.awards.count)
                            ))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(DS.Spacing.lg)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier(entryIdentifier)

                if let occurrence = model.featuredOccurrence {
                    Divider().padding(.horizontal, DS.Spacing.lg)
                    NavigationLink(value: SeasonalMissionRoute.mission(occurrence)) {
                        missionRow(occurrence)
                            .padding(.horizontal, DS.Spacing.lg)
                            .padding(.vertical, DS.Spacing.sm)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("seasonal-mission-active-entry")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seasonal-mission-entry")
        .onAppear(perform: refreshWorkoutBadges)
        .onReceive(NotificationCenter.default.publisher(for: .workoutBadgeCollectionDidChange).receive(on: DispatchQueue.main)) { _ in
            refreshWorkoutBadges()
        }
    }

    private var collectionArtwork: some View {
        ZStack(alignment: .leading) {
            if let seasonalArtwork {
                SeasonalMissionArtworkView(
                    occurrence: seasonalArtwork,
                    artworkVersion: model.awards[seasonalArtwork.id]?.artworkVersion
                )
                .frame(width: 61, height: 61)
                .offset(x: latestWorkout == nil ? 12 : 29)
            }
            if let latestUniverse, let definition = universe.definitions.first(where: { $0.id == latestUniverse.badgeID }) {
                BadgeUniverseArtwork(model: universe, definition: definition, year: latestUniverse.year, unlocked: true)
                    .frame(width: 72, height: 72)
            } else if let latestWorkout {
                WorkoutCollectionBadgeArtwork(badge: latestWorkout)
                    .frame(width: 72, height: 72)
            }
            if latestUniverse == nil && latestWorkout == nil && seasonalArtwork == nil {
                Image(systemName: "seal.fill")
                    .font(.largeTitle).foregroundStyle(theme.accentColor)
                    .frame(width: 72, height: 72)
            }
        }
        .frame(width: 92, height: 76, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func missionRow(_ occurrence: SeasonalMissionOccurrence) -> some View {
        let status = SeasonalMissionDisplayStatus(model: model, occurrence: occurrence)
        let progress = status == .active ? model.progressByID[occurrence.id] : nil
        return HStack(spacing: DS.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) {
                    statusBadge(status)
                    Text(occurrence.definition.title.localized).font(.subheadline.weight(.semibold))
                    if let progress { progressLabel(progress) }
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    statusBadge(status)
                    Text(occurrence.definition.title.localized)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if let progress { progressLabel(progress) }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func statusBadge(_ status: SeasonalMissionDisplayStatus) -> some View {
        Text(status.title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(theme.accentColor)
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xs)
            .background(theme.accentColor.opacity(0.12), in: Capsule())
    }

    private func progressLabel(_ progress: SeasonalMissionProgress) -> some View {
        Text(verbatim: "\(progress.value.formatted(.number.precision(.fractionLength(0...1)))) / \(progress.goal.target.formatted(.number.precision(.fractionLength(0...1)))) \(progress.goal.metric.unitLabel)")
            .font(.caption.monospacedDigit()).foregroundStyle(theme.accentColor)
    }

    private func refreshWorkoutBadges() {
        workoutBadges = PersonalRecordStore.shared.collectionBadges().filter(\.isUnlocked).sorted { lhs, rhs in
            let left = lhs.earnedAt ?? .distantPast
            let right = rhs.earnedAt ?? .distantPast
            return left == right ? lhs.id < rhs.id : left > right
        }
    }
}
