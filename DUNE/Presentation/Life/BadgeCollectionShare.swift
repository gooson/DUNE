import SwiftUI

/// Frozen, earned-only image input. The poster never includes workout IDs or raw workout metrics.
enum BadgeShareItem {
    case workout(WorkoutCollectionBadge)
    case seasonal(SeasonalMissionOccurrence, SeasonalMissionAward)
    case universe(BadgeUniverseDefinition, BadgeUniverseAward, BadgeUniverseEvidence?, Bool)

    var title: String {
        switch self {
        case .workout(let badge): badge.collectionTitle
        case .seasonal(let occurrence, _): occurrence.definition.badgeTitle.localized
        case .universe(let definition, _, _, _): definition.titleForDisplay
        }
    }

    var subtitle: String {
        switch self {
        case .workout(let badge): return badge.collectionSource
        case .seasonal(let occurrence, _):
            let edition = String(localized: "\(occurrence.year.formatted(.number.grouping(.never))) Edition")
            if let region = occurrence.definition.regionCode {
                return edition + " · " + SeasonalMissionRegionRow.name(for: region)
            }
            return edition + " · " + String(localized: "World")
        case .universe(let definition, _, _, _): return definition.collectionForDisplay
        }
    }

    var earnedAt: Date? {
        switch self {
        case .workout(let badge): badge.earnedAt
        case .seasonal(_, let award): award.earnedAt
        case .universe(_, let award, _, _): award.earnedAt
        }
    }

    var isReconstructedDate: Bool {
        if case .workout(let badge) = self { return badge.isReconstructed }
        return false
    }
}

/// Display-only evidence frozen when the sheet opens. No raw measurement or workout identity enters the poster.
struct BadgeShareMetric {
    let currentValue: String?
    let firstValue: String?
    let currentDate: Date?
    let recentStairLabel: String?
    let firstEarnedDate: Date?
    let isReconstructed: Bool

    init(badge: WorkoutCollectionBadge) {
        let recent = badge.recentStairValueText
        currentValue = badge.currentValueText ?? recent
        recentStairLabel = recent == nil ? nil : (badge.recentStairIsEstimated ? String(localized: "Estimated Floors") : String(localized: "Recent Stair Workout"))
        firstValue = badge.firstAwardValueText
        currentDate = badge.currentRecord?.date ?? (recent == nil ? nil : badge.latestStairWorkout?.date)
        firstEarnedDate = badge.earnedAt
        isReconstructed = badge.isReconstructed
    }

    init(definition: BadgeUniverseDefinition, award: BadgeUniverseAward, best: BadgeUniverseEvidence?, includesValues: Bool) {
        currentValue = includesValues ? best.map { "\($0.value.formatted()) \(definition.unitForDisplay)" } : nil
        firstValue = includesValues ? "\(award.value.formatted()) \(definition.unitForDisplay)" : nil
        currentDate = best?.date
        recentStairLabel = nil
        firstEarnedDate = award.earnedAt
        isReconstructed = false
    }
}

struct BadgeCollectionShare: Identifiable {
    let id = UUID()
    let title: String
    let items: [BadgeShareItem]
    let metrics: [BadgeShareMetric?]
    let capturedAt: Date

