import SwiftUI

/// Frozen, earned-only image input. The poster never includes workout IDs or raw workout metrics.
enum BadgeShareItem {
    case workout(WorkoutCollectionBadge)
    case seasonal(SeasonalMissionOccurrence, SeasonalMissionAward)

    var title: String {
        switch self {
        case .workout(let badge): badge.collectionTitle
        case .seasonal(let occurrence, _): occurrence.definition.badgeTitle.localized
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
        }
    }

    var earnedAt: Date? {
        switch self {
        case .workout(let badge): badge.earnedAt
        case .seasonal(_, let award): award.earnedAt
        }
    }

    var isReconstructedDate: Bool {
        if case .workout(let badge) = self { return badge.isReconstructed }
        return false
    }
}

struct BadgeCollectionShare: Identifiable {
    let id = UUID()
    let title: String
    let items: [BadgeShareItem]
    let capturedAt: Date

    init(title: String, items: [BadgeShareItem], capturedAt: Date = .now) {
        self.title = title
        self.capturedAt = capturedAt
        // Strip internal workout identity before handing data to the image sheet.
        let earned = items.compactMap { item -> BadgeShareItem? in
            switch item {
            case .workout(let badge):
                guard badge.isUnlocked else { return nil }
                return .workout(WorkoutCollectionBadge(id: badge.id, award: badge.award,
                    definition: badge.definition, earnedAt: badge.earnedAt, isUnlocked: true, workoutID: nil,
                    isReconstructed: badge.isReconstructed))
            case .seasonal: return item
            }
        }
        self.items = earned.enumerated().sorted { lhs, rhs in
            let left = lhs.element.earnedAt ?? .distantPast
            let right = rhs.element.earnedAt ?? .distantPast
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map(\.element)
    }

    var displayedDate: Date? { items.count == 1 ? items.first?.earnedAt : capturedAt }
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
                singleBadge(item)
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
            if showsDate, let date = collection.displayedDate {
                VStack(spacing: 2) {
                    if collection.items.count == 1, collection.items.first?.isReconstructedDate == true {
                        Text("Workout History Date")
                    }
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

    private func singleBadge(_ item: BadgeShareItem) -> some View {
        VStack(spacing: isStory ? 18 : 12) {
            Text(verbatim: item.subtitle).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(style.accent).multilineTextAlignment(.center).lineLimit(2)
            artwork(item)
                .frame(width: isStory ? 264 : 215, height: isStory ? 264 : 215)
            Text(verbatim: item.title).font(.system(size: 30, weight: .bold))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            if collection.title != item.title {
                Text(verbatim: collection.title).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(style.ink.opacity(0.70)).multilineTextAlignment(.center).lineLimit(2)
            }
        }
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
                            badgeTile(visible[index])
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

    private func badgeTile(_ item: BadgeShareItem) -> some View {
        VStack(spacing: 4) {
            artwork(item).frame(width: isStory ? 83 : 74, height: isStory ? 83 : 74)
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
        }
    }
}
