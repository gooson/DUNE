import SwiftUI

struct ActivityRingBadgesView: View {
    let model: BadgeUniverseModel
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = Filter.all

    private enum Filter: String, CaseIterable {
        case all, earned, locked
        var label: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .earned: "Earned"
            case .locked: "Not Earned"
            }
        }
    }

    private var visible: [BadgeUniverseDefinition] {
        model.ringDefinitions.filter { filter == .all || model.isEarned($0) == (filter == .earned) }
    }

    private var featured: BadgeUniverseDefinition? {
        if filter == .locked { return visible.first }
        return visible.filter { model.isEarned($0) }.max {
            (model.award(for: $0)?.earnedAt ?? .distantPast) < (model.award(for: $1)?.earnedAt ?? .distantPast)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text("Activity & Training").font(.subheadline.bold()).foregroundStyle(theme.accentColor)
                if let featured {
                    StandardCard {
                        NavigationLink {
                            BadgeUniverseDetailView(model: model, definition: featured, year: nil)
                        } label: {
                            VStack(spacing: DS.Spacing.sm) {
                                HStack {
                                    Text(filter == .locked ? "Next badge" : "Recently earned")
                                    Spacer()
                                    if let award = model.award(for: featured) {
                                        Text(award.earnedAt, format: .dateTime.month().day())
                                    } else {
                                        progress(for: featured)
                                    }
                                    Image(systemName: "chevron.right")
                                }
                                .font(.subheadline.bold()).foregroundStyle(theme.accentColor)
                                BadgeUniverseArtwork(model: model, definition: featured, year: nil,
                                                     unlocked: model.isEarned(featured))
                                    .frame(height: 175)
                                Text(featured.titleForDisplay).font(.title2.bold())
                                Text(featured.criterionForDisplay).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("activity-rings-featured")
                    }
                }
                let count = model.ringDefinitions.filter { model.isEarned($0) }.count
                HStack {
                    Text("Activity Rings").font(.headline)
                    Text(verbatim: "\(count) / \(model.ringDefinitions.count)").font(.subheadline)
                    Spacer()
                }
                HStack(spacing: 4) {
                    ForEach(Filter.allCases, id: \.self) { option in
                        Button { filter = option } label: {
                            Text(option.label).font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(filter == option ? theme.accentColor.opacity(0.2) : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == option ? .isSelected : [])
                        .accessibilityIdentifier("activity-rings-filter-\(option.rawValue)")
                    }
                }
                .padding(4).background(.primary.opacity(0.06), in: Capsule())
                if visible.isEmpty {
                    ContentUnavailableView("No matching badges", systemImage: "medal")
                }
                let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 3)
                LazyVGrid(columns: columns, spacing: DS.Spacing.lg) {
                    ForEach(visible) { definition in
                        NavigationLink {
                            BadgeUniverseDetailView(model: model, definition: definition, year: nil)
                        } label: {
                            VStack(spacing: 6) {
                                BadgeUniverseArtwork(model: model, definition: definition, year: nil,
                                                     unlocked: model.isEarned(definition))
                                    .frame(height: 100)
                                Text(definition.titleForDisplay).font(.subheadline.bold())
                                if let award = model.award(for: definition) {
                                    Text(award.earnedAt, format: .dateTime.month().day()).font(.caption)
                                } else {
                                    let current = model.best(for: definition)?.value ?? 0
                                    progress(for: definition)
                                    .font(.caption).minimumScaleFactor(0.75)
                                    ProgressView(value: min(current, definition.threshold), total: definition.threshold)
                                        .tint(theme.accentColor)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("activity-rings-badge-\(definition.id)")
                    }
                }
            }
            .padding().frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .navigationTitle("Badge Collection")
        .navigationBarTitleDisplayMode(.inline)
        .background { DetailWaveBackground() }
    }

    private func progress(for badge: BadgeUniverseDefinition) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "lock")
            Text(verbatim: "\(Int(model.best(for: badge)?.value ?? 0)) / \(Int(badge.threshold))")
            Text("Days")
        }
    }
}
