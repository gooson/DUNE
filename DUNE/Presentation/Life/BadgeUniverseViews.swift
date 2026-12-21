import SwiftUI
import SwiftData

/// Series-first browsing keeps the 7,000+ catalog entries out of the view tree.
struct BadgeUniverseCollectionView: View {
    let model: BadgeUniverseModel
    let canLoadHealthKitData: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @State private var query = ""
    @State private var area = ""
    @State private var status = BadgeUniverseStatus.all
    @State private var selectedYear: Int?
    @State private var sharing: BadgeCollectionShare?
    @State private var visibleLimit = 40

    private struct RecentBadge: Identifiable {
        let definition: BadgeUniverseDefinition
        let year: Int?
        let date: Date
        let value: String?

        var id: String { definition.awardID(year: year) }
    }

    private var areas: [String] { Array(Set(model.definitions.map(\.collection))).sorted() }
    private var years: [Int] { model.years.sorted(by: >) }
    private var series: [(String, [BadgeUniverseDefinition])] {
        let filtered = model.definitions.filter { definition in
            (area.isEmpty || definition.collection == area)
                && (selectedYear == nil ? (!definition.isAnnual || !query.isEmpty) : definition.isAnnual)
                && (query.isEmpty || definition.titleForDisplay.localizedStandardContains(query)
                    || definition.series.localizedStandardContains(query)
                    || definition.collection.localizedStandardContains(query)
                    || definition.collectionForDisplay.localizedStandardContains(query)
                    || definition.seriesForDisplay.localizedStandardContains(query)
                    || definition.criterionForDisplay.localizedStandardContains(query))
                && (status == .all || status.matches(definition, model: model, year: selectedYear))
        }
        let keys = Set(filtered.map(\.series))
        let grouped = Dictionary(grouping: model.definitions.filter { keys.contains($0.series) }, by: \.series)
        return grouped.keys.sorted().compactMap { key in
            guard let definitions = grouped[key]?.sorted(by: { $0.lowerIsBetter ? $0.threshold > $1.threshold : $0.threshold < $1.threshold }) else { return nil }
            return (key, definitions)
        }
    }

