import SwiftUI

enum BadgeGrandPosterStyle: String, CaseIterable, Hashable, Sendable {
    case standard, crown, hall
}

/// Frozen, earned-only image input. The poster never includes workout IDs or raw workout metrics.
enum BadgeShareItem: Sendable {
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

    @MainActor @ViewBuilder
    var artwork: some View {
        switch self {
        case .workout(let badge): WorkoutCollectionBadgeArtwork(badge: badge)
        case .seasonal(let occurrence, let award):
            SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: award.artworkVersion)
        case .universe(let definition, let award, _, _):
            BadgeUniverseArtwork(model: .shared, definition: definition, year: award.year, unlocked: true)
        }
    }
}

/// A poster can combine visually identical medals without altering earned records.
struct BadgePosterGroup {
    enum Identity: Hashable {
        case workout(String, String?)
        case seasonal(String, Int, Int)
        case universe(BadgeUniverseArtwork.ShareIdentity)
    }

    let item: BadgeShareItem
    var count = 1
    var showsEngraving = true

    @MainActor
    func identity(includeEngraving: Bool) -> Identity {
        switch item {
        case .workout(let badge):
            let artwork = WorkoutMedalArtwork.collection(badge)
            return .workout(artwork.image, includeEngraving ? artwork.plaque : nil)
        case .seasonal(let occurrence, let award):
            return .seasonal(occurrence.definition.id, occurrence.year, award.artworkVersion)
        case .universe(let definition, let award, _, _):
            let artwork = BadgeUniverseArtwork(model: .shared, definition: definition, year: award.year, unlocked: true)
            return .universe(artwork.shareIdentity(includeEngraving: includeEngraving))
        }
    }

    @MainActor @ViewBuilder
    func artwork(size: CGFloat) -> some View {
        switch item {
        case .workout(let badge):
            WorkoutBadgeMedalArtwork(artwork: .collection(badge), isUnlocked: true, diameter: size,
                                     showsPlaque: showsEngraving)
        case .universe(let definition, let award, _, _):
            BadgeUniverseArtwork(model: .shared, definition: definition, year: award.year, unlocked: true,
                                 showsEngraving: showsEngraving)
        case .seasonal:
            item.artwork
        }
    }
}

/// Display-only evidence frozen when the sheet opens. No raw measurement or workout identity enters the poster.
struct BadgeShareMetric: Sendable {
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
        currentValue = includesValues ? best.map { definition.valueForDisplay($0.value) } : nil
        firstValue = includesValues ? definition.valueForDisplay(award.value) : nil
        currentDate = best?.date
        recentStairLabel = nil
        firstEarnedDate = award.earnedAt
        isReconstructed = false
    }
}