    init(title: String, items: [BadgeShareItem], capturedAt: Date = .now) {
        self.title = title
        self.capturedAt = capturedAt
        // Strip internal workout identity before handing data to the image sheet.
        let earned = items.compactMap { item -> (BadgeShareItem, BadgeShareMetric?)? in
            switch item {
            case .workout(let badge):
                guard badge.isUnlocked else { return nil }
                let metric = BadgeShareMetric(badge: badge)
                let artworkBadge = WorkoutCollectionBadge(id: badge.id, award: badge.award,
                    definition: badge.definition, earnedAt: badge.earnedAt, isUnlocked: true, workoutID: nil,
                    isReconstructed: badge.isReconstructed)
                return (.workout(artworkBadge), metric)
            case .seasonal: return (item, nil)
            case .universe(let definition, let award, let best, let includesValues):
                guard award.badgeID == definition.id, definition.qualifies(award.value) else { return nil }
                let metric = BadgeShareMetric(definition: definition, award: award, best: best, includesValues: includesValues)
                let displayAward = BadgeUniverseAward(id: award.id, badgeID: award.badgeID, year: award.year, earnedAt: award.earnedAt,
                    value: award.value, sourceID: "", ruleVersion: award.ruleVersion, artworkVersion: award.artworkVersion)
                return (.universe(definition, displayAward, nil, false), metric)
            }
        }
        let sorted = earned.enumerated().sorted { lhs, rhs in
            let left = lhs.element.0.earnedAt ?? .distantPast
            let right = rhs.element.0.earnedAt ?? .distantPast
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map(\.element)
        self.items = sorted.map(\.0)
        self.metrics = sorted.map(\.1)
    }

    var displayedDate: Date? {
        guard items.count == 1 else { return capturedAt }
        return items.first?.earnedAt ?? metrics.first.flatMap { $0?.currentDate }
    }
    static func displayLimit(for format: HeroShareFormat) -> Int { format == .story ? 9 : 6 }

    @MainActor
    func render(format: HeroShareFormat, theme: AppTheme, scheme: ColorScheme, showsDate: Bool, showsQR: Bool = false) -> UIImage? {
        guard !items.isEmpty else { return nil }
        let poster = BadgeCollectionSharePoster(collection: self, format: format,
                                                theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
        let renderer = ImageRenderer(content: poster)
        renderer.proposedSize = ProposedViewSize(format.size)
        renderer.scale = 3
        return renderer.uiImage
    }
}

private struct BadgeCollectionSharePoster: View {
    let collection: BadgeCollectionShare
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsDate: Bool
    let showsQR: Bool

    private var style: SocialShareCardStyle { .init(theme: theme, scheme: scheme) }
    private var isStory: Bool { format == .story }
    private var visible: [BadgeShareItem] { Array(collection.items.prefix(BadgeCollectionShare.displayLimit(for: format))) }

    var body: some View {
        VStack(spacing: isStory ? 18 : 10) {
            HStack(spacing: 7) {
                Image("HeroShareAppIcon").resizable().frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                Text(verbatim: "DUNE").font(.system(size: 15, weight: .heavy)).tracking(2)
            }
            .foregroundStyle(style.accent)
            Spacer(minLength: 0)
            if collection.items.count == 1, let item = collection.items.first {
                singleBadge(item, metric: collection.metrics.first ?? nil)
            } else {
                badgeGrid
            }
            Spacer(minLength: 0)
            if showsQR, let qr = UIImage(named: "HeroShareStoreQR") {
                HStack(spacing: 10) {
                    Text("DUNE on the App Store")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer()
                    Image(uiImage: qr).resizable().interpolation(.none)
                        .frame(width: 50, height: 50)
                }
                .foregroundStyle(style.ink)
            }
            if showsDate, collection.items.count > 1, let date = collection.displayedDate {
                VStack(spacing: 2) {
                    Text(date, format: .dateTime.year().month(.abbreviated).day())
                }
                .font(.system(size: 12, weight: .medium)).foregroundStyle(style.ink.opacity(0.64))
            }
        }
        .padding(24)
        .frame(width: format.size.width, height: format.size.height)
        .foregroundStyle(style.ink)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                style.background
                style.artwork(.life, height: isStory ? 275 : 210)
            }
        }
        .environment(\.colorScheme, scheme)
        .environment(\.appTheme, theme)
    }