    var body: some View {
        let groups = series
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            header
            controls
            if area.isEmpty && query.isEmpty && selectedYear == nil && status == .all { areaGrid }
            if groups.isEmpty {
                ContentUnavailableView("No matching badges", systemImage: "medal", description: Text("Try another search or filter."))
            } else {
                LazyVStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    ForEach(groups.prefix(visibleLimit).indices, id: \.self) { index in
                        let name = groups[index].0
                        let definitions = groups[index].1
                        NavigationLink {
                            BadgeUniverseSeriesView(model: model, definitions: definitions, year: selectedYear)
                        } label: {
                            BadgeUniverseSeriesCard(model: model, definitions: definitions, year: selectedYear)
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
        .onChange(of: area) { visibleLimit = 40 }
        .onChange(of: status) { visibleLimit = 40 }
        .onChange(of: selectedYear) { visibleLimit = 40 }
        .task { await model.refresh(context: modelContext, canLoadHealthKitData: canLoadHealthKitData) }
        .sheet(item: $sharing) { snapshot in
            ShareImageSheet(source: .badges(snapshot), title: snapshot.title)
        }
    }

    private var header: some View {
        let legacyOnly = model.definitions.compactMap { definition -> (BadgeUniverseDefinition, WorkoutCollectionBadge)? in
            guard let badge = model.legacyBadge(for: definition), badge.isUnlocked,
                  model.award(for: definition) == nil else { return nil }
            return (definition, badge)
        }
        let recentModern = model.awards.values.sorted { a, b in
            if a.earnedAt != b.earnedAt { return a.earnedAt > b.earnedAt }
            return a.id < b.id
        }.prefix(3).compactMap { award -> RecentBadge? in
            guard let definition = model.definitions.first(where: { $0.id == award.badgeID }) else { return nil }
            return RecentBadge(definition: definition, year: award.year, date: award.earnedAt,
                               value: definition.valueForDisplay(award.value))
        }
        let recentLegacy = legacyOnly.compactMap { definition, badge -> RecentBadge? in
            guard let date = badge.earnedAt else { return nil }
            return RecentBadge(definition: definition, year: nil, date: date, value: badge.firstAwardValueText)
        }
        let recent = (recentModern + recentLegacy).sorted { a, b in
            if a.date != b.date { return a.date > b.date }
            return a.id < b.id
        }.prefix(3)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Badge Universe").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("badge-universe-collection")
            Text("\(model.awards.count + legacyOnly.count) earned · \(model.definitions.count) stages · \(Set(model.definitions.map(\.series)).count) series")
                .font(.subheadline).foregroundStyle(.secondary)
            if model.isRefreshing { ProgressView("Updating badges").accessibilityIdentifier("badge-universe-refreshing") }
            if model.refreshFailed { Text("Could not update badges. Pull to refresh.").font(.caption).foregroundStyle(.secondary) }
            if !recent.isEmpty {
                Text("Recently Earned").font(.headline)
                ForEach(Array(recent)) { badge in
                    let definition = badge.definition
                    NavigationLink {
                        BadgeUniverseDetailView(model: model, definition: definition, year: badge.year)
                    } label: {
                        HStack(spacing: DS.Spacing.md) {
                            BadgeUniverseArtwork(model: model, definition: definition, year: badge.year, unlocked: true).frame(width: 88, height: 88)
                            VStack(alignment: .leading) {
                                Text(definition.titleForDisplay).font(.subheadline.bold())
                                if let value = badge.value { Text(verbatim: value).font(.caption.bold()) }
                                Text(badge.date, format: .dateTime.year().month(.abbreviated).day())
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(DS.Spacing.sm)
                    .background {
                        RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [theme.accentColor.opacity(0.18), Color.primary.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.accentColor.opacity(0.35), lineWidth: 1))
                    .accessibilityIdentifier("badge-universe-recent-\(definition.id)")
                }
            }
        }
    }

    private var areaGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 10)], spacing: 10) {
            ForEach(areas, id: \.self) { key in
                let matching = model.definitions.filter { $0.collection == key }
                if let featured = matching.first(where: { $0.artworkName != nil }) ?? matching.first {
                    Button { area = key } label: {
                        HStack(spacing: 8) {
                            BadgeUniverseArtwork(model: model, definition: featured, year: selectedYear, unlocked: true)
                                .frame(width: 46, height: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(featured.collectionForDisplay).font(.caption.weight(.semibold)).lineLimit(2)
                                Text("\(matching.count) stages").font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: DS.Spacing.sm) {
            TextField("Search badges", text: $query).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("badge-universe-search")
            ViewThatFits(in: .horizontal) {
                HStack { filterPickers }
                VStack(alignment: .leading, spacing: 8) { filterPickers }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder private var filterPickers: some View {
                Picker("Area", selection: $area) {
                    Text("All Areas").tag("")
                    ForEach(areas, id: \.self) { raw in
                        Text(model.definitions.first(where: { $0.collection == raw })?.collectionForDisplay ?? raw).tag(raw)
                    }
                }
                .accessibilityIdentifier("badge-universe-area")
                Picker("Status", selection: $status) {
                    ForEach(BadgeUniverseStatus.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("badge-universe-status")
                Picker("Year", selection: $selectedYear) {
                    Text("Lifetime").tag(Optional<Int>.none)
                    ForEach(years, id: \.self) { Text(String($0)).tag(Optional($0)) }
                }
                .accessibilityIdentifier("badge-universe-year")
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
        case .pending: "Awaiting Evidence"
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
                .frame(width: 80, height: 80)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(definitions[0].collectionForDisplay).font(.caption).foregroundStyle(theme.accentColor)
                Text(definitions[0].seriesForDisplay).font(.headline).lineLimit(2)
                Text("\(earned.count) / \(definitions.count) stages")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let next = definitions.first(where: { !model.isEarned($0, year: year) }),
                   let best = model.best(for: next, year: year) {
                    ProgressView(value: next.lowerIsBetter ? min(1, next.threshold / max(best.value, 0.001)) : min(1, best.value / max(next.threshold, 0.001)))
                        .tint(theme.accentColor)
                    Text("Next: \(next.titleForDisplay)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(DS.Spacing.md)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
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
            Text(definition.collectionForDisplay).font(.subheadline).foregroundStyle(.secondary)
            if let award { Text(award.earnedAt, format: .dateTime.year().month(.abbreviated).day()).font(.caption.weight(.semibold)).foregroundStyle(theme.accentColor) }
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
    let model: BadgeUniverseModel
    let definition: BadgeUniverseDefinition
    let year: Int?
    let unlocked: Bool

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
    private var metal: Color {
        if tier < 0.34 { return Color(red: 0.78, green: 0.43, blue: 0.24) }
        if tier < 0.67 { return Color(red: 0.74, green: 0.81, blue: 0.85) }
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

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                if let name = model.artworkName(for: definition, year: year) {
                    Image(name).resizable().scaledToFit()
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
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .grayscale(unlocked ? 0 : 1).opacity(unlocked ? 1 : 0.52)
        .accessibilityHidden(true)
    }
}