struct BadgeCollectionShare: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let items: [BadgeShareItem]
    let metrics: [BadgeShareMetric?]
    let capturedAt: Date
    let supportsGrandPoster: Bool

    init(title: String, items: [BadgeShareItem], capturedAt: Date = .now, isCollection: Bool = false) {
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
        supportsGrandPoster = isCollection || sorted.count > 1
    }

    var displayedDate: Date? {
        guard !supportsGrandPoster, items.count == 1 else { return capturedAt }
        return items.first?.earnedAt ?? metrics.first.flatMap { $0?.currentDate }
    }
    static func displayLimit(for format: HeroShareFormat) -> Int { format == .story ? 9 : 6 }

    static let grandPosterCapacity = 96

    /// Preserve numbered engravings when possible. For large collections, combine the same
    /// sculpture across thresholds and replace its engraving with the group's earned count.
    @MainActor
    func posterGroups() -> [BadgePosterGroup] {
        let exact = Self.merge(items.map { BadgePosterGroup(item: $0) }, includeEngraving: true)
        guard exact.count > Self.grandPosterCapacity else { return exact }
        return Self.merge(exact, includeEngraving: false)
    }

    @MainActor
    private static func merge(_ input: [BadgePosterGroup], includeEngraving: Bool) -> [BadgePosterGroup] {
        var groups: [BadgePosterGroup] = []
        var indices: [BadgePosterGroup.Identity: Int] = [:]
        for group in input {
            let identity = group.identity(includeEngraving: includeEngraving)
            if let index = indices[identity] {
                groups[index].count += group.count
                if !includeEngraving { groups[index].showsEngraving = false }
            } else {
                indices[identity] = groups.count
                groups.append(group)
            }
        }
        return groups
    }

    @MainActor
    func render(
        format: HeroShareFormat, theme: AppTheme, scheme: ColorScheme, showsDate: Bool, showsQR: Bool = false,
        style: BadgeGrandPosterStyle = .standard
    ) -> UIImage? {
        guard !items.isEmpty else { return nil }
        if style != .standard {
            let groups = posterGroups()
            let overflow = groups.count > Self.grandPosterCapacity
            let visible = Array(groups.prefix(overflow ? Self.grandPosterCapacity - 1 : Self.grandPosterCapacity))
            let remaining = groups.dropFirst(visible.count).reduce(0) { $0 + $1.count }
            let poster = BadgeGrandCollectionPoster(
                collection: self, format: format, theme: theme, scheme: scheme,
                showsDate: showsDate, showsQR: showsQR, style: style, groups: visible, remaining: remaining
            )
            let renderer = ImageRenderer(content: poster)
            renderer.proposedSize = ProposedViewSize(format.size)
            renderer.scale = 3
            renderer.isOpaque = true
            return renderer.uiImage
        }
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
            if !collection.supportsGrandPoster, collection.items.count == 1, let item = collection.items.first {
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
            if showsDate, collection.supportsGrandPoster, let date = collection.displayedDate {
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
            item.artwork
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
            item.artwork.frame(width: artworkSize, height: artworkSize)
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

}

/// Geometry is in export pixels, including each original medal's transparent margin.
struct BadgeGrandPosterLayout {
    struct Medal: Identifiable {
        let id: Int
        let center: CGPoint
        var size: CGFloat
        let glints: Bool
        var frame: CGRect { CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size) }
    }

    struct Rail {
        let y: CGFloat
        let halfWidth: CGFloat
        let medals: Range<Int>
    }

    let story: Bool
    let height: CGFloat
    let center: CGPoint
    let crest: CGPoint
    let heart: CGFloat
    private(set) var medals: [Medal] = []
    private(set) var rails: [Rail] = []

    init(range: Range<Int>, format: HeroShareFormat, style: BadgeGrandPosterStyle) {
        story = format == .story
        height = format.size.height * 3
        center = CGPoint(x: 540, y: story ? 904 : 663)
        let count = range.count
        if style == .hall {
            crest = CGPoint(x: 540, y: story ? 363 : 197)
            heart = 0
            hang(range)
        } else {
            crest = CGPoint(x: 540, y: center.y + (count == 1 ? 203 : 0))
            heart = count == 1 ? 132 : count <= 12 ? 183 : count <= 32 ? 151 : count <= 60 ? 112 : 93
            surround(range)
        }
    }

    /// Allocate partial rings in proportion to their circumferences.
    private mutating func surround(_ range: Range<Int>) {
        if range.count == 1 {
            medals = [Medal(id: range.lowerBound, center: CGPoint(x: 540, y: center.y - 140), size: 380, glints: true)]
            return
        }
        let radii: [CGFloat]
        switch range.count {
        case ...12: radii = [320]
        case ...32: radii = [234, 399]
        case ...60: radii = [180, 301, 422]
        default: radii = [144, 239, 334, 429]
        }
        var fraction: CGFloat = 0
        let total = radii.reduce(0, +)
        for (ring, radius) in radii.enumerated() {
            fraction += radius
            let end = Int((CGFloat(range.count) * fraction / total).rounded())
            let count = end - medals.count
            let size: CGFloat = switch radii.count {
            case 1: range.count <= 8 ? 214 : 165
            case 2: ring == 0 ? 120 : 124
            case 3: 91
            default: 70
            }
            let phase: CGFloat = count == 2 ? 0.5 : ring == 0 ? 0 : 0.5
            for i in 0..<count {
                let angle = 2 * CGFloat.pi * (CGFloat(i) + phase) / CGFloat(count)
                let point = CGPoint(x: 540 + radius * sin(angle), y: center.y - radius * cos(angle))
                medals.append(Medal(id: range.lowerBound + medals.count, center: point, size: size, glints: i % 5 == 0))
            }
        }
        // A square plaque can extend beyond the circular enamel on diagonal neighbours.
        for i in medals.indices {
            for j in 0..<i where medals[i].frame.intersects(medals[j].frame) {
                let a = medals[i].center, b = medals[j].center
                let limit = max(abs(a.x - b.x), abs(a.y - b.y)) - 1
                medals[i].size = min(medals[i].size, limit)
                medals[j].size = min(medals[j].size, limit)
            }
        }
    }

    private mutating func hang(_ range: Range<Int>) {
        let weights: [Int] = switch range.count {
        case ...2: [1]
        case ...6: [2, 3]
        case ...11: [1, 3, 4]
        case ...20: [2, 4, 6, 8]
        case ...32: [3, 5, 7, 8, 9]
        case ...48: [4, 6, 8, 10, 10, 10]
        case ...64: [4, 6, 8, 10, 12, 12, 12]
        case ...80: [6, 8, 10, 10, 10, 12, 12, 12]
        default: [6, 8, 10, 12, 12, 12, 12, 12, 12]
        }
        let top: CGFloat = story ? 504 : 300
        let available = height - top - (story ? 333 : 206)
        let step = min(540, available / CGFloat(weights.count))
        let start = top + (available - step * CGFloat(weights.count)) / 2
        var accumulated = 0
        let total = weights.reduce(0, +)
        for (row, weight) in weights.enumerated() {
            accumulated += weight
            let end = (range.count * accumulated + total / 2) / total
            let count = end - medals.count
            let y = start + (CGFloat(row) + 0.5) * step
            let pitch = min(818 / CGFloat(count), step * 1.15)
            let size = min(step * 0.83, pitch * 0.96)
            rails.append(Rail(y: y - step * 0.49, halfWidth: max(205, CGFloat(count) * pitch / 2), medals: medals.count..<end))
            for i in 0..<count {
                let x = 540 + pitch * (CGFloat(i) - CGFloat(count - 1) / 2)
                let point = CGPoint(x: x, y: y + size * 0.08)
                medals.append(Medal(id: range.lowerBound + medals.count, center: point, size: size, glints: i == row % count))
            }
        }
    }
}

/// Keep the approved desert engraving and use the selected edition's full palette for every other theme.
private struct GrandPosterPalette {
    let dark: Bool
    let isDesert: Bool
    let ground: Color
    let surface: Color
    let ink: Color
    let accent: Color
    let rim: Color
    let hero: Color
    let highlight: Color
    let atmosphere: UIImage?

    @MainActor
    init(theme: AppTheme, scheme: ColorScheme) {
        dark = scheme == .dark
        isDesert = theme == .desertWarm
        let edition = ArtistThemeEdition.forTheme(theme)
        let shareStyle = SocialShareCardStyle(theme: theme, scheme: scheme)
        accent = shareStyle.accent
        if isDesert {
            ground = BadgeRevealPalette.ground
            surface = BadgeRevealPalette.gold.mix(with: .white, by: 0.68)
            ink = dark ? BadgeRevealPalette.gold : BadgeRevealPalette.bronze.mix(with: .black, by: 0.5)
            rim = BadgeRevealPalette.bronze
            hero = BadgeRevealPalette.enamel
            highlight = BadgeRevealPalette.gold
            atmosphere = nil
        } else {
            ground = edition?.ground(for: scheme) ?? shareStyle.backgroundColor
            surface = shareStyle.backgroundColor
            ink = shareStyle.ink
            rim = edition?.rim(for: scheme) ?? theme.bronzeColor
            hero = edition?.hero ?? theme.duskColor
            highlight = edition?.highlight ?? theme.accentColor
            atmosphere = edition?.artwork(for: .life, scheme: scheme).poster
        }
    }

    var engravingHigh: Color {
        if isDesert {
            return dark ? highlight : highlight.mix(with: rim, by: 0.5)
        }
        return dark ? highlight.mix(with: accent, by: 0.35) : accent
    }

    var engravingLow: Color {
        if isDesert { return dark ? rim : ink }
        return dark ? accent.mix(with: ground, by: 0.45) : ink
    }

    var skyColors: [Color] {
        if isDesert {
            let honey = highlight.mix(with: rim, by: 0.22)
            let dusk = ground.mix(with: rim, by: 0.35)
            let blue = ground.mix(with: hero, by: 0.35)
            return dark ? [ground.mix(with: .black, by: 0.45), blue, ground, blue, dusk]
                        : [honey, surface, surface, highlight, honey]
        }
        if dark {
            return [ground.mix(with: .black, by: 0.35), surface.mix(with: accent, by: 0.36),
                    ground.mix(with: hero, by: 0.45), surface.mix(with: accent, by: 0.42), hero]
        }
        return [ground.mix(with: accent, by: 0.32), surface.mix(with: accent, by: 0.10),
                surface, ground.mix(with: accent, by: 0.27), ground.mix(with: rim, by: 0.48)]
    }

    var ridgeColors: [Color] {
        if isDesert {
            let honey = highlight.mix(with: rim, by: 0.22)
            let dusk = ground.mix(with: rim, by: 0.35)
            return dark ? [rim, dusk, accent.mix(with: ground, by: 0.8), ground, ground.mix(with: .black, by: 0.5)]
                        : [honey, accent.mix(with: honey, by: 0.7), honey, highlight, surface]
        }
        return dark ? [accent.mix(with: ground, by: 0.35), hero, rim.mix(with: ground, by: 0.40), surface, ground]
                    : [accent.mix(with: surface, by: 0.24), rim.mix(with: accent, by: 0.30),
                       ground.mix(with: accent, by: 0.40), rim, surface]
    }

    var crestBase: Color {
        if isDesert {
            return dark ? ground.mix(with: .black, by: 0.52) : highlight.mix(with: .white, by: 0.64)
        }
        return dark ? ground.mix(with: .black, by: 0.30) : surface.mix(with: accent, by: 0.16)
    }

    var skyGlow: Color { dark ? hero.opacity(0.55) : surface.opacity(0.72) }
    var centerGlow: Color { dark ? ground.opacity(0.85) : surface.opacity(0.65) }
    var footerGlow: Color { dark ? ground.opacity(0.85) : surface.opacity(0.86) }

    func ribbon(row: Int) -> Gradient {
        if isDesert {
            let fabrics = [DS.Color.weatherNight, DS.Color.activityCombat, DS.Color.activityWater, DS.Color.sleep]
            let silk = fabrics[row % fabrics.count].mix(with: ground, by: 0.57)
            return Gradient(colors: [silk, rim, silk, silk, silk, rim, silk])
        }
        let fabrics = [hero, accent, rim, highlight]
        let silk = fabrics[row % fabrics.count].mix(with: dark ? ground : ink, by: 0.42)
        return Gradient(colors: [silk, engravingHigh, silk, silk, silk, engravingHigh, silk])
    }
}

struct BadgeGrandCollectionPoster: View {
    let collection: BadgeCollectionShare
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsDate: Bool
    let showsQR: Bool
    let style: BadgeGrandPosterStyle
    let groups: [BadgePosterGroup]
    let remaining: Int

    private var story: Bool { format == .story }
    private var foot: CGFloat { story ? 1700 : 1248 }
    private var label: String {
        showsDate ? collection.capturedAt.formatted(date: .abbreviated, time: .omitted) : ""
    }

    var body: some View {
        let count = groups.count + (remaining > 0 ? 1 : 0)
        let layout = BadgeGrandPosterLayout(range: 0..<count, format: format, style: style)
        let palette = GrandPosterPalette(theme: theme, scheme: scheme)
        ZStack {
            Canvas { context, _ in
                GrandEngraving(layout: layout, palette: palette)
                    .draw(in: &context)
            }
            ForEach(layout.medals) { medal in
                groupedMedal(medal, palette: palette)
                    .frame(width: medal.size, height: medal.size)
                    .shadow(color: .black.opacity(0.55), radius: medal.size * 0.055, y: medal.size * 0.03)
                    .position(medal.center)
            }
            Canvas { context, _ in
                for medal in layout.medals where medal.glints {
                    // Keep the decoration away from the earned-count plaque.
                    let hasCount = medal.id >= groups.count || groups[medal.id].count > 1
                    let xOffset = medal.size * (hasCount ? -0.24 : 0.24)
                    let point = CGPoint(x: medal.center.x + xOffset, y: medal.center.y - medal.size * 0.34)
                    context.gleam(at: point, size: max(7, medal.size * 0.1), tint: palette.highlight)
                }
            }
            heading
            tally(layout, palette: palette)
            footer
        }
        .foregroundStyle(palette.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: 1080, height: layout.height)
        .scaleEffect(1.0 / 3.0)
        .frame(width: format.size.width, height: format.size.height)
        .environment(\.appTheme, theme)
        .environment(\.colorScheme, scheme)
    }

    @ViewBuilder
    private func groupedMedal(_ medal: BadgeGrandPosterLayout.Medal, palette: GrandPosterPalette) -> some View {
        if medal.id < groups.count {
            let group = groups[medal.id]
            group.artwork(size: medal.size)
                .overlay(alignment: .topTrailing) {
                    if group.count > 1 { countPlaque(group.count, size: medal.size, tint: palette.highlight) }
                }
        } else {
            VStack(spacing: 2) {
                Image(systemName: "medal.fill")
                    .font(.system(size: medal.size * 0.34, weight: .semibold))
                Text("Other Badges")
                    .font(.system(size: medal.size * 0.16, weight: .bold))
                    .lineLimit(2).multilineTextAlignment(.center)
                countPlaque(remaining, size: medal.size, tint: palette.highlight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.ink.opacity(0.12), in: Circle())
        }
    }

    private func countPlaque(_ count: Int, size: CGFloat, tint: Color) -> some View {
        Text(verbatim: "×\(count.formatted())")
            .font(.system(size: min(38, max(16, size * 0.21)), weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.65)
            .padding(.horizontal, max(3, size * 0.035))
            .padding(.vertical, max(2, size * 0.015))
            .background(.black.opacity(0.92), in: Capsule())
            .overlay { Capsule().strokeBorder(tint, lineWidth: max(1, size * 0.012)) }
    }

    @ViewBuilder private var heading: some View {
        Text(verbatim: "DUNE")
            .font(.custom("TimesNewRomanPS-BoldMT", fixedSize: story ? 65 : 54))
            .tracking(18).position(x: 540, y: story ? 155 : 90)
        if story {
            Text(verbatim: collection.title).textCase(.uppercase)
                .font(.system(size: 24, weight: .medium)).tracking(9)
                .frame(width: 780).position(x: 540, y: 232)
        }
    }

    private func tally(_ layout: BadgeGrandPosterLayout, palette: GrandPosterPalette) -> some View {
        let crown = style == .crown
        let scale = crown ? layout.heart / 151 : 1
        let number = collection.items.count.formatted()
        let countLabel: LocalizedStringKey = collection.items.count == 1 ? "Badge" : "Badges"
        let size: CGFloat = crown ? 134 : 92
        let fill = LinearGradient(colors: [palette.ink, .white, palette.highlight, palette.ink], startPoint: .top, endPoint: .bottom)
        return ZStack {
            Text(verbatim: number)
                .font(.custom("TimesNewRomanPS-BoldMT", fixedSize: size * scale))
                .tracking(-2 * scale)
                .foregroundStyle(scheme == .dark ? AnyShapeStyle(fill) : AnyShapeStyle(palette.ink))
                .frame(width: (crown ? 222 : 168) * scale)
                .offset(y: crown ? 0 : -7)
            Text(countLabel).textCase(.uppercase)
                .font(.system(size: 23 * scale, weight: .bold)).tracking(5 * scale)
                .frame(width: 194 * scale)
                .offset(y: (crown ? 82 : 52) * scale)
        }
        .position(layout.crest)
    }

    @ViewBuilder private var footer: some View {
        let caption = label
        let width: CGFloat = showsQR ? 496 : 780
        Group {
            if story {
                Text("Badges Earned")
            } else {
                Text(verbatim: collection.title)
            }
        }
            .textCase(.uppercase)
            .font(.system(size: 29, weight: .bold)).tracking(6)
            .frame(width: width)
            .position(x: 540, y: foot + (story ? 8 : caption.isEmpty ? -10 : -24))
        if !caption.isEmpty {
            Text(verbatim: caption)
                .font(.system(size: 26, weight: .semibold)).tracking(2)
                .frame(width: width)
                .position(x: 540, y: foot + (story ? 54 : 23))
        }
        if showsQR, let qr = UIImage(named: "HeroShareStoreQR") {
            Image(uiImage: qr).resizable().interpolation(.none)
                .frame(width: 100, height: 100)
                .padding(5).background(.white)
                .position(x: 869, y: foot - 10)
        }
    }
}

/// Batch the engraved linework in a Canvas so the SwiftUI hierarchy only grows with the awards.
private struct GrandEngraving {
    let layout: BadgeGrandPosterLayout
    let palette: GrandPosterPalette
    private var dark: Bool { palette.dark }
    private var ink: Color { palette.ink }
    private var height: CGFloat { layout.height }
    private var gold: GraphicsContext.Shading {
        let high = palette.engravingHigh
        let low = palette.engravingLow
        return .linearGradient(Gradient(colors: [low, high, low, high, high, low, high, low]),
                               startPoint: CGPoint(x: 20, y: 352), endPoint: CGPoint(x: 1040, y: 738))
    }

    func draw(in context: inout GraphicsContext) {
        sky(&context)
        frame(&context)
        if layout.rails.isEmpty { crown(&context) } else { hall(&context) }
        let y: CGFloat = layout.story ? 157 : 90
        for side: CGFloat in [-1, 1] {
            let left: CGFloat = layout.story ? 176 : 153
            context.stroke(.line(540 + side * left, y, 540 + side * 361, y), with: gold, lineWidth: 2)
            context.stroke(.line(540 + side * (left + 40), y + 7, 540 + side * 320, y + 7), with: gold)
            context.fill(.spark(540 + side * 365, y, 10), with: gold)
        }
        if layout.story {
            context.fill(.spark(540, 295, 12), with: gold)
            let sun = CGPoint(x: 540, y: 1655)
            context.glow(sun, 138, palette.highlight.opacity(0.36))
            var rays = Path()
            for i in 0...24 {
                let angle = CGFloat(i) * .pi / 24
                let length: CGFloat = i.isMultiple(of: 2) ? 61 : 51
                rays.move(to: CGPoint(x: 540 + 42 * cos(angle), y: sun.y - 42 * sin(angle)))
                rays.addLine(to: CGPoint(x: 540 + length * cos(angle), y: sun.y - length * sin(angle)))
            }
            for i: CGFloat in [0, 1, 2] {
                rays.addPath(.line(455 + i * 17, sun.y + i * 7, 625 - i * 17, sun.y + i * 7))
            }
            context.stroke(rays, with: .color(ink), lineWidth: 2)
            var disc = Path()
            disc.addArc(center: sun, radius: 32, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            context.fill(disc, with: .color(ink))
        }
    }

    private func sky(_ context: inout GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: 0, width: 1080, height: height)),
                     with: .linearGradient(Gradient(colors: palette.skyColors), startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
        if let atmosphere = palette.atmosphere {
            drawAtmosphere(atmosphere, in: &context)
        }
        context.glow(layout.center, 725, palette.isDesert && !dark ? .white.opacity(0.72) : palette.skyGlow)
        context.glow(CGPoint(x: 840, y: height * 0.33), 790, palette.accent.opacity(dark ? 0.18 : 0.22))
        var seed = 603652
        func random() -> CGFloat {
            seed = seed * 16807 % 2147483647
            return CGFloat(seed) / 2147483647
        }
        // Deterministic sky keeps option changes and consecutive pages visually aligned.
        for opacity in [0.14, 0.22, 0.38, 0.7] {
            var stars = Path()
            for index in 0..<950 {
                let x = random() * 1080, y = random() * height
                if index.isMultiple(of: 63) {
                    stars.addPath(.spark(x, y, 1 + random() * 6))
                } else {
                    stars.addPath(.circleAt(CGPoint(x: x, y: y), 0.22 + 1.6 * random()))
                }
            }
            context.fill(stars, with: .color(ink.opacity(opacity)))
        }
        let rise: CGFloat = layout.story ? 408 : 184
        context.glow(CGPoint(x: 540, y: height - rise * 0.57), rise * 1.55, palette.highlight.opacity(0.35))
        for (index, tint) in palette.ridgeColors.enumerated() {
            let j = CGFloat(index)
            let y = height - rise * (0.8 - 0.142 * j)
            var ridge = Path(), contours = Path()
            for x in stride(from: CGFloat(-10), through: 1090, by: 5) {
                let crest = y + rise * (0.17 * sin(x / 280 + 2.45 * j - 0.85) + 0.08 * sin(x / 127 + j * 0.75))
                if x == -10 { ridge.move(to: CGPoint(x: x, y: crest)) }
                ridge.addLine(to: CGPoint(x: x, y: crest))
            }
            var slope = ridge
            slope.addLine(to: CGPoint(x: 1090, y: height))
            slope.addLine(to: CGPoint(x: -10, y: height))
            context.fill(slope, with: .linearGradient(Gradient(colors: [tint, dark ? palette.ground : palette.surface]),
                                                      startPoint: CGPoint(x: 0, y: y - rise * 0.2), endPoint: CGPoint(x: 0, y: height)))
            for line in 1...14 {
                contours.addPath(ridge, transform: CGAffineTransform(translationX: 0, y: CGFloat(line) * 2.8))
            }
            context.stroke(ridge, with: gold, lineWidth: 2)
            context.stroke(contours, with: .color(ink.opacity(0.22)), lineWidth: 0.85)
        }
        let foot = CGPoint(x: 540, y: layout.story ? 1700 : 1248)
        context.glow(foot, 325, palette.footerGlow)
    }

    /// The selected edition's real Life artwork adds its visual identity behind the engraving.
    private func drawAtmosphere(_ image: UIImage, in context: inout GraphicsContext) {
        let bounds = CGRect(x: 0, y: 0, width: 1080, height: height * 0.66)
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let frame = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                           width: size.width, height: size.height)
        var artwork = context
        artwork.clip(to: Path(bounds))
        artwork.clipToLayer { mask in
            mask.fill(Path(bounds), with: .linearGradient(
                Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.35),
                                 .init(color: .clear, location: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: bounds.height)))
        }
        artwork.opacity = dark ? 0.28 : 0.24
        artwork.draw(Image(uiImage: image), in: frame)
    }

    private func frame(_ context: inout GraphicsContext) {
        for k: CGFloat in [24, 31, 44] {
            let far = 1080 - k, base = height - k
            let outline = Path.polygon([(k, 102), (102, k), (978, k), (far, 102), (far, height - 102),
                                        (978, base), (102, base), (k, height - 102)])
            context.stroke(outline, with: gold, lineWidth: k == 31 ? 3 : 1.2)
        }
        var corner = Path()
        for k: CGFloat in [24, 36] {
            corner.addPath(.line(k, 210, k, k))
            corner.addPath(.line(k, k, 210, k))
        }
        for i in 0..<7 {
            let d = 49 + CGFloat(i) * 8
            corner.addPath(.line(d, 37, 37, d))
        }
        for r: CGFloat in [16, 24] { corner.addPath(.circleAt(CGPoint(x: 98, y: 98), r)) }
        for x: CGFloat in [0, 1080] {
            for y: CGFloat in [0, height] {
                let transform = CGAffineTransform(translationX: x, y: y).scaledBy(x: x == 0 ? 1 : -1, y: y == 0 ? 1 : -1)
                context.stroke(corner.applying(transform), with: gold, lineWidth: 1.5)
                context.fill(Path.spark(98, 98, 26).applying(transform), with: gold)
                for d: CGFloat in [133, 156, 205] {
                    context.fill(Path.spark(d, 32, 6).applying(transform), with: gold)
                    context.fill(Path.spark(32, d, 6).applying(transform), with: gold)
                }
            }
        }
    }

    private func crown(_ context: inout GraphicsContext) {
        let center = layout.center, heart = layout.heart
        context.glow(center, 562, palette.isDesert && !dark ? .white.opacity(0.65) : palette.centerGlow)
        var spokes = Path(), ticks = Path(), petals = Path(), points = Path()
        for i in 0..<360 {
            let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: CGFloat(i) * .pi / 180)
            ticks.addPath(.line(0, 474, 0, i.isMultiple(of: 5) ? 487 : 480), transform: transform)
            if i.isMultiple(of: 2) {
                spokes.addPath(.line(0, heart + 5, 0, i.isMultiple(of: 10) ? 491 : 470), transform: transform)
            }
            if i.isMultiple(of: 10) {
                petals.addPath(.polygon([(0, 493), (-55, 415), (0, 256), (55, 415)]), transform: transform)
                petals.addPath(.polygon([(0, 473), (-76, 408), (0, heart), (76, 408)]), transform: transform)
            }
            if i.isMultiple(of: 90) {
                points.addPath(.polygon([(0, 524), (-14, 487), (0, 459), (14, 487)]), transform: transform)
                context.fill(Path.spark(0, 490, 20).applying(transform), with: .color(ink))
            }
        }
        var subtle = context
        subtle.opacity = 0.33
        subtle.stroke(spokes, with: gold)
        subtle.opacity = 0.64
        subtle.stroke(petals, with: gold, lineWidth: 1.35)
        context.stroke(ticks, with: gold, lineWidth: 1.5)
        context.stroke(points, with: gold, lineWidth: 2)
        for radius: CGFloat in [311, 320, 459, 470, 488] {
            context.stroke(.circleAt(center, radius), with: gold, lineWidth: radius == 470 ? 3 : 1.6)
        }
        let crest = layout.crest
        context.fill(.circleAt(crest, heart + 2), with: .color(palette.crestBase))
        context.glow(crest, heart, (palette.isDesert ? palette.rim : palette.accent).opacity(dark ? 0.5 : 0.24))
        for r in [heart - 14, heart - 7, heart, heart + 4, heart + 17] {
            context.stroke(.circleAt(crest, r), with: gold, lineWidth: r == heart ? 4 : 1.5)
        }
        for i: CGFloat in [-1, 0, 1] {
            let scale = heart / 151
            context.fill(.spark(540 + 42 * i * scale, crest.y - (85 - abs(i) * 8) * scale,
                                (i == 0 ? 14 : 7) * scale), with: .color(ink))
        }
        for i in 0..<12 {
            let angle = (CGFloat(i) + 0.5) * .pi / 6
            let point = CGPoint(x: 540 + 473 * sin(angle), y: center.y + 473 * cos(angle))
            context.gleam(at: point, size: i.isMultiple(of: 3) ? 21 : 9, tint: palette.highlight)
        }
    }

    private func hall(_ context: inout GraphicsContext) {
        let top: CGFloat = layout.story ? 504 : 300
        for i: CGFloat in [0, 1, 2, 3] {
            var arch = Path()
            for side: CGFloat in [-1, 1] {
                let x = 540 + side * (457 - i * 7)
                arch.move(to: CGPoint(x: x, y: height - (layout.story ? 333 : 202)))
                arch.addLine(to: CGPoint(x: x, y: top + 133))
                arch.addCurve(to: CGPoint(x: 540 + side * 119, y: top - 111 + i * 8),
                              control1: CGPoint(x: x, y: top - 72),
                              control2: CGPoint(x: 540 + side * 198, y: top - 122 + i * 8))
            }
            context.stroke(arch, with: gold, lineWidth: i == 1 ? 4 : 1.5)
        }
        context.glow(layout.crest, 180, palette.isDesert ? (dark ? palette.rim.opacity(0.64) : .white.opacity(0.75)) : palette.accent.opacity(dark ? 0.34 : 0.16))
        for x: CGFloat in [439, 641] { context.fill(.spark(x, layout.crest.y + 4, 17), with: gold) }
        for (row, rail) in layout.rails.enumerated() {
            let left = 540 - rail.halfWidth, right = 540 + rail.halfWidth
            context.stroke(.line(left, rail.y, right, rail.y), with: gold, lineWidth: 3)
            context.stroke(.line(left, rail.y + 5, right, rail.y + 5), with: gold)
            for x in [left - 4, right + 4] { context.fill(.spark(x, rail.y, 10), with: gold) }
            let ribbon = palette.ribbon(row: row)
            for index in rail.medals {
                let medal = layout.medals[index]
                let w = medal.size * 0.24, x = medal.center.x, y = medal.center.y
                let rect = CGRect(x: x - w, y: rail.y + 5, width: w * 2, height: y - rail.y - 5)
                context.fill(Path(rect), with: .linearGradient(ribbon, startPoint: CGPoint(x: x - w, y: y),
                                                                endPoint: CGPoint(x: x + w, y: y)))
                context.stroke(Path(rect), with: gold, lineWidth: 1.5)
            }
        }
    }
}

private extension Path {
    static func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: endX, y: endY))
        }
    }

    static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
    }

    static func circleAt(_ p: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }

    static func spark(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        let tip = 1.45 * r, waist = 0.15 * r
        return .polygon([(x, y - tip), (x + waist, y - waist), (x + r, y), (x + waist, y + waist),
                         (x, y + tip), (x - waist, y + waist), (x - r, y), (x - waist, y - waist)])
    }
}

private extension GraphicsContext {
    func glow(_ center: CGPoint, _ radius: CGFloat, _ color: Color) {
        fill(.circleAt(center, radius), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                                             center: center, startRadius: 0, endRadius: radius))
    }

    func gleam(at point: CGPoint, size: CGFloat, tint: Color) {
        glow(point, size * 2.3, tint.opacity(0.52))
        glow(point, size * 0.6, .white.opacity(0.9))
        fill(.spark(point.x, point.y, size), with: .color(.white))
        let transform = CGAffineTransform(translationX: point.x, y: point.y).rotated(by: .pi / 4)
        fill(Path.spark(0, 0, size * 0.65).applying(transform), with: .color(.white.opacity(0.8)))
    }
}
