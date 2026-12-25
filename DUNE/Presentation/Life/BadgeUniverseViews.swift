import SwiftUI
import SwiftData

private struct BadgeUniverseFilters: Equatable {
    var area = ""
    var status = BadgeUniverseStatus.all
    var year: Int?

    var activeCount: Int {
        (area.isEmpty ? 0 : 1) + (status == .all ? 0 : 1) + (year == nil ? 0 : 1)
    }
}

/// Series-first browsing keeps the 7,000+ catalog entries out of the view tree.
struct BadgeUniverseCollectionView: View {
    let model: BadgeUniverseModel
    let canLoadHealthKitData: Bool
    var onBrowsingChanged: (Bool) -> Void = { _ in }
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var filters = BadgeUniverseFilters()
    @State private var showingFilters = false
    @State private var visibleLimit = 40

    private struct RecentBadge: Identifiable {
        let definition: BadgeUniverseDefinition
        let year: Int?
        let date: Date

        var id: String { definition.awardID(year: year) }
    }

    private var areas: [String] {
        let available = Set(model.definitions.map(\.collection))
        let ordered = ["운동 · 거리·구간", "운동 · 종목", "근력·세부 운동", "Life·습관", "수면",
                       "생체·신체 기록", "웰니스", "컨디션", "레디니스", "활동·운동 습관", "복합·연간"]
        return ordered.filter { available.contains($0) } + available.subtracting(ordered).sorted()
    }

    private var searchQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isBrowsingResults: Bool { !searchQuery.isEmpty || filters.activeCount > 0 }

    private func areaName(_ key: String) -> String {
        if key == "운동 · 종목" { return String(localized: "Sport") }
        return model.definitions.first(where: { $0.collection == key })?.collectionForDisplay ?? key
    }

    private func matchingSeriesKeys(for selection: BadgeUniverseFilters) -> Set<String> {
        let search = searchQuery
        return Set(model.definitions.lazy.filter { definition in
            (selection.area.isEmpty || definition.collection == selection.area)
                && (selection.year == nil ? (!definition.isAnnual || !search.isEmpty) : definition.isAnnual)
                && (search.isEmpty || definition.titleForDisplay.localizedStandardContains(search)
                    || definition.series.localizedStandardContains(search)
                    || definition.collection.localizedStandardContains(search)
                    || definition.collectionForDisplay.localizedStandardContains(search)
                    || definition.seriesForDisplay.localizedStandardContains(search)
                    || definition.criterionForDisplay.localizedStandardContains(search))
                && (selection.status == .all || selection.status.matches(definition, model: model, year: selection.year))
        }.map { $0.isActivityRing ? ActivityRingHistory.cumulative : $0.series })
    }

    private func series(for keys: Set<String>) -> [(String, [BadgeUniverseDefinition])] {
        return keys.sorted().compactMap { key in
            if key == ActivityRingHistory.cumulative { return (key, model.ringDefinitions) }
            guard let definitions = model.definitionsBySeries[key]?.sorted(by: {
                $0.lowerIsBetter ? $0.threshold > $1.threshold : $0.threshold < $1.threshold
            }) else { return nil }
            return (key, definitions)
        }
    }