    private func singleBadge(_ item: BadgeShareItem, metric: BadgeShareMetric?) -> some View {
        let artworkSize: CGFloat = if showsQR {
            isStory ? (metric == nil ? 240 : 206) : (metric == nil ? 185 : 128)
        } else {
            isStory ? 264 : (metric == nil ? 215 : 160)
        }
        return VStack(spacing: isStory ? (showsQR ? 10 : 18) : (metric == nil ? 12 : 6)) {
            Text(verbatim: item.subtitle).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(style.accent).multilineTextAlignment(.center).lineLimit(2)
            artwork(item)
                .frame(width: artworkSize, height: artworkSize)
            Text(verbatim: item.title).font(.system(size: 30, weight: .bold))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            if let label = metric?.recentStairLabel {
                Text(verbatim: label).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(style.ink.opacity(0.70))
            }
            if let value = metric?.currentValue {
                Text(verbatim: value).font(.system(size: isStory ? 44 : 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(style.accent).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("badge-share-current-value")
            }
            if let first = metric?.firstValue, first != metric?.currentValue {
                HStack(spacing: 5) {
                    if metric?.isReconstructed == true {
                        Text("Earliest Recorded Value")
                    } else {
                        Text("Value at First Unlock")
                    }
                    Text(verbatim: first)
                }
                .font(.system(size: 12, weight: .medium)).foregroundStyle(style.ink.opacity(0.70))
                .lineLimit(1).minimumScaleFactor(0.7)
            }
            if collection.title != item.title {
                Text(verbatim: collection.title).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(style.ink.opacity(0.70)).multilineTextAlignment(.center).lineLimit(2)
            }
            if showsDate {
                if let date = metric?.currentDate {
                    dateLine(metric?.recentStairLabel == nil ? "Record Date" : "Recent Stair Workout", date: date)
                }
                if let date = metric?.firstEarnedDate {
                    if metric?.isReconstructed == true {
                        dateLine("Workout History Date", date: date)
                    } else {
                        dateLine("First Earned", date: date)
                    }
                } else if metric == nil, let date = item.earnedAt {
                    Text(date, format: .dateTime.year().month(.abbreviated).day())
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(style.ink.opacity(0.64))
                }
            }
        }
    }

    private func dateLine(_ label: LocalizedStringKey, date: Date) -> some View {
        HStack(spacing: 5) {
            Text(label)
            Text(date, format: .dateTime.year().month(.abbreviated).day())
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(style.ink.opacity(0.64))
    }

    private var badgeGrid: some View {
        VStack(spacing: isStory ? 14 : 10) {
            Text(verbatim: collection.title).font(.system(size: 28, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            Text("\(collection.items.count) badges earned")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(style.accent)
            Grid(horizontalSpacing: 8, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: visible.count, by: 3)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + 3, visible.count), id: \.self) { index in
                            badgeTile(visible[index], metric: collection.metrics[index])
                        }
                        ForEach(min(start + 3, visible.count)..<(start + 3), id: \.self) { _ in
                            Color.clear.frame(width: 92, height: 1)
                        }
                    }
                }
            }
            if collection.items.count > visible.count {
                Text("+\(collection.items.count - visible.count) more earned badges")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(style.ink.opacity(0.65))
            }
        }
    }

    private func badgeTile(_ item: BadgeShareItem, metric: BadgeShareMetric?) -> some View {
        let artworkSize: CGFloat = showsQR ? (isStory ? 75 : 65) : (isStory ? 83 : 74)
        return VStack(spacing: 4) {
            artwork(item).frame(width: artworkSize, height: artworkSize)
            if let value = metric?.currentValue {
                Text(verbatim: (metric?.recentStairLabel.map { $0 + " · " } ?? "") + value).font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(style.accent).lineLimit(1).minimumScaleFactor(0.65)
            }
            Text(verbatim: item.title)
                .font(.system(size: 10, weight: .semibold)).lineLimit(2)
                .minimumScaleFactor(0.7).multilineTextAlignment(.center)
                .frame(height: 26)
        }
        .frame(width: 92)
    }

    @ViewBuilder
    private func artwork(_ item: BadgeShareItem) -> some View {
        switch item {
        case .workout(let badge): WorkoutCollectionBadgeArtwork(badge: badge)
        case .seasonal(let occurrence, let award):
            SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: award.artworkVersion)
        case .universe(let definition, let award, _, _):
            BadgeUniverseArtwork(model: .shared, definition: definition, year: award.year, unlocked: true)
        }
    }
}
