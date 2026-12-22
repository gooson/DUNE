import SwiftUI
import Combine
import SwiftData

enum BadgeCollectionScope: String, Hashable {
    case all, universe, workout, seasonal
}

struct SeasonalMissionHubView: View {
    let model: SeasonalMissionModel
    let canLoadHealthKitData: Bool

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedYear: Int
    @State private var collectionScope: BadgeCollectionScope
    @State private var universeShowsResults = false
    @State private var workoutBadges: [WorkoutCollectionBadge] = []
    @State private var isRestoringBadgeDates = false
    @State private var sharingCollection: BadgeCollectionShare?
    @State private var scope = SeasonalMissionScope.world
    @State private var filter = SeasonalMissionFilter.all
    @State private var continent = SeasonalMissionContinent.all
    @State private var query = ""
    @State private var interestsOnly = false
    @State private var tiles: [SeasonalMissionTile] = []
    @State private var worldRepresentative: SeasonalMissionOccurrence?
    @State private var regions: [SeasonalMissionRegionRow] = []
    @State private var earnedCount = 0
    @State private var totalCount = 0
    private var years: [Int] { model.availableYears }

    init(model: SeasonalMissionModel, initialScope: BadgeCollectionScope = .all, canLoadHealthKitData: Bool = true) {
        self.model = model
        self.canLoadHealthKitData = canLoadHealthKitData
        _selectedYear = State(initialValue: model.currentEditionYear)
        _collectionScope = State(initialValue: initialScope)
    }

    var body: some View {
        collectionWithFilterObservers
        .onChange(of: model.awards.count) { rebuild() }
        .onChange(of: model.isRefreshing) { rebuild() }
        .onChange(of: model.referenceDate) { rebuild() }
        .onChange(of: model.currentEditionYear) { oldYear, newYear in
            if selectedYear == oldYear { selectedYear = newYear }
        }
        .onChange(of: model.availableYears) { ensureSelectedYearAvailable() }
        .onChange(of: model.interestRegions) { rebuild() }
    }

    private var collectionWithFilterObservers: some View {
        collectionWithLifecycle
        .onChange(of: selectedYear, initial: true) { rebuild() }
        .onChange(of: scope) { filter = .all; rebuild() }
        .onChange(of: filter) { rebuild() }
        .onChange(of: query) { rebuild() }
        .onChange(of: continent) { rebuild() }
        .onChange(of: interestsOnly) { rebuild() }
    }

    private var collectionWithLifecycle: some View {
        collectionWithShare
        .refreshable {
            await model.refreshLastEvidence()
            await restoreBadgeDates()
            workoutBadges = PersonalRecordStore.shared.collectionBadges()
            if collectionScope == .all || collectionScope == .universe {
                await BadgeUniverseModel.shared.refresh(context: modelContext, canLoadHealthKitData: canLoadHealthKitData)
            }
        }
        .background { DetailWaveBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("seasonal-mission-hub")
        .onAppear { workoutBadges = PersonalRecordStore.shared.collectionBadges() }
        .task { await restoreBadgeDates() }
        .onReceive(NotificationCenter.default.publisher(for: .workoutBadgeCollectionDidChange).receive(on: DispatchQueue.main)) { _ in
            workoutBadges = PersonalRecordStore.shared.collectionBadges()
        }
    }

    @MainActor
    private func restoreBadgeDates() async {
        guard !isRestoringBadgeDates else { return }
        isRestoringBadgeDates = true
        defer { isRestoringBadgeDates = false }
        await WorkoutBadgeDateRestore.shared.restore(context: modelContext, canLoadHealthKitData: canLoadHealthKitData)
        workoutBadges = PersonalRecordStore.shared.collectionBadges()
    }

    private var collectionWithShare: some View {
        collectionScroll
            .toolbar {
                if hasShareableBadges {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { sharingCollection = shareCollection } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share Collection")
                        .accessibilityIdentifier("badge-collection-share")
                    }
                }
            }
            .sheet(item: $sharingCollection) { collection in
                ShareImageSheet(source: .badges(collection), title: collection.title)
            }
    }

