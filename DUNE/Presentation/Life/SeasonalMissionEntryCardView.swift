import SwiftUI

/// Card content only. Each tab owns its NavigationLink and NavigationStack.
struct SeasonalMissionEntryCard: View {
    let model: SeasonalMissionModel
    @Environment(\.appTheme) private var theme
    @State private var featured: SeasonalMissionOccurrence?
    @State private var featuredStatus: SeasonalMissionDisplayStatus = .upcoming

    var body: some View {
        StandardCard {
            HStack(spacing: DS.Spacing.md) {
                if let featured {
                    SeasonalMissionArtworkView(occurrence: featured)
                        .frame(width: 76, height: 76)
                } else {
                    Image(systemName: "seal.fill")
                        .font(.largeTitle).foregroundStyle(theme.accentColor)
                        .frame(width: 60, height: 60)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Limited-Time Missions").font(.headline)
                    if let featured {
                        Text(featured.definition.title.localized)
                            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Text(featuredStatus.title)
                            .font(.caption).foregroundStyle(theme.accentColor)
                    } else {
                        Text("Explore your annual badge collection.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: DS.Spacing.xs)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityIdentifier("seasonal-mission-entry")
        .onChange(of: model.referenceDate, initial: true) { rebuild() }
        .onChange(of: model.awards.count) { rebuild() }
        .onChange(of: model.isRefreshing) { rebuild() }
        .onChange(of: model.interestRegions) { rebuild() }
    }

    private func rebuild() {
        featured = model.featuredOccurrence
        if let featured { featuredStatus = .init(model: model, occurrence: featured) }
    }
}