    var body: some View {
        let groups = series(for: matchingSeriesKeys(for: filters))
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            controls
            if model.isRefreshing { ProgressView("Updating badges").accessibilityIdentifier("badge-universe-refreshing") }
            if model.refreshFailed { Text("Could not update badges. Pull to refresh.").font(.caption).foregroundStyle(.secondary) }
            if isBrowsingResults {
                resultHeader(count: groups.count)
            } else {
                recentSection
                areaGrid
            }
            if groups.isEmpty {
                ContentUnavailableView("No matching badges", systemImage: "medal", description: Text("Try another search or filter."))
            } else {
                LazyVStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    ForEach(groups.prefix(visibleLimit), id: \.0) { name, definitions in
                        NavigationLink {
                            if name == ActivityRingHistory.cumulative {
                                ActivityRingBadgesView(model: model)
                            } else {
                                BadgeUniverseSeriesView(model: model, definitions: definitions, year: filters.year)
                            }
                        } label: {
                            BadgeUniverseSeriesCard(model: model, definitions: definitions, year: filters.year)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("badge-universe-series-\(name)")
                    }
                }
                if groups.count > visibleLimit {
                    Button("More Series") { visibleLimit += 40 }
                        .buttonStyle(.bordered).frame(maxWidth: .infinity)
                        .accessibilityIdentifier("badge-universe-more-series")
                }
            }
        }
        .onChange(of: query) { visibleLimit = 40 }
        .onChange(of: filters) { visibleLimit = 40 }
        .onChange(of: isBrowsingResults, initial: true) { onBrowsingChanged(isBrowsingResults) }
        .task { await model.refresh(context: modelContext, canLoadHealthKitData: canLoadHealthKitData) }
        .sheet(isPresented: $showingFilters) {
            BadgeUniverseFilterSheet(
                selection: filters,
                areas: areas.map { ($0, areaName($0)) },
                years: model.years.sorted(by: >),
                count: { matchingSeriesKeys(for: $0).count },
                onApply: { filters = $0 }
            )
            .presentationDetents([.fraction(0.8), .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var recentSection: some View {
        let legacyOnly = model.definitions.compactMap { definition -> (BadgeUniverseDefinition, WorkoutCollectionBadge)? in
            guard !definition.legacyKey.isEmpty, let badge = model.legacyBadge(for: definition), badge.isUnlocked,
                  model.award(for: definition) == nil else { return nil }
            return (definition, badge)
        }
        let recentModern = model.awards.values.sorted { a, b in
            if a.earnedAt != b.earnedAt { return a.earnedAt > b.earnedAt }
            return a.id < b.id
        }.prefix(3).compactMap { award -> RecentBadge? in
            guard let definition = model.definitions.first(where: { $0.id == award.badgeID }) else { return nil }
            return RecentBadge(definition: definition, year: award.year, date: award.earnedAt)
        }
        let recentLegacy = legacyOnly.compactMap { definition, badge -> RecentBadge? in
            guard let date = badge.earnedAt else { return nil }
            return RecentBadge(definition: definition, year: nil, date: date)
        }
        let recent = (recentModern + recentLegacy).sorted { a, b in
            if a.date != b.date { return a.date > b.date }
            return a.id < b.id
        }.prefix(3)
        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recently Earned").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("badge-universe-collection")
                Spacer(minLength: 4)
                Text("\(model.awards.count + legacyOnly.count) earned")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            if !recent.isEmpty {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.sm))
                layout {
                    ForEach(Array(recent)) { badge in
                        NavigationLink {
                            BadgeUniverseDetailView(model: model, definition: badge.definition, year: badge.year)
                        } label: {
                            VStack(spacing: DS.Spacing.xs) {
                                BadgeUniverseArtwork(model: model, definition: badge.definition, year: badge.year, unlocked: true)
                                    .frame(width: 68, height: 68)
                                Text(badge.definition.titleForDisplay)
                                    .font(.caption.weight(.semibold))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                Text(badge.date, format: .dateTime.month(.abbreviated).day())
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DS.Spacing.xs)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("badge-universe-recent-\(badge.definition.id)")
                    }
                }
                .padding(DS.Spacing.md)
                .background {
                    RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [theme.accentColor.opacity(0.15), Color.primary.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.accentColor.opacity(0.27), lineWidth: 1))
            }
        }
    }

    private func resultHeader(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Search Results").font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("badge-universe-collection")
            Spacer(minLength: 4)
            Text("\(count) series").font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
    }

    private var areaGrid: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Badge Areas").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text("\(model.definitionsBySeries.count) series").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            let columns = dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible())]
                : [GridItem(.adaptive(minimum: 144), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(areas, id: \.self) { key in
                    let matching = model.definitions.filter { $0.collection == key }
                    if let featured = matching.first(where: { $0.artworkName != nil }) ?? matching.first {
                        Button { filters.area = key } label: {
                            HStack(spacing: DS.Spacing.sm) {
                                BadgeUniverseArtwork(model: model, definition: featured, year: nil, unlocked: true)
                                    .frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(areaName(key)).font(.subheadline.weight(.semibold))
                                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                    Text("\(matching.count) stages").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(DS.Spacing.sm)
                            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("badge-universe-area-card-\(key)")
                    }
                }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
            layout {
                searchField
                filterButton
            }
            if filters.activeCount > 0 {
                let chipLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                    : AnyLayout(FlowLayout(spacing: DS.Spacing.sm))
                chipLayout {
                    if !filters.area.isEmpty {
                        activeChip(Text(areaName(filters.area)), identifier: "badge-universe-active-area") { filters.area = "" }
                    }
                    if filters.status != .all {
                        activeChip(Text(filters.status.label), identifier: "badge-universe-active-status") { filters.status = .all }
                    }
                    if let year = filters.year {
                        activeChip(Text(year.formatted(.number.grouping(.never))), identifier: "badge-universe-active-year") { filters.year = nil }
                    }
                    Button("Reset") { filters = .init() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(theme.accentColor)
                        .frame(minHeight: 44).padding(.horizontal, DS.Spacing.sm)
                        .accessibilityIdentifier("badge-universe-active-reset")
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "magnifyingglass").font(.body.weight(.medium)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search badges", text: $query)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit { searchFocused = false }
                .accessibilityIdentifier("badge-universe-search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
                .accessibilityIdentifier("badge-universe-search-clear")
            }
        }
        .padding(.leading, DS.Spacing.md)
        .padding(.trailing, query.isEmpty ? DS.Spacing.md : DS.Spacing.xxs)
        .frame(minHeight: 48)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(searchFocused ? theme.accentColor.opacity(0.8) : Color.primary.opacity(0.10), lineWidth: 1))
    }

    private var filterButton: some View {
        Button {
            searchFocused = false
            showingFilters = true
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "slider.horizontal.3").font(.body.weight(.semibold))
                Text("Filter").font(.subheadline.weight(.semibold)).lineLimit(1)
                if filters.activeCount > 0 {
                    Text(filters.activeCount.formatted()).font(.caption2.bold())
                        .padding(5).background(.black.opacity(0.18), in: Circle())
                }
            }
            .foregroundStyle(filters.activeCount > 0 ? theme.prominentButtonForegroundColor(for: colorScheme) : theme.accentColor)
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: 48)
            .background(filters.activeCount > 0 ? theme.accentColor : theme.accentColor.opacity(0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(theme.accentColor.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Filter")
        .accessibilityValue(Text("\(filters.activeCount) selected"))
        .accessibilityIdentifier("badge-universe-filter")
    }

    private func activeChip(_ title: Text, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                title.font(.subheadline.weight(.semibold))
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .foregroundStyle(theme.accentColor)
            .padding(.horizontal, DS.Spacing.md).frame(minHeight: 44)
            .background(theme.accentColor.opacity(0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(theme.accentColor.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Remove filter")
        .accessibilityIdentifier(identifier)
    }
}

private struct BadgeUniverseFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @State var selection: BadgeUniverseFilters
    let areas: [(String, String)]
    let years: [Int]
    let count: (BadgeUniverseFilters) -> Int
    let onApply: (BadgeUniverseFilters) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(Color.primary.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("badge-universe-filter-close")
                Spacer()
                Text("Filter").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Reset") { selection = .init() }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(theme.accentColor)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("badge-universe-filter-reset")
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.sm)
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    choicesSection("Area") {
                        choice(Text("All"), selected: selection.area.isEmpty, id: "badge-universe-filter-area-all") { selection.area = "" }
                        ForEach(areas, id: \.0) { key, title in
                            choice(Text(title), selected: selection.area == key, id: "badge-universe-filter-area-\(key)") { selection.area = key }
                        }
                    }
                    choicesSection("Achievement Status") {
                        ForEach(BadgeUniverseStatus.allCases) { status in
                            choice(Text(status.label), selected: selection.status == status, id: "badge-universe-filter-status-\(status.rawValue)") { selection.status = status }
                        }
                    }
                    choicesSection("Period") {
                        choice(Text("Lifetime"), selected: selection.year == nil, id: "badge-universe-filter-year-lifetime") { selection.year = nil }
                        ForEach(years, id: \.self) { year in
                            choice(Text(year.formatted(.number.grouping(.never))), selected: selection.year == year, id: "badge-universe-filter-year-\(year)") { selection.year = year }
                        }
                    }
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                onApply(selection)
                dismiss()
            } label: {
                Text("View \(count(selection)) series")
                    .font(.headline)
                    .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(theme.accentColor, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("badge-universe-filter-apply")
            .padding(DS.Spacing.lg)
        }
        .background(.regularMaterial)
    }

    private func choicesSection<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm, content: content)
            } else {
                FlowLayout(spacing: DS.Spacing.sm) { content() }
            }
        }
    }

    private func choice(_ title: Text, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                if selected { Image(systemName: "checkmark").font(.subheadline.weight(.semibold)).accessibilityHidden(true) }
                title.font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(selected ? theme.accentColor : Color.primary)
            .padding(.horizontal, DS.Spacing.md).frame(minHeight: 44)
            .background(selected ? theme.accentColor.opacity(0.12) : Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? theme.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

private enum BadgeUniverseStatus: String, CaseIterable, Identifiable {
    case all, earned, progress, locked, pending
    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .earned: "Earned"
        case .progress: "In Progress"
        case .locked: "Locked"
        case .pending: "Evidence Pending"
        }
    }
    @MainActor
    func matches(_ definition: BadgeUniverseDefinition, model: BadgeUniverseModel, year: Int?) -> Bool {
        let earned = model.isEarned(definition, year: year)
        let best = model.best(for: definition, year: year)
        switch self {
        case .all: return true
        case .earned: return earned
        case .progress: return !earned && best != nil
        case .locked: return !earned && best == nil && !model.isAwaitingEvidence(definition, year: year)
        case .pending: return !earned && best == nil && model.isAwaitingEvidence(definition, year: year)
        }
    }
}

private struct BadgeUniverseSeriesCard: View {
    let model: BadgeUniverseModel
    let definitions: [BadgeUniverseDefinition]
    let year: Int?
    @Environment(\.appTheme) private var theme
    private var earned: [BadgeUniverseDefinition] { definitions.filter { model.isEarned($0, year: year) } }
    private var featured: BadgeUniverseDefinition { earned.last ?? definitions[0] }
    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            BadgeUniverseArtwork(model: model, definition: featured, year: year, unlocked: !earned.isEmpty)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(definitions[0].seriesForDisplay).font(.headline).lineLimit(2)
                Text("\(earned.count) / \(definitions.count) stages")
                    .font(.subheadline).foregroundStyle(.secondary)
                ProgressView(value: Double(earned.count), total: Double(definitions.count))
                    .tint(theme.accentColor)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.md)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct BadgeUniverseSeriesView: View {
    let model: BadgeUniverseModel
    let definitions: [BadgeUniverseDefinition]
    let year: Int?
    private let columns = [GridItem(.adaptive(minimum: 110, maximum: 180), spacing: 12)]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("\(definitions.filter { model.isEarned($0, year: year) }.count) / \(definitions.count) stages")
                    .font(.headline).accessibilityIdentifier("badge-universe-series")
                LazyVGrid(columns: columns, spacing: DS.Spacing.lg) {
                ForEach(definitions) { definition in
                    NavigationLink {
                        BadgeUniverseDetailView(model: model, definition: definition, year: year)
                    } label: {
                        VStack(spacing: DS.Spacing.xs) {
                            BadgeUniverseArtwork(model: model, definition: definition, year: year, unlocked: model.isEarned(definition, year: year))
                                .frame(height: 110)
                            Text(definition.titleForDisplay).font(.subheadline.bold()).lineLimit(2)
                            if let award = model.award(for: definition, year: year) {
                                Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day())
                                    .foregroundStyle(.green)
                            } else if model.isEarned(definition, year: year) {
                                if let date = model.legacyEarnedDate(for: definition) { Text(date, format: .dateTime.year().month(.abbreviated).day()).foregroundStyle(.green) }
                                else { Text("Earned · Date Unknown").foregroundStyle(.green) }
                            } else if let best = model.best(for: definition, year: year) {
                                Text("\(best.value.formatted()) / \(definition.threshold.formatted()) \(definition.unitForDisplay)")
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(model.isAwaitingEvidence(definition, year: year) ? String(localized: "Awaiting Evidence") : String(localized: "Locked"))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("badge-universe-tier-\(definition.id)")
                }
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle(definitions.first?.seriesForDisplay ?? String(localized: "Badges"))
    }
}

struct BadgeUniverseDetailView: View {
    let model: BadgeUniverseModel
    let definition: BadgeUniverseDefinition
    let year: Int?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var includeValues = false
    @State private var sharing: BadgeCollectionShare?
    private var award: BadgeUniverseAward? { model.award(for: definition, year: year) }
    private var best: BadgeUniverseEvidence? { model.best(for: definition, year: year) }
    private var legacyBadge: WorkoutCollectionBadge? {
        guard let badge = model.legacyBadge(for: definition), badge.isUnlocked else { return nil }
        return badge
    }
    private var nextStage: BadgeUniverseDefinition? {
        let stages = (model.definitionsBySeries[definition.series] ?? []).sorted { definition.lowerIsBetter ? $0.threshold > $1.threshold : $0.threshold < $1.threshold }
        return stages.first { !model.isEarned($0, year: year) }
    }
    var body: some View {
        ScrollView {
            let layout = sizeClass == .regular && !typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.xl)) : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.lg))
            layout {
                hero
                    .frame(maxWidth: sizeClass == .regular && !typeSize.isAccessibilitySize ? 330 : .infinity)
                records
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Spacing.lg).frame(maxWidth: 960).frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle(definition.titleForDisplay)
        .sheet(item: $sharing) { snapshot in ShareImageSheet(source: .badges(snapshot), title: snapshot.title) }
    }

    private var hero: some View {
        VStack(spacing: DS.Spacing.sm) {
            BadgeUniverseArtwork(model: model, definition: definition, year: year, unlocked: model.isEarned(definition, year: year))
                .frame(width: 240, height: 240)
                .padding(.vertical, DS.Spacing.md)
            Text(definition.titleForDisplay).font(.title2.bold()).multilineTextAlignment(.center)
                .accessibilityIdentifier("badge-universe-detail-\(definition.id)")
            if definition.isActivityRing {
                Text(award == nil ? "Not Earned" : "Earned").font(.headline).foregroundStyle(theme.accentColor)
                Text(definition.criterionForDisplay).font(.subheadline).multilineTextAlignment(.center)
                if award == nil {
                    let current = best?.value ?? 0
                    ProgressView(value: min(current, definition.threshold), total: definition.threshold)
                        .tint(theme.accentColor)
                    Text(verbatim: "\(Int(current)) / \(Int(definition.threshold))")
                        .font(.subheadline.monospacedDigit())
                }
            } else {
                Text(definition.collectionForDisplay).font(.subheadline).foregroundStyle(.secondary)
            }
            if let award { Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day()).font(.caption.weight(.semibold)).foregroundStyle(theme.accentColor) }
            if definition.isActivityRing, let history = model.ringHistory {
                NavigationLink {
                    ActivityRingRecordsView(date: award?.earnedAt ?? history.today)
                } label: {
                    Text(award == nil ? "View ring calendar" : "View earning date").font(.headline)
                        .foregroundStyle(theme.prominentButtonForegroundColor(for: scheme))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .accessibilityIdentifier(award == nil ? "activity-rings-calendar" : "activity-rings-award-date")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(DS.Spacing.lg)
        .background(RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [theme.accentColor.opacity(0.14), Color.primary.opacity(0.03)], startPoint: .topTrailing, endPoint: .bottomLeading)))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.accentColor.opacity(0.35), lineWidth: 1))
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                GroupBox("Achievement Record") {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        if let award {
                            LabeledContent("First Earned", value: award.earnedAt.formatted(date: .abbreviated, time: .omitted))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("badge-universe-first-date")
                            LabeledContent("First Value", value: definition.valueForDisplay(award.value))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("badge-universe-first-value")
                        } else if let legacyBadge {
                            if let date = legacyBadge.earnedAt {
                                LabeledContent(legacyBadge.isReconstructed ? String(localized: "Workout History Date") : String(localized: "First Earned"),
                                               value: date.formatted(date: .abbreviated, time: .omitted))
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("badge-universe-first-date")
                            } else {
                                Text("Earned · Date Unknown").foregroundStyle(.secondary)
                            }
                            if let value = legacyBadge.firstAwardValueText {
                                LabeledContent("First Value", value: value)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("badge-universe-first-value")
                            }
                        } else {
                            Text(model.isAwaitingEvidence(definition, year: year) ? String(localized: "Awaiting Evidence") : String(localized: "Not earned yet"))
                                .foregroundStyle(.secondary).accessibilityIdentifier("badge-universe-detail-status")
                        }
                        if let best {
                            LabeledContent("Current Best", value: definition.valueForDisplay(best.value))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("badge-universe-best-value")
                            LabeledContent("Record Date", value: best.date.formatted(date: .abbreviated, time: .omitted))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("badge-universe-best-date")
                            LabeledContent("Source", value: definition.sourceForDisplay)
                        } else if let legacyBadge {
                            if let value = legacyBadge.currentValueText {
                                LabeledContent(legacyBadge.isCumulativeGoal ? String(localized: "Goal Progress") : String(localized: "Current Best"), value: value)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("badge-universe-best-value")
                            }
                            if let date = legacyBadge.currentRecord?.date {
                                LabeledContent("Record Date", value: date.formatted(date: .abbreviated, time: .omitted))
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("badge-universe-best-date")
                            }
                            LabeledContent("Source", value: legacyBadge.collectionSource)
                        }
                    }
                }
                if let best, let next = nextStage {
                    GroupBox("Next Stage") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(next.titleForDisplay).font(.subheadline.weight(.semibold))
                            ProgressView(value: next.lowerIsBetter ? min(1, next.threshold / max(best.value, 0.001)) : min(1, best.value / max(next.threshold, 0.001)))
                            Text("\(best.value.formatted()) / \(next.threshold.formatted()) \(next.unitForDisplay)")
                        }
                    }
                }
                GroupBox("How to Earn") {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text(definition.criterionForDisplay).frame(maxWidth: .infinity, alignment: .leading)
                        Text(definition.evidenceForDisplay).font(.caption).foregroundStyle(.secondary)
                        if definition.series.hasSuffix(".score") {
                            Text("Daily score badges use the first recorded score after the day closes.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if award != nil || legacyBadge != nil {
                    Toggle("Include values when sharing", isOn: $includeValues)
                        .accessibilityIdentifier("badge-universe-share-values")
                    Button {
                        if let award { sharing = BadgeCollectionShare(title: definition.titleForDisplay, items: [.universe(definition, award, includeValues ? best : nil, includeValues)]) }
                        else if let legacyBadge {
                            let badge = includeValues ? legacyBadge : legacyBadge.withoutSharedValues
                            sharing = BadgeCollectionShare(title: badge.collectionTitle, items: [.workout(badge)])
                        }
                    } label: { Label("Share Badge", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("badge-universe-share")
                }
        }
    }
}

struct BadgeUniverseArtwork: View {
    @Environment(\.appTheme) private var ringTheme
    @Environment(\.colorScheme) private var ringScheme
    let model: BadgeUniverseModel
    let definition: BadgeUniverseDefinition
    let year: Int?
    let unlocked: Bool
    var showsEngraving = true

    // An engraved threshold is never reused for a different rule. Representative Astra art
    // has a fixed asset; other medals use the unlettered source sculpture or a metal/enamel plate.
    private var tiers: [BadgeUniverseDefinition] {
        (model.definitionsBySeries[definition.series] ?? []).sorted {
            definition.lowerIsBetter ? $0.threshold > $1.threshold : $0.threshold < $1.threshold
        }
    }
    private var tier: Double {
        let values = tiers
        let index = values.firstIndex(where: { $0.id == definition.id }) ?? 0
        return Double(index) / Double(max(1, values.count - 1))
    }
    private var grade: Int { tier < 0.34 ? 0 : tier < 0.67 ? 1 : 2 }
    private var metal: Color {
        if grade == 0 { return Color(red: 0.78, green: 0.43, blue: 0.24) }
        if grade == 1 { return Color(red: 0.74, green: 0.81, blue: 0.85) }
        return Color(red: 0.96, green: 0.76, blue: 0.32)
    }
    private var motif: (String, Color) {
        switch definition.collection {
        case "수면": ("moon.stars.fill", .indigo)
        case "컨디션": ("waveform.path.ecg", .teal)
        case "레디니스": ("location.north.line", .green)
        case "웰니스": ("leaf.fill", .pink)
        case "생체·신체 기록": ("heart.text.square.fill", .red)
        case "Life·습관": ("drop.fill", .cyan)
        case "복합·연간": ("sparkles", .purple)
        case "근력·세부 운동": ("dumbbell.fill", .blue)
        default: ("figure.run", .orange)
        }
    }
    private var template: String? {
        let s = definition.series
        if definition.lowerIsBetter { return "forge-8" }
        if s.hasPrefix("sport.running.") { return tier < 0.25 ? "runs-1" : tier < 0.5 ? "runs-4" : tier < 0.8 ? "runs-6" : "runs-9" }
        if s.hasPrefix("sport.stairClimbing.") || s.hasPrefix("sport.stairStepper.") { return tier < 0.34 ? "sport-1" : tier < 0.67 ? "sport-2" : "sport-3" }
        if s.hasPrefix("sport.cycling.") { return "edition-7" }
        if s.hasPrefix("sport.swimming.") { return "edition-8" }
        if s.hasPrefix("sport.rowing.") { return "edition-9" }
        if s.hasPrefix("sport.hiking.") { return "sport-5" }
        if s.hasPrefix("sport.basketball.") { return "sport-8" }
        if s.hasPrefix("sport.tennis.") { return "sport-9" }
        if s.hasPrefix("exercise.") {
            if s.contains("push-up") { return "sport-6" }
            if s.contains("plank") { return "sport-7" }
            if s.contains(".load") || s.contains(".volume") || s.contains(".repmax") {
                return tier < 0.34 ? "forge-1" : tier < 0.67 ? "forge-4" : "forge-7"
            }
        }
        if s.contains("journey") || s.contains("total-") || s.hasPrefix("annual.") { return "sport-4" }
        return nil
    }
    private var engraving: String {
        if definition.lowerIsBetter {
            let sec = Int(definition.threshold)
            if sec >= 3600 { return String(format: "%d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60) }
            return String(format: "%d:%02d", sec / 60, sec % 60)
        }
        if definition.isRepRecord { return definition.series.split(separator: ".").last.map(String.init) ?? "" }
        return definition.threshold.formatted(.number.precision(.fractionLength(0...4)))
    }

    /// The same asset or generated sculpture, metal and engraving represents the same visual medal.
    struct ShareIdentity: Hashable {
        let image: String
        let grade: Int?
        let engraving: String?
        let unit: String?
        let year: Int?
    }

    func shareIdentity(includeEngraving: Bool) -> ShareIdentity {
        if let name = model.artworkName(for: definition, year: year) {
            return .init(image: name, grade: nil, engraving: nil, unit: nil, year: nil)
        }
        let image = template.map { "BadgeUniverseTemplate-" + $0 } ?? motif.0
        return .init(image: image, grade: includeEngraving || template == nil ? grade : nil,
                     engraving: includeEngraving ? engraving : nil,
                     unit: includeEngraving && !definition.lowerIsBetter && !definition.isRepRecord ? definition.unitForDisplay : nil,
                     year: includeEngraving && definition.isAnnual ? year : nil)
    }

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                if let name = model.artworkName(for: definition, year: year) {
                    Image(name).resizable().scaledToFit()
                    if definition.isActivityRing {
                        let palette = ActivityRingPalette(ringTheme, scheme: ringScheme)
                        ForEach(0..<3, id: \.self) { index in
                            Rectangle()
                                .fill(palette.enamel[index])
                                .frame(width: side * 0.053, height: side * 0.053)
                                .rotationEffect(.degrees(45))
                                .scaleEffect(x: 1, y: 0.46)
                                .offset(x: CGFloat(index - 1) * side * 0.095, y: -side * 0.295)
                        }
                    }
                } else {
                    if let template {
                        Image("BadgeUniverseTemplate-\(template)").resizable().scaledToFit()
                    } else {
                        Circle().fill(LinearGradient(colors: [metal, .white.opacity(0.85), metal, .black.opacity(0.8)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                        Circle().fill(.black.opacity(0.9)).padding(side * 0.055)
                        Circle().fill(RadialGradient(colors: [motif.1.opacity(0.85), motif.1.opacity(0.3), .black],
                                center: .top, startRadius: 0, endRadius: side * 0.85)).padding(side * 0.09)
                        Circle().stroke(metal.opacity(0.8), lineWidth: max(0.5, side * 0.012)).padding(side * 0.10)
                        Image(systemName: motif.0).font(.system(size: side * 0.39, weight: .semibold))
                            .foregroundStyle(metal.gradient).offset(y: -side * 0.075)
                    }
                    if showsEngraving {
                        engravingPlaque(side: side)
                    }
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .grayscale(unlocked ? 0 : 1).opacity(unlocked ? 1 : 0.52)
        .accessibilityHidden(true)
    }

    private func engravingPlaque(side: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: side * 0.025) {
                if definition.isAnnual, let year { Text(String(year)).font(.system(size: side * 0.09, weight: .bold)) }
                Text(engraving).font(.system(size: side * 0.17, weight: .black, design: .rounded)).monospacedDigit()
                if !definition.lowerIsBetter && !definition.unit.isEmpty && !definition.isRepRecord {
                    Text(definition.unitForDisplay).font(.system(size: side * 0.075, weight: .bold)).lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.55)
            .padding(.horizontal, side * 0.055).padding(.vertical, side * 0.025)
            .background(.black.opacity(0.89), in: RoundedRectangle(cornerRadius: side * 0.035))
            .overlay(RoundedRectangle(cornerRadius: side * 0.035).stroke(metal, lineWidth: max(0.5, side * 0.014)))
            .padding(.bottom, side * 0.13)
        }
    }
}