    private var collectionScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            collectionTitle
                            if collectionScope == .seasonal { yearPicker }
                        }
                    } else {
                        HStack {
                            collectionTitle
                            Spacer(minLength: DS.Spacing.sm)
                            if collectionScope == .seasonal { yearPicker }
                        }
                    }
                    collectionScopePicker
                    switch collectionScope {
                    case .all:
                        BadgeUniverseCollectionView(model: .shared, canLoadHealthKitData: canLoadHealthKitData) { isBrowsing in
                            universeShowsResults = isBrowsing
                        }
                        if !universeShowsResults { allCollection }
                    case .universe:
                        BadgeUniverseCollectionView(model: .shared, canLoadHealthKitData: canLoadHealthKitData) { isBrowsing in
                            universeShowsResults = isBrowsing
                        }
                    case .workout:
                        WorkoutBadgeCollectionView(badges: workoutBadges)
                    case .seasonal:
                        scopePicker
                        if scope == .world {
                            worldCollection
                        } else {
                            countryCollection
                        }
                    }
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: universeShowsResults) { _, isBrowsing in
                if isBrowsing { proxy.scrollTo("badge-collection-top", anchor: .top) }
            }
        }
    }

    private var hasShareableBadges: Bool {
        switch collectionScope {
        case .all: return !BadgeUniverseModel.shared.awards.isEmpty || workoutBadges.contains(where: \.isUnlocked) || !model.awards.isEmpty
        case .universe:
            let universe = BadgeUniverseModel.shared
            return !universe.awards.isEmpty || universe.definitions.contains {
                universe.legacyBadge(for: $0)?.isUnlocked == true
            }
        case .workout: return workoutBadges.contains(where: \.isUnlocked)
        case .seasonal: return shareCollection != nil
        }
    }

    private var shareCollection: BadgeCollectionShare? {
        let workout = workoutBadges.filter(\.isUnlocked).map(BadgeShareItem.workout)
        let seasonal = model.awards.values.compactMap { award -> BadgeShareItem? in
            guard let occurrence = award.occurrenceSnapshot
                ?? model.occurrences(year: award.year).first(where: { $0.id == award.occurrenceID }) else { return nil }
            if collectionScope == .seasonal {
                guard award.year == selectedYear else { return nil }
                if scope == .world && occurrence.definition.regionCode != nil { return nil }
                if scope == .countries && occurrence.definition.regionCode == nil { return nil }
            }
            return .seasonal(occurrence, award)
        }
        let items: [BadgeShareItem]
        let title: String
        switch collectionScope {
        case .all, .universe:
            let universe = BadgeUniverseModel.shared
            let byID = Dictionary(universe.definitions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let modern = universe.awards.values.compactMap { award -> BadgeShareItem? in
                guard let definition = byID[award.badgeID] else { return nil }
                return .universe(definition, award, nil, false)
            }
            let represented = Set(universe.awards.values.compactMap { byID[$0.badgeID]?.legacyKey }.filter { !$0.isEmpty })
            let original = workout.filter { item in
                if case .workout(let badge) = item { return !represented.contains(badge.id) }
                return true
            } + seasonal
            if collectionScope == .universe {
                let legacy = universe.definitions.compactMap { definition -> BadgeShareItem? in
                    guard !represented.contains(definition.legacyKey),
                          let badge = universe.legacyBadge(for: definition), badge.isUnlocked else { return nil }
                    return .workout(badge.withoutSharedValues)
                }
                items = legacy + modern
            } else {
                items = original + modern
            }
            title = String(localized: "Badge Collection")
        case .workout:
            items = workout
            title = String(localized: "Workout Badges")
        case .seasonal:
            items = seasonal
            let name = scope == .world ? String(localized: "World Collection") : String(localized: "Country Collection")
            title = name + " · " + selectedYear.formatted(.number.grouping(.never))
        }
        return items.isEmpty ? nil : BadgeCollectionShare(title: title, items: items, isCollection: true)
    }

    private func ensureSelectedYearAvailable() {
        if !model.availableYears.contains(selectedYear) { selectedYear = model.currentEditionYear }
    }

    private var collectionTitle: some View {
        Text("Badge Collection").font(.largeTitle.bold())
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            .id("badge-collection-top")
    }

    private var collectionScopePicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
        return layout {
            collectionScopeButton("All", scope: .all)
            collectionScopeButton("Universe", scope: .universe)
            collectionScopeButton("Workout", scope: .workout)
            collectionScopeButton("Seasonal", scope: .seasonal)
        }
        .padding(4)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
    }

    private func collectionScopeButton(_ title: LocalizedStringKey, scope item: BadgeCollectionScope) -> some View {
        Button {
            if collectionScope != item { universeShowsResults = false }
            collectionScope = item
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(collectionScope == item ? Color.primary : Color.secondary)
                .background(collectionScope == item ? Color.primary.opacity(0.15) : Color.clear, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(collectionScope == item ? .isSelected : [])
        .accessibilityIdentifier("badge-collection-scope-\(item.rawValue)")
    }

    private var allCollection: some View {
        let seasonal = model.awards.values.compactMap { award -> UnifiedEarnedBadge? in
            guard let occurrence = award.occurrenceSnapshot ?? model.occurrences(year: award.year).first(where: { $0.id == award.occurrenceID }) else { return nil }
            return UnifiedEarnedBadge(id: "seasonal-\(award.occurrenceID)", date: award.earnedAt, kind: .seasonal(occurrence, award))
        }
        let universe = BadgeUniverseModel.shared
        let modernIDs = Set(universe.awards.values.map(\.badgeID))
        let represented = Set(universe.definitions.filter { !($0.legacyKey.isEmpty) && modernIDs.contains($0.id) }.map(\.legacyKey))
        let workout = workoutBadges.filter { $0.isUnlocked && !represented.contains($0.id) }.map { badge in
            UnifiedEarnedBadge(id: "workout-\(badge.id)", date: badge.earnedAt, kind: .workout(badge))
        }
        let dated = (seasonal + workout).filter { $0.date != nil }.sorted {
            if $0.date == $1.date { return $0.id < $1.id }
            return ($0.date ?? .distantPast) > ($1.date ?? .distantPast)
        }
        let undated = workout.filter { $0.date == nil }.sorted { $0.id < $1.id }
        return VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            if !dated.isEmpty || !undated.isEmpty {
                HStack {
                    Text("Recently Earned").font(.headline)
                    Spacer()
                    Text("\(dated.count + undated.count) badges").font(.caption).foregroundStyle(.secondary)
                }
            }
            if !dated.isEmpty { UnifiedEarnedBadgeGrid(items: Array(dated.prefix(6)), model: model) }
            if !undated.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if isRestoringBadgeDates {
                        ProgressView("Restoring badge dates from workout history")
                            .font(.footnote)
                    } else {
                        Text("Date Unknown").font(.headline)
                        Text("No matching historical workout was found for these badges.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    UnifiedEarnedBadgeGrid(items: undated, model: model)
                }
                .accessibilityIdentifier("badge-collection-undated")
            }
        }
    }

    private var yearPicker: some View {
        Picker("Edition", selection: $selectedYear) {
            ForEach(years, id: \.self) { year in Text(year.formatted(.number.grouping(.never))).tag(year) }
        }
        .pickerStyle(.menu)
        .tint(theme.accentColor)
        .accessibilityIdentifier("seasonal-year-picker")
    }

    private var scopePicker: some View {
        HStack(spacing: DS.Spacing.xxl) {
            ForEach(SeasonalMissionScope.allCases) { item in
                Button {
                    scope = item
                } label: {
                    Text(item.title)
                        .font(.headline)
                        .foregroundStyle(scope == item ? theme.accentColor : .secondary)
                        .padding(.vertical, DS.Spacing.md)
                        .overlay(alignment: .bottom) {
                            if scope == item { Rectangle().fill(theme.accentColor).frame(height: 2) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(scope == item ? .isSelected : [])
                .accessibilityIdentifier("seasonal-scope-\(item.rawValue)")
            }
            Spacer()
        }
    }

    private var worldCollection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            HeroCard(tintColor: theme.accentColor) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.lg))
                layout {
                    if let worldRepresentative {
                        SeasonalMissionArtworkView(occurrence: worldRepresentative, artworkVersion: model.awards[worldRepresentative.id]?.artworkVersion)
                            .frame(width: 96, height: 96)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("World Collection").font(.headline)
                        Text("\(earnedCount) of \(totalCount) earned")
                            .font(.title2.bold()).foregroundStyle(theme.accentColor)
                        Text("Special days shared around the world.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            SeasonalMissionFilterPicker(selection: $filter)
            SeasonalMissionBadgeGrid(tiles: tiles, model: model)
        }
    }

    private var countryCollection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Text("Choose countries you are interested in, wherever you live.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search countries", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("seasonal-region-search")
            }
            .padding(DS.Spacing.md)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            Toggle("Interested countries only", isOn: $interestsOnly)
                .tint(theme.accentColor)
                .accessibilityIdentifier("seasonal-interest-filter")
            Picker("Region", selection: $continent) {
                ForEach(SeasonalMissionContinent.allCases) { item in Text(item.title).tag(item) }
            }
            .pickerStyle(.menu)
            .tint(theme.accentColor)
            .accessibilityIdentifier("seasonal-continent-picker")
            if regions.isEmpty {
                emptyRegions
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(regions) { region in
                        NavigationLink {
                            SeasonalMissionCountryView(model: model, regionCode: region.id, selectedYear: $selectedYear)
                        } label: {
                            HStack(spacing: DS.Spacing.md) {
                                if let occurrence = region.representative {
                                    SeasonalMissionArtworkView(occurrence: occurrence).frame(width: 68, height: 68)
                                }
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    HStack {
                                        Text(region.name).font(.headline)
                                        if model.interestRegions.contains(region.id) {
                                            Image(systemName: "star.fill").font(.caption).foregroundStyle(theme.accentColor)
                                        }
                                    }
                                    Text("\(region.earned) of \(region.total) earned")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, DS.Spacing.md)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("seasonal-region-\(region.id)")
                        Divider()
                    }
                }
            }
        }
    }

    private var emptyRegions: some View {
        ContentUnavailableView {
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label("No countries match your search", systemImage: "magnifyingglass")
            } else if interestsOnly && model.interestRegions.isEmpty {
                Label("No interested countries yet", systemImage: "star")
            } else {
                Label("No countries match these filters", systemImage: "globe")
            }
        } description: {
            Text("Explore all countries and add your favorites.")
        } actions: {
            Button("Show All Countries") {
                query = ""
                continent = .all
                interestsOnly = false
            }
            .accessibilityIdentifier("seasonal-region-reset")
        }
        .accessibilityIdentifier("seasonal-region-empty")
    }

    private func rebuild() {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = model.occurrences(year: selectedYear)
        let world = all.filter { $0.definition.regionCode == nil }
        worldRepresentative = world.first
        totalCount = world.count
        earnedCount = world.filter { model.awards[$0.id] != nil }.count
        tiles = world.map { SeasonalMissionTile(occurrence: $0, status: .init(model: model, occurrence: $0)) }
            .filter { filter.includes($0.status) }
        let grouped = Dictionary(grouping: all.compactMap { occurrence -> SeasonalMissionOccurrence? in
            occurrence.definition.regionCode == nil ? nil : occurrence
        }, by: { $0.definition.regionCode ?? "" })
        let codes = Set(model.catalog.definitions.compactMap(\.regionCode)).union(grouped.keys)
        regions = codes.compactMap { code in
            let name = SeasonalMissionRegionRow.name(for: code)
            guard !interestsOnly || model.interestRegions.contains(code),
                  continent == .all || SeasonalMissionContinent.region(code) == continent,
                  search.isEmpty || name.localizedStandardContains(search) || code.localizedStandardContains(search) else { return nil }
            let occurrences = grouped[code] ?? []
            return SeasonalMissionRegionRow(id: code, name: name, representative: occurrences.first,
                                            earned: occurrences.filter { model.awards[$0.id] != nil }.count, total: occurrences.count)
        }.sorted { lhs, rhs in
            let left = model.interestRegions.contains(lhs.id), right = model.interestRegions.contains(rhs.id)
            return left != right ? left : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}

private struct UnifiedEarnedBadge: Identifiable {
    enum Kind {
        case workout(WorkoutCollectionBadge)
        case seasonal(SeasonalMissionOccurrence, SeasonalMissionAward)
    }
    let id: String
    let date: Date?
    let kind: Kind
}

private struct UnifiedEarnedBadgeGrid: View {
    let items: [UnifiedEarnedBadge]
    let model: SeasonalMissionModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 180 : 100), spacing: DS.Spacing.md, alignment: .top)], spacing: DS.Spacing.xl) {
            ForEach(items) { item in
                switch item.kind {
                case .workout(let badge):
                    NavigationLink { WorkoutCollectionBadgeDetailView(badge: badge) } label: {
                        WorkoutCollectionBadgeTile(badge: badge)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("badge-collection-workout-item-\(badge.id)")
                case .seasonal(let occurrence, let award):
                    NavigationLink { SeasonalMissionDetailView(model: model, occurrence: occurrence) } label: {
                        VStack(spacing: DS.Spacing.sm) {
                            SeasonalMissionArtworkView(occurrence: occurrence, artworkVersion: award.artworkVersion)
                                .frame(maxWidth: 155)
                            Text(occurrence.definition.badgeTitle.localized).font(.subheadline.weight(.semibold))
                            Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day())
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private enum WorkoutCollectionFilter: String, CaseIterable {
    case all, earned, locked
    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .earned: String(localized: "Earned")
        case .locked: String(localized: "Locked")
        }
    }
}

private struct WorkoutBadgeCollectionView: View {
    let badges: [WorkoutCollectionBadge]
    @State private var filter: WorkoutCollectionFilter = .all
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private static let goalOrder = Dictionary(uniqueKeysWithValues: WorkoutBadgeDefinition
        .allDefinitions(unlockedKeys: []).enumerated().map { ($0.element.id, $0.offset) })

    private var visible: [WorkoutCollectionBadge] {
        badges.filter {
            switch filter {
            case .all: true
            case .earned: $0.isUnlocked
            case .locked: !$0.isUnlocked
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            HeroCard(tintColor: theme.accentColor) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
                layout {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Activity Medals").font(.subheadline).foregroundStyle(.secondary)
                        Text(badges.filter { $0.isUnlocked && !$0.isCumulativeGoal }.count.formatted())
                            .font(.title2.bold()).foregroundStyle(theme.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Cumulative Goals").font(.subheadline).foregroundStyle(.secondary)
                        Text(verbatim: "\(badges.filter { $0.isUnlocked && $0.isCumulativeGoal }.count) / \(badges.filter(\.isCumulativeGoal).count)")
                            .font(.title2.bold()).foregroundStyle(theme.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.sm) {
                    ForEach(WorkoutCollectionFilter.allCases, id: \.self) { item in
                        Button { filter = item } label: {
                            Text(item.title).font(.subheadline).padding(.horizontal, DS.Spacing.md)
                                .frame(minHeight: 44)
                                .foregroundStyle(filter == item ? theme.accentColor : .secondary)
                                .background(filter == item ? theme.accentColor.opacity(0.12) : .clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == item ? .isSelected : [])
                        .accessibilityIdentifier("badge-collection-workout-filter-\(item.rawValue)")
                    }
                }
            }
            let activity = visible.filter { !$0.isCumulativeGoal }
            let cumulative = visible.filter(\.isCumulativeGoal).sorted {
                let first = Self.goalOrder[$0.id] ?? Int.max
                let second = Self.goalOrder[$1.id] ?? Int.max
                return first == second ? $0.id < $1.id : first < second
            }
            if !activity.isEmpty {
                Text("Activity Medals").font(.title3.bold())
                grid(activity)
            }
            if !cumulative.isEmpty {
                Text("Cumulative Goals").font(.title3.bold())
                grid(cumulative)
            }
            if visible.isEmpty { ContentUnavailableView("No badges in this collection yet", systemImage: "medal") }
        }
    }

    private func grid(_ entries: [WorkoutCollectionBadge]) -> some View {
        let minimum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 180 : (horizontalSizeClass == .regular ? 140 : 100)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: DS.Spacing.md, alignment: .top)], spacing: DS.Spacing.xl) {
            ForEach(entries) { badge in
                NavigationLink { WorkoutCollectionBadgeDetailView(badge: badge) } label: {
                    WorkoutCollectionBadgeTile(badge: badge)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("badge-collection-workout-item-\(badge.id)")
            }
        }
    }
}

struct WorkoutCollectionBadgeArtwork: View {
    let badge: WorkoutCollectionBadge

    var body: some View {
        GeometryReader { geometry in
            let diameter = min(geometry.size.width, geometry.size.height)
            WorkoutBadgeMedalArtwork(artwork: .collection(badge), isUnlocked: badge.isUnlocked, diameter: diameter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct WorkoutCollectionBadgeTile: View {
    let badge: WorkoutCollectionBadge

    private var supportsRecentStairRecord: Bool {
        [.stairClimbing, .stairStepper].contains { (activity: WorkoutActivityType) in
            badge.award?.activityType == activity || badge.id.hasPrefix("milestone-\(activity.rawValue)-")
        }
    }

    var body: some View {
        let currentValue = badge.currentValueText
        let recentValue = badge.recentStairValueText
        let showsStairContext = currentValue == nil && recentValue != nil

        return VStack(spacing: DS.Spacing.sm) {
            WorkoutCollectionBadgeArtwork(badge: badge).frame(maxWidth: 154)
            Text(badge.collectionTitle).font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let activityName = badge.collectionActivityName {
                Text(activityName).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if showsStairContext {
                stairContext
            }
            recordValue(currentValue ?? recentValue)
            if !badge.isUnlocked {
                Text("Locked").font(.caption).foregroundStyle(.secondary)
            } else if let date = badge.currentRecord?.date
                ?? (recentValue != nil ? badge.latestStairWorkout?.date : nil)
                ?? badge.earnedAt {
                Text(date, format: .dateTime.year().month(.abbreviated).day())
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Date Unknown").font(.caption).foregroundStyle(.secondary)
            }
            if supportsRecentStairRecord && !showsStairContext {
                // Reserve the optional context at the bottom rather than separating the value from its activity.
                stairContext.hidden().accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle())
    }

    private var stairContext: some View {
        ZStack {
            Text("Estimated Floors").hidden().accessibilityHidden(true)
            Text(badge.recentStairIsEstimated ? String(localized: "Estimated Floors") : String(localized: "Recent"))
        }
        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }

    private func recordValue(_ value: String?) -> some View {
        let goalDescription = !badge.isUnlocked && badge.isCumulativeGoal ? badge.definition?.description : nil

        return ZStack {
            // A late-arriving value must not insert a new row into the grid.
            Text(value ?? "—")
                .font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(.primary)
                .opacity(value == nil ? 0 : 1).accessibilityHidden(value == nil)
            if let goalDescription {
                Text(goalDescription).font(.caption2).foregroundStyle(.secondary)
                    .opacity(value == nil ? 1 : 0).accessibilityHidden(value != nil)
            }
        }
        .multilineTextAlignment(.center)
    }
}

private struct WorkoutCollectionBadgeDetailView: View {
    let originalBadge: WorkoutCollectionBadge
    @State private var updatedBadge: WorkoutCollectionBadge?
    @State private var showingShare = false
    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var badge: WorkoutCollectionBadge { updatedBadge ?? originalBadge }

    init(badge: WorkoutCollectionBadge) {
        originalBadge = badge
    }

    var body: some View {
        ScrollView {
            let wide = horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.xl))
                              : AnyLayout(VStackLayout(spacing: DS.Spacing.xl))
            layout {
                medalHero
                    .frame(maxWidth: wide ? 370 : .infinity)
                HeroCard(tintColor: theme.accentColor) {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        detailRow("Source", value: badge.collectionSource)
                        if badge.isUnlocked {
                            if let earnedAt = badge.earnedAt {
                                detailRow(badge.isReconstructed ? "Workout History Date" : "Earned On",
                                          value: earnedAt.formatted(.dateTime.year().month().day()))
                            } else if WorkoutBadgeDateRestore.shared.isRestoring {
                                ProgressView("Restoring badge dates from workout history")
                                    .font(.footnote)
                            } else {
                                detailRow("Earned On", value: String(localized: "Date Unknown"))
                                Text("No matching historical workout was found for this badge.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        if let definition = badge.definition { detailRow("Goal", value: definition.description) }
                        recordDetails
                    }
                }
                .frame(maxWidth: 540)
            }
            .padding(DS.Spacing.lg).frame(maxWidth: wide ? 960 : 680).frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Workout Badge")
        .toolbar {
            if badge.isUnlocked {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingShare = true } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share Badge")
                        .accessibilityIdentifier("badge-detail-share")
                }
            }
        }
        .sheet(isPresented: $showingShare) {
            ShareImageSheet(source: .badges(BadgeCollectionShare(title: badge.collectionTitle, items: [.workout(badge)])),
                            title: badge.collectionTitle)
        }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("badge-collection-workout-detail")
        .onAppear(perform: reloadBadge)
        .onReceive(NotificationCenter.default.publisher(for: .workoutBadgeCollectionDidChange).receive(on: DispatchQueue.main)) { _ in
            reloadBadge()
        }
    }

    private var medalHero: some View {
        VStack(spacing: DS.Spacing.sm) {
            WorkoutCollectionBadgeArtwork(badge: badge)
                .frame(maxWidth: 320)
            Text(badge.collectionSource)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text(badge.collectionTitle)
                .font(.title.bold()).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(badge.isUnlocked ? String(localized: "Earned") : String(localized: "Locked"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accentColor)
            if !WorkoutBadgeDateRestore.shared.isRestoring {
                if badge.currentRecord != nil, let text = badge.currentValueText {
                    Text("Current Best").font(.subheadline).foregroundStyle(.secondary)
                    Text(text).font(.largeTitle.bold()).monospacedDigit()
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("badge-current-record-value")
                } else if let goal = badge.goalProgress, let text = goal.recordedValueText {
                    Text(badge.isUnlocked && !goal.isQualifying ? "Recorded Value" : "Goal Progress")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(text).font(.title.bold()).monospacedDigit()
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("badge-goal-progress-value")
                    if goal.target > 0, goal.target.isFinite, goal.value.isFinite, !badge.isUnlocked {
                        let fraction = goal.unit == .pace
                            ? (goal.value > 0 ? goal.target / goal.value : 0)
                            : goal.value / goal.target
                        ProgressView(value: min(1, max(0, fraction)))
                            .tint(theme.accentColor)
                            .frame(maxWidth: 220)
                            .accessibilityLabel("Goal Progress")
                            .accessibilityValue(Text(verbatim: text))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func reloadBadge() {
        updatedBadge = PersonalRecordStore.shared.collectionBadges().first { $0.id == originalBadge.id }
    }

    @ViewBuilder
    private var recordDetails: some View {
        if let award = badge.award {
            switch award.kind {
            case .personalRecord(let type, _):
                detailRow("Record Type", value: type.localizedSubtitle)
            case .milestone(let milestone):
                if badge.definition == nil { detailRow("Goal", value: milestone.thresholdLabel) }
            }
        }
        if WorkoutBadgeDateRestore.shared.isRestoring {
            ProgressView("Refreshing workout records").font(.footnote)
        } else {
            if let current = badge.currentRecord, badge.currentValueText != nil {
                detailRow("Record Date", value: current.date.formatted(.dateTime.year().month().day()))
                if let stairs = current.stairs {
                    Divider()
                    stairDetails(stairs)
                }
                if let context = current.workoutContext {
                    workoutDetails(context, stairMetrics: current.stairs)
                }
                if current.stairs == nil, let latest = badge.latestStairWorkout {
                    Divider()
                    recentStairWorkout(latest)
                }
            } else if badge.isUnlocked && !badge.isCumulativeGoal && badge.collectionActivityName != nil {
                Text("Workout record unavailable").font(.footnote).foregroundStyle(.secondary)
                if let latest = badge.latestStairWorkout { recentStairWorkout(latest) }
            }
            if let firstValue = badge.firstAwardValueText, firstValue != badge.currentValueText {
                Divider()
                detailRow(badge.isReconstructed ? "Earliest Recorded Value" : "Value at First Unlock", value: firstValue)
                    .accessibilityIdentifier("badge-first-award-value")
            }
        }
    }

    @ViewBuilder
    private func workoutDetails(_ context: WorkoutBadgeWorkoutContext, stairMetrics: WorkoutBadgeStairMetrics?) -> some View {
        if let duration = context.duration, stairMetrics?.duration == nil,
           badge.primaryRecordType != .longestDuration && badge.milestoneMetric != .durationSeconds {
            detailRow("Duration", value: badgeDurationText(duration))
        }
        if let distance = context.distance,
           badge.primaryRecordType != .longestDistance && badge.milestoneMetric != .distanceMeters {
            detailRow("Distance", value: (distance / 1_000).formatted(.number.precision(.fractionLength(0...2))) + " km")
        }
        if badge.award?.activityType == .cycling || badge.award?.activityType == .handCycling {
            if let distance = context.distance, let duration = context.duration {
                let speed = distance / duration * 3.6
                if speed.isFinite {
                    detailRow("Average Speed", value: speed.formatted(.number.precision(.fractionLength(1))) + " km/h")
                }
            }
        } else if let pace = context.averagePace, badge.primaryRecordType != .fastestPace {
            detailRow("Average Pace", value: badgeDurationText(pace) + " /km")
        }
        if let rate = context.averageHeartRate {
            detailRow("Average Heart Rate", value: rate.formatted(.number.precision(.fractionLength(0))) + " bpm")
        }
        if let calories = context.calories, stairMetrics?.calories == nil, badge.primaryRecordType != .highestCalories {
            detailRow("Calories", value: calories.formatted(.number.precision(.fractionLength(0))) + " kcal")
        }
        if let elevation = context.elevationAscended, badge.primaryRecordType != .highestElevation {
            detailRow("Elevation Gain", value: elevation.formatted(.number.precision(.fractionLength(0))) + " m")
        }
        if let steps = context.stepCount, stairMetrics?.steps == nil, badge.milestoneMetric != .stepCount {
            detailRow("Steps", value: steps.formatted(.number.precision(.fractionLength(0))))
        }
    }

    @ViewBuilder
    private func recentStairWorkout(_ workout: WorkoutBadgeStairWorkout) -> some View {
        detailRow("Recent Stair Workout", value: workout.date.formatted(.dateTime.year().month().day()))
        stairDetails(workout.metrics, omitPrimary: false)
    }

    @ViewBuilder
    private func stairDetails(_ metrics: WorkoutBadgeStairMetrics, omitPrimary: Bool = true) -> some View {
        if let floors = metrics.floors {
            switch floors {
            case .console(let value):
                detailRow("Floors Climbed", value: value.formatted())
                    .accessibilityIdentifier("badge-stair-floors")
            case .estimated(let value), .levelEstimated(let value):
                detailRow("Estimated Floors", value: value.formatted())
                    .accessibilityIdentifier("badge-stair-floors")
            case .measured(let value):
                detailRow("Floors Climbed", value: value.formatted(.number.precision(.fractionLength(0...1))))
                    .accessibilityIdentifier("badge-stair-floors")
            }
        }
        if let level = metrics.averageLevel, level.isFinite, level > 0 {
            detailRow("Avg Level", value: level.formatted(.number.precision(.fractionLength(0...1))))
        }
        if let level = metrics.maximumLevel, level > 0 { detailRow("Max Level", value: level.formatted()) }
        if let seconds = metrics.duration,
           !omitPrimary || (badge.primaryRecordType != .longestDuration && badge.milestoneMetric != .durationSeconds) {
            detailRow("Duration", value: badgeDurationText(seconds))
        }
        if let calories = metrics.calories, !omitPrimary || badge.primaryRecordType != .highestCalories {
            detailRow("Calories", value: calories.formatted(.number.precision(.fractionLength(0))) + " kcal")
        }
        if let steps = metrics.steps, !omitPrimary || badge.milestoneMetric != .stepCount {
            detailRow("Steps", value: steps.formatted(.number.precision(.fractionLength(0))))
        }
    }

    private func detailRow(_ title: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.md) {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

extension WorkoutCollectionBadge {
    var withoutSharedValues: Self {
        Self(id: id, award: nil, definition: definition, earnedAt: earnedAt,
             isUnlocked: isUnlocked, workoutID: nil, isReconstructed: isReconstructed)
    }

    var isCumulativeGoal: Bool { definition != nil && !id.hasPrefix("milestone-") }

    var primaryRecordType: PersonalRecordType? {
        if case .personalRecord(let type, _)? = award?.kind { return type }
        return nil
    }

    var milestoneMetric: WorkoutMilestoneMetric? {
        if case .milestone(let milestone)? = award?.kind { return milestone.metric }
        for activity in WorkoutActivityType.allCases {
            let prefix = "milestone-\(activity.rawValue)-"
            if id.hasPrefix(prefix) {
                return WorkoutActivityType.milestoneThreshold(forKey: String(id.dropFirst(prefix.count)))?.metric
            }
        }
        return nil
    }

    var currentValueText: String? {
        if let currentRecord {
            if let type = primaryRecordType { return formattedRecord(type, value: currentRecord.value) }
            if let metric = milestoneMetric { return formattedMilestone(metric, value: currentRecord.value) }
        }
        return goalProgress?.recordedValueText
    }

    var firstAwardValueText: String? {
        guard let award else { return nil }
        switch award.kind {
        case .personalRecord(let type, let value):
            guard let value else { return nil }
            return formattedRecord(type, value: value)
        case .milestone(let milestone):
            return formattedMilestone(milestone.metric, value: milestone.achievedValue)
        }
    }

    /// A legacy machine badge can lack its original metric even though real stair data exists.
    /// The tile labels these values as recent context rather than a personal record in another unit.
    var recentStairValueText: String? {
        guard currentRecord == nil, let metrics = latestStairWorkout?.metrics else { return nil }
        if let floors = metrics.floors {
            switch floors {
            case .measured(let value):
                return value.formatted(.number.precision(.fractionLength(0...1))) + " " + String(localized: "floors")
            case .console(let value), .estimated(let value), .levelEstimated(let value):
                return value.formatted() + " " + String(localized: "floors")
            }
        }
        if let seconds = metrics.duration { return badgeDurationText(seconds) }
        if let calories = metrics.calories {
            return calories.formatted(.number.precision(.fractionLength(0))) + " kcal"
        }
        return nil
    }

    var recentStairIsEstimated: Bool {
        switch latestStairWorkout?.metrics.floors {
        case .estimated?, .levelEstimated?: return true
        default: return false
        }
    }

    private func formattedRecord(_ type: PersonalRecordType, value: Double) -> String? {
        guard value.isFinite, value > 0, let kind = ActivityPersonalRecord.Kind(personalRecordType: type) else { return nil }
        if type == .longestDuration { return badgeDurationText(value) }
        return kind.formattedValue(value) + (kind.unitLabel.map { " " + $0 } ?? "")
    }

    private func formattedMilestone(_ metric: WorkoutMilestoneMetric, value: Double) -> String? {
        guard value.isFinite, value > 0 else { return nil }
        switch metric {
        case .distanceMeters: return formattedRecord(.longestDistance, value: value)
        case .stepCount: return value.formatted(.number.precision(.fractionLength(0))) + " " + String(localized: "steps")
        case .durationSeconds: return formattedRecord(.longestDuration, value: value)
        }
    }

    var collectionActivityName: String? {
        if let award { return award.activityType.displayName }
        guard id.hasPrefix("milestone-") else { return nil }
        return WorkoutActivityType.allCases.first { id.hasPrefix("milestone-\($0.rawValue)-") }?.displayName
    }

    var collectionTitle: String {
        if let award {
            switch award.kind {
            case .personalRecord(let type, _): return type.localizedSubtitle
            case .milestone(let milestone): return milestone.thresholdLabel
            }
        }
        if let definition { return id.hasPrefix("milestone-") ? definition.description : definition.name }
        return String(localized: "Workout Badge")
    }
    var collectionSource: String {
        if let award {
            switch award.kind {
            case .personalRecord: return award.activityType.displayName + " · " + String(localized: "Personal Record")
            case .milestone: return award.activityType.displayName + " · " + String(localized: "Milestone")
            }
        }
        if id.hasPrefix("milestone-") {
            if let activity = WorkoutActivityType.allCases.first(where: { id.hasPrefix("milestone-\($0.rawValue)-") }) {
                return activity.displayName + " · " + String(localized: "Milestone")
            }
            return String(localized: "Milestone")
        }
        if definition != nil { return String(localized: "Cumulative Goal") }
        return String(localized: "Workout Badge")
    }

}

private func badgeDurationText(_ value: Double) -> String {
    guard value.isFinite, value >= 0, value < Double(Int.max) else { return "—" }
    let seconds = Int(value.rounded(.down))
    if seconds >= 3_600 {
        return String(format: "%d:%02d:%02d", seconds / 3_600, (seconds / 60) % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

private extension WorkoutBadgeGoalProgress {
    var recordedValueText: String? {
        guard value.isFinite, target.isFinite else { return nil }
        let number = value.formatted(.number.precision(.fractionLength(0...1)))
        let goal = target.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .pace:
            guard value > 0, let kind = ActivityPersonalRecord.Kind(personalRecordType: .fastestPace) else { return nil }
            return kind.formattedValue(value) + " /km"
        case .kilograms: return number + " / " + goal + " " + String(localized: "kg")
        case .days, .workoutDays: return number + " / " + goal + " " + String(localized: "days")
        case .records, .categories: return number + " / " + goal
        case .percent: return number + "% / " + goal + "%"
        }
    }
}

private struct SeasonalMissionCountryView: View {
    let model: SeasonalMissionModel
    let regionCode: String
    @Binding var selectedYear: Int
    private var years: [Int] { model.availableYears }
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var filter = SeasonalMissionFilter.all
    @State private var tiles: [SeasonalMissionTile] = []
    @State private var representative: SeasonalMissionOccurrence?
    @State private var total = 0
    @State private var earned = 0
    @State private var sharingCountry: BadgeCollectionShare?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                let headerLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
                headerLayout {
                    Text(SeasonalMissionRegionRow.name(for: regionCode))
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Picker("Edition", selection: $selectedYear) {
                        ForEach(years, id: \.self) { Text($0.formatted(.number.grouping(.never))).tag($0) }
                    }
                    .accessibilityIdentifier("seasonal-country-year")
                }
                Button {
                    model.toggleRegion(regionCode)
                } label: {
                    Label(model.interestRegions.contains(regionCode) ? String(localized: "Interested Country") : String(localized: "Add to Interests"),
                          systemImage: model.interestRegions.contains(regionCode) ? "star.fill" : "star")
                        .frame(minHeight: 44)
                }
                .tint(theme.accentColor)
                .accessibilityIdentifier("seasonal-country-interest")
                HeroCard(tintColor: theme.accentColor) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                        : AnyLayout(HStackLayout(spacing: DS.Spacing.lg))
                    layout {
                        if let representative {
                            SeasonalMissionArtworkView(occurrence: representative, artworkVersion: model.awards[representative.id]?.artworkVersion).frame(width: 110, height: 110)
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Country Collection").font(.headline)
                            Text("\(earned) of \(total) earned")
                                .font(.title2.bold()).foregroundStyle(theme.accentColor)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                SeasonalMissionFilterPicker(selection: $filter)
                SeasonalMissionBadgeGrid(tiles: tiles, model: model)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.refreshLastEvidence() }
        .background { DetailWaveBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("seasonal-country-collection")
        .toolbar {
            if let collection = countryShareCollection {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sharingCountry = collection } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share Collection")
                        .accessibilityIdentifier("badge-country-share")
                }
            }
        }
        .sheet(item: $sharingCountry) { collection in
            ShareImageSheet(source: .badges(collection), title: collection.title)
        }
        .onChange(of: selectedYear, initial: true) { rebuild() }
        .onChange(of: filter) { rebuild() }
        .onChange(of: model.awards.count) { rebuild() }
        .onChange(of: model.isRefreshing) { rebuild() }
        .onChange(of: model.referenceDate) { rebuild() }
        .onChange(of: model.currentEditionYear) { oldYear, newYear in
            if selectedYear == oldYear { selectedYear = newYear }
        }
        .onChange(of: model.availableYears) {
            if !model.availableYears.contains(selectedYear) { selectedYear = model.currentEditionYear }
        }
    }

    private var countryShareCollection: BadgeCollectionShare? {
        let items = model.occurrences(year: selectedYear)
            .filter { $0.definition.regionCode == regionCode }
            .compactMap { occurrence -> BadgeShareItem? in
                guard let award = model.awards[occurrence.id] else { return nil }
                return .seasonal(occurrence, award)
            }
        let title = SeasonalMissionRegionRow.name(for: regionCode) + " · " + selectedYear.formatted(.number.grouping(.never))
        return items.isEmpty ? nil : BadgeCollectionShare(title: title, items: items, isCollection: true)
    }

    private func rebuild() {
        let all = model.occurrences(year: selectedYear).filter { $0.definition.regionCode == regionCode }
        representative = all.first
        total = all.count
        earned = all.filter { model.awards[$0.id] != nil }.count
        tiles = all.map { SeasonalMissionTile(occurrence: $0, status: .init(model: model, occurrence: $0)) }
            .filter { filter.includes($0.status) }
    }
}

struct SeasonalMissionBadgeGrid: View {
    let tiles: [SeasonalMissionTile]
    let model: SeasonalMissionModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var minimumWidth = 102.0

    var body: some View {
        if tiles.isEmpty {
            ContentUnavailableView("No badges in this collection yet", systemImage: "seal")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 180 : minimumWidth), spacing: DS.Spacing.md)], spacing: DS.Spacing.xl) {
                ForEach(tiles) { tile in
                    NavigationLink {
                        SeasonalMissionDetailView(model: model, occurrence: tile.occurrence)
                    } label: {
                        VStack(spacing: DS.Spacing.sm) {
                            SeasonalMissionArtworkView(occurrence: tile.occurrence, isMuted: tile.status != .earned,
                                                       artworkVersion: model.awards[tile.id]?.artworkVersion)
                                .frame(maxWidth: 180)
                            Text(tile.occurrence.definition.badgeTitle.localized)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(tile.status.title)
                                .font(.caption).foregroundStyle(.secondary)
                            Text(tile.occurrence.start, format: .dateTime.month(.abbreviated).day())
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("seasonal-badge-\(tile.occurrence.definition.id)")
                }
            }
        }
    }
}

struct SeasonalMissionTile: Identifiable {
    let occurrence: SeasonalMissionOccurrence
    let status: SeasonalMissionDisplayStatus
    var id: String { occurrence.id }
}

struct SeasonalMissionRegionRow: Identifiable {
    let id: String
    let name: String
    let representative: SeasonalMissionOccurrence?
    let earned: Int
    let total: Int

    static func name(for code: String) -> String {
        code == "GB-SCT" ? String(localized: "Scotland") : Locale.current.localizedString(forRegionCode: code) ?? code
    }
}

private enum SeasonalMissionScope: String, CaseIterable, Identifiable {
    case world, countries
    var id: Self { self }
    var title: String {
        switch self {
        case .world: String(localized: "World")
        case .countries: String(localized: "Countries")
        }
    }
}

enum SeasonalMissionFilter: String, CaseIterable, Identifiable {
    case all, earned, unearned, upcoming
    var id: Self { self }
    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .earned: String(localized: "Earned")
        case .unearned: String(localized: "Not Earned")
        case .upcoming: String(localized: "Upcoming")
        }
    }
    func includes(_ status: SeasonalMissionDisplayStatus) -> Bool {
        switch self {
        case .all: true
        case .earned: status == .earned
        case .unearned: status == .active || status == .checking || status == .ended
        case .upcoming: status == .upcoming
        }
    }
}

struct SeasonalMissionFilterPicker: View {
    @Binding var selection: SeasonalMissionFilter
    @Environment(\.appTheme) private var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.sm) {
                ForEach(SeasonalMissionFilter.allCases) { filter in
                    Button { selection = filter } label: {
                        Text(filter.title).font(.subheadline)
                            .padding(.horizontal, DS.Spacing.md)
                            .frame(minHeight: 44)
                            .foregroundStyle(selection == filter ? theme.accentColor : .secondary)
                            .background(selection == filter ? theme.accentColor.opacity(0.12) : .clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == filter ? .isSelected : [])
                    .accessibilityIdentifier("seasonal-filter-\(filter.rawValue)")
                }
            }
        }
    }
}

private enum SeasonalMissionContinent: String, CaseIterable, Identifiable {
    case all, asia, europe, americas, africa, oceania
    var id: Self { self }
    var title: String {
        switch self {
        case .all: String(localized: "All Regions")
        case .asia: String(localized: "Asia")
        case .europe: String(localized: "Europe")
        case .americas: String(localized: "Americas")
        case .africa: String(localized: "Africa")
        case .oceania: String(localized: "Oceania")
        }
    }
    static func region(_ code: String) -> Self {
        if ["AE", "CN", "ID", "IN", "JP", "KR", "MY", "PH", "SA", "SG", "TH", "TR", "TW", "VN"].contains(code) { return .asia }
        if ["AR", "BR", "CA", "CL", "CO", "MX", "PE", "US"].contains(code) { return .americas }
        if ["EG", "KE", "ZA"].contains(code) { return .africa }
        if ["AU", "NZ"].contains(code) { return .oceania }
        return .europe
    }
}

enum SeasonalMissionDisplayStatus: Equatable {
    case upcoming, active, checking, earned, ended

    @MainActor
    init(model: SeasonalMissionModel, occurrence: SeasonalMissionOccurrence) {
        switch model.status(for: occurrence) {
        case .upcoming: self = .upcoming
        case .active: self = .active
        case .checking: self = .checking
        case .earned: self = .earned
        case .ended: self = .ended
        }
    }

    var title: String {
        switch self {
        case .upcoming: String(localized: "Upcoming")
        case .active: String(localized: "In Progress")
        case .checking: String(localized: "Checking Records")
        case .earned: String(localized: "Earned")
        case .ended: String(localized: "Ended")
        }
    }
}
