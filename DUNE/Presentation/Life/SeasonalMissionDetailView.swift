import SwiftUI

struct SeasonalMissionDetailView: View {
    let model: SeasonalMissionModel
    let occurrence: SeasonalMissionOccurrence
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var showingAward = false
    @State private var sharingBadge: BadgeCollectionShare?
    private let displayEnd: Date
    private let returnsToCollection: Bool

    init(model: SeasonalMissionModel, occurrence: SeasonalMissionOccurrence, returnsToCollection: Bool = true) {
        self.model = model
        self.occurrence = occurrence
        self.returnsToCollection = returnsToCollection
        displayEnd = occurrence.end.addingTimeInterval(-1)
    }

    private var status: SeasonalMissionDisplayStatus { .init(model: model, occurrence: occurrence) }
    private var award: SeasonalMissionAward? { model.awards[occurrence.id] }
    private var progress: SeasonalMissionProgress? { model.progressByID[occurrence.id] }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.xl) {
                VStack(spacing: DS.Spacing.sm) {
                    Text(occurrence.definition.title.localized)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("\(occurrence.year.formatted(.number.grouping(.never))) Edition")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let region = occurrence.definition.regionCode {
                        Text(SeasonalMissionRegionRow.name(for: region))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: award?.artworkVersion)
                    .frame(maxWidth: 300)
                    .accessibilityIdentifier("seasonal-detail-artwork")
                VStack(spacing: DS.Spacing.sm) {
                    Text(status.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accentColor)
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.vertical, DS.Spacing.xs)
                        .background(theme.accentColor.opacity(0.12), in: Capsule())
                        .accessibilityIdentifier("seasonal-detail-status")
                    Text(occurrence.definition.badgeTitle.localized)
                        .font(.title.bold()).multilineTextAlignment(.center)
                }
                progressCard
                if let award {
                    awardSnapshot(award)
                    Button {
                        showingAward = true
                    } label: {
                        Label("Reveal Badge", systemImage: "sparkles")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accentColor)
                    .accessibilityIdentifier("seasonal-reveal-badge")
                    Button(returnsToCollection ? String(localized: "Back to Collection") : String(localized: "Done")) { dismiss() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("seasonal-return-to-collection")
                }
                Text("Eligible records are counted automatically during the mission period.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.refreshLastEvidence() }
        .background { DetailWaveBackground() }
        .navigationTitle("Limited-Time Mission")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("seasonal-mission-detail")
        .toolbar {
            if let award {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sharingBadge = BadgeCollectionShare(title: occurrence.definition.badgeTitle.localized,
                                                            items: [.seasonal(occurrence, award)])
                    } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Share Badge")
                    .accessibilityIdentifier("badge-detail-share")
                }
            }
        }
        .onChange(of: award?.earnedAt) { oldValue, newValue in
            if oldValue == nil, newValue != nil { showingAward = true }
        }
        .sheet(item: $sharingBadge) { snapshot in
            ShareImageSheet(source: .badges(snapshot), title: snapshot.title)
        }
        .sheet(isPresented: $showingAward) {
            if let award {
                SeasonalMissionAwardView(occurrence: occurrence, award: award)
            }
        }
    }

    private var progressCard: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(occurrence.definition.missionText.localized)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                (
                    Text(occurrence.start, format: .dateTime.year().month(.abbreviated).day())
                    + Text(verbatim: " – ")
                    + Text(displayEnd, format: .dateTime.year().month(.abbreviated).day())
                )
                .font(.subheadline).foregroundStyle(.secondary)
                .accessibilityIdentifier("seasonal-mission-period")
                progressContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var progressContent: some View {
        if let award {
            SeasonalMissionProgressValue(value: award.value, target: award.target, metric: award.metric)
            ProgressView(value: 1).tint(theme.accentColor)
        } else {
            switch status {
            case .upcoming:
                Text("Records will count when this mission begins.")
                    .font(.subheadline).foregroundStyle(.secondary)
            case .checking:
                HStack(spacing: DS.Spacing.sm) {
                    if model.isRefreshing { ProgressView() }
                    Text("Checking Records").font(.headline)
                }
                Text("Progress updates after eligible records arrive.")
                    .font(.subheadline).foregroundStyle(.secondary)
            case .active, .ended, .earned:
                if let progress {
                    SeasonalMissionProgressValue(value: progress.value, target: progress.goal.target, metric: progress.goal.metric)
                    ProgressView(value: progress.ratio).tint(theme.accentColor)
                } else if status != .ended {
                    Text("Records are not available yet.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if status == .ended {
                    Text("This mission has ended.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func awardSnapshot(_ award: SeasonalMissionAward) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Label("Award Record", systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(theme.accentColor)
                Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                    .font(.subheadline)
                Text("The result recorded when you earned this badge is preserved.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("seasonal-award-snapshot")
    }
}

private struct SeasonalMissionProgressValue: View {
    let value: Double
    let target: Double
    let metric: SeasonalMissionMetric
    @Environment(\.appTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                currentValue
                targetValue
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                currentValue
                targetValue
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("seasonal-mission-progress")
    }

    private var currentValue: some View {
        Text(value.formatted(.number.precision(.fractionLength(0...1))))
            .font(.largeTitle.bold()).foregroundStyle(theme.accentColor)
    }

    private var targetValue: some View {
        Text(verbatim: "/ \(target.formatted(.number.precision(.fractionLength(0...1)))) \(metric.unitLabel)")
            .font(.subheadline).foregroundStyle(.secondary)
    }
}

struct SeasonalMissionAwardView: View {
    let occurrence: SeasonalMissionOccurrence
    let award: SeasonalMissionAward
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    Text("Badge Earned").font(.largeTitle.bold())
                    SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: award.artworkVersion)
                        .frame(maxWidth: 320)
                        .scaleEffect(revealed || reduceMotion ? 1 : 0.75)
                        .opacity(revealed || reduceMotion ? 1 : 0)
                    Text(occurrence.definition.badgeTitle.localized)
                        .font(.title.bold()).multilineTextAlignment(.center)
                    Text(occurrence.definition.title.localized)
                        .font(.headline).foregroundStyle(.secondary)
                    Text("\(award.year.formatted(.number.grouping(.never))) Edition")
                        .font(.subheadline).foregroundStyle(theme.accentColor)
                    Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day())
                        .font(.subheadline).foregroundStyle(.secondary)
                    SeasonalMissionProgressValue(value: award.value, target: award.target, metric: award.metric)
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(theme.accentColor)
                        .controlSize(.large)
                        .accessibilityIdentifier("seasonal-award-done")
                }
                .padding(DS.Spacing.xxl)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background { SheetWaveBackground() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("seasonal-award-reveal")
        .task {
            if reduceMotion {
                revealed = true
            } else {
                withAnimation(.spring(duration: 0.55, bounce: 0.12)) { revealed = true }
            }
        }
    }
}
