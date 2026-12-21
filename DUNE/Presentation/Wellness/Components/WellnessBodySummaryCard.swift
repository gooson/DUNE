import SwiftUI

/// Body measurements, ordered consistently even when some metrics are missing.
struct WellnessBodySummaryCard: View {
    let cards: [VitalCardData]
    let comparisons: [HealthMetric.Category: WellnessBodyComparison]
    let onAdd: () -> Void
    var onImport: (() -> Void)? = nil
    var latestInBody: InBodyMeasurementRecord? = nil
    var importResult: InBodyImportResult? = nil
    var onDismissImportResult: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var bodyCards: [VitalCardData] {
        let order: [HealthMetric.Category] = [.weight, .bodyFat, .leanBodyMass, .bmi]
        return order.compactMap { category in cards.first { $0.category == category } }
    }

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                NavigationLink(value: BodyHistoryDestination()) {
                    CardNavigationHeader {
                        Label("Body Changes", systemImage: "figure.stand")
                            .font(DS.Typography.sectionTitle)
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("wellness-link-bodyhistory")

                if let receipt = importResult {
                    HStack(spacing: DS.Spacing.sm) {
                        Image(systemName: "checkmark.circle.fill")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            if receipt.savedCount > 0 {
                                Text("Saved InBody records (\(receipt.savedCount))")
                                    .fontWeight(.semibold)
                            }
                            if receipt.updatedCount > 0 {
                                Text("Missing grades added (\(receipt.updatedCount))")
                                    .fontWeight(.semibold)
                            }
                            if receipt.overwrittenCount > 0 {
                                Text("InBody records updated (\(receipt.overwrittenCount))")
                                    .fontWeight(.semibold)
                            }
                            if receipt.skippedCount > 0 {
                                HStack(spacing: DS.Spacing.xxs) {
                                    Text("Already Saved")
                                    Text(receipt.skippedCount.formatted())
                                }
                            }
                            if receipt.syncFailedCount > 0 {
                                HStack(spacing: DS.Spacing.xxs) {
                                    Text("Health App Sync Needs Retry")
                                    Text(receipt.syncFailedCount.formatted())
                                }
                                .foregroundStyle(DS.Color.caution)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("wellness-inbody-receipt")
                        Spacer(minLength: 0)
                        if let onDismissImportResult {
                            Button(action: onDismissImportResult) {
                                Image(systemName: "xmark")
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Dismiss")
                            .accessibilityIdentifier("wellness-inbody-receipt-dismiss")
                        }
                    }
                    .font(dynamicTypeSize.isAccessibilitySize ? .body : .caption)
                    .foregroundStyle(DS.Color.positive)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(DS.Color.positive.opacity(0.10), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                }

                if bodyCards.isEmpty {
                    Text("No body records yet. Add a record to follow changes over time.")
                        .font(.subheadline)
                        .foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: DS.Spacing.md) {
                        ForEach(bodyCards) { card in
                            metricLink(card)
                        }
                    }
                } else {
                    Grid(horizontalSpacing: DS.Spacing.sm, verticalSpacing: DS.Spacing.sm) {
                        GridRow(alignment: .top) {
                            metricCell(.weight)
                            metricCell(.bodyFat)
                        }
                        GridRow(alignment: .top) {
                            metricCell(.leanBodyMass)
                            metricCell(.bmi)
                        }
                    }
                }

                Divider()

                if let latestInBody {
                    NavigationLink(value: InBodyReportDestination(id: latestInBody.id)) {
                        CardNavigationHeader {
                            HStack(spacing: DS.Spacing.md) {
                                Image(systemName: "doc.text.viewfinder")
                                    .foregroundStyle(DS.Color.body)
                                    .frame(width: 36, height: 36)
                                    .background(DS.Color.body.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text("Latest InBody Result")
                                        .font(.subheadline.weight(.semibold))
                                    Text(latestInBody.date, format: .dateTime.year().month().day().hour().minute())
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("wellness-inbody-latest")
                }

                actionButtons(horizontal: !dynamicTypeSize.isAccessibilitySize)
            }
        }
    }

    private func actionButtons(horizontal: Bool) -> some View {
        Group {
            if horizontal {
                HStack(spacing: DS.Spacing.sm) { actionContents }
            } else {
                VStack(spacing: DS.Spacing.sm) { actionContents }
            }
        }
    }

    @ViewBuilder
    private var actionContents: some View {
        Button(action: onAdd) {
            Label("Add Body Record", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: DS.Radius.md))
        .tint(DS.Color.body)
        .accessibilityIdentifier("wellness-add-body-record")

        if let onImport {
            Button(action: onImport) {
                Label("Import InBody Results", systemImage: "doc.viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(.center)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: DS.Radius.md))
            .tint(.accentColor)
            .accessibilityIdentifier("wellness-import-inbody")
        }
    }

    @ViewBuilder
    private func metricCell(_ category: HealthMetric.Category) -> some View {
        if let card = bodyCards.first(where: { $0.category == category }) {
            metricLink(card)
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }

    private func metricLink(_ card: VitalCardData) -> some View {
        NavigationLink(value: card.metric) {
            WellnessMetricCard(data: card, comparison: comparisons[card.category], isBodyMetric: true)
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("wellness-card-\(card.category.rawValue)")
    }
}

#Preview("No body records") {
    NavigationStack {
        WellnessBodySummaryCard(cards: [], comparisons: [:], onAdd: {})
            .padding()
    }
}
