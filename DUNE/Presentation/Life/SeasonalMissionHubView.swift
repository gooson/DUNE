import SwiftUI

struct SeasonalMissionHubView: View {
    let model: SeasonalMissionModel

    @Environment(\.appTheme) private var theme
    @State private var selectedYear: Int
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

    init(model: SeasonalMissionModel) {
        self.model = model
        _selectedYear = State(initialValue: model.currentEditionYear)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                HStack {
                    Text("Badge Collection").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: DS.Spacing.sm)
                    yearPicker
                }
                scopePicker
                if scope == .world {
                    worldCollection
                } else {
                    countryCollection
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.refreshLastEvidence() }
        .background { DetailWaveBackground() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("seasonal-mission-hub")
        .onChange(of: selectedYear, initial: true) { rebuild() }
        .onChange(of: scope) { filter = .all; rebuild() }
        .onChange(of: filter) { rebuild() }
        .onChange(of: query) { rebuild() }
        .onChange(of: continent) { rebuild() }
        .onChange(of: interestsOnly) { rebuild() }
        .onChange(of: model.awards.count) { rebuild() }
        .onChange(of: model.isRefreshing) { rebuild() }
        .onChange(of: model.referenceDate) { rebuild() }
        .onChange(of: model.currentEditionYear) { oldYear, newYear in
            if selectedYear == oldYear { selectedYear = newYear }
        }
        .onChange(of: model.availableYears) {
            if !model.availableYears.contains(selectedYear) { selectedYear = model.currentEditionYear }
        }
        .onChange(of: model.interestRegions) { rebuild() }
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
                HStack(spacing: DS.Spacing.lg) {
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

private struct SeasonalMissionCountryView: View {
    let model: SeasonalMissionModel
    let regionCode: String
    @Binding var selectedYear: Int
    private var years: [Int] { model.availableYears }
    @Environment(\.appTheme) private var theme
    @State private var filter = SeasonalMissionFilter.all
    @State private var tiles: [SeasonalMissionTile] = []
    @State private var representative: SeasonalMissionOccurrence?
    @State private var total = 0
    @State private var earned = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                HStack {
                    Text(SeasonalMissionRegionRow.name(for: regionCode))
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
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
                    HStack(spacing: DS.Spacing.lg) {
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
