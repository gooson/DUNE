import SwiftUI

struct NightSleepVitalsCard: View {
    typealias Vital = NightSleepInsights.Vital

    let vitals: [Vital]
    var embedded = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: Vital.Kind = .heartRate

    private var measuredCount: Int { vitals.count { $0.status != .unmeasured } }

    var body: some View {
        if embedded {
            content
        } else {
            StandardCard { content }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    heading
                    Spacer(minLength: DS.Spacing.sm)
                    status
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    heading
                    status
                }
            }
            if !embedded { summaryLabel }

            if dynamicTypeSize.isAccessibilitySize {
                vitalRows
            } else {
                ViewThatFits(in: .horizontal) {
                    vitalChart
                    vitalRows
                }
            }

            if let selected = vitals.first(where: { $0.kind == selection }) {
                reading(selected)
            }
            if embedded && vitals.contains(where: { $0.status == .calibrating }) {
                Text("Your usual range needs at least 7 previous nights for each measurement.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("dashboard-recovery-range-requirement")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("night-sleep-vitals-card")
    }

    private var summaryLabel: some View {
        Text(summary)
            .font(embedded ? .caption : .title3.weight(.semibold))
            .foregroundStyle(embedded ? Color.secondary : Color.primary)
            .accessibilityIdentifier("night-sleep-vitals-status")
    }

    @ViewBuilder
    private var status: some View {
        if embedded { summaryLabel } else { coverage }
    }

    private var vitalChart: some View {
        HStack(alignment: .top, spacing: DS.Spacing.xs) {
            if !embedded {
                VStack(spacing: 0) {
                    ForEach([Vital.Status.high, .typical, .low], id: \.self) { status in
                        Text(status.bandTitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(height: 24)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)
            }
            ForEach(vitals) { vital in
                vitalButton(vital, compact: true)
            }
        }
    }

    private var vitalRows: some View {
        VStack(spacing: DS.Spacing.xs) {
            ForEach(vitals) { vital in
                vitalButton(vital, compact: false)
            }
        }
    }

    private var heading: some View {
        Label("Overnight Vital Signs", systemImage: "waveform.path.ecg")
            .font(.headline)
            .foregroundStyle(DS.Color.sleep)
            .accessibilityAddTraits(.isHeader)
    }

    private var coverage: some View {
        Text("\(measuredCount) of \(vitals.count) measured")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
    }

    private var summary: String {
        let outliers = vitals.filter { $0.status == .high || $0.status == .low }
        if let vital = outliers.first, outliers.count == 1 {
            return vital.status == .high
                ? String(localized: "\(vital.kind.title) is above your usual range")
                : String(localized: "\(vital.kind.title) is below your usual range")
        }
        if !outliers.isEmpty { return String(localized: "\(outliers.count) outside your usual range") }
        if measuredCount == 0 { return String(localized: "No measurements for this night") }
        if vitals.contains(where: { $0.status == .calibrating }) {
            return String(localized: "Learning your usual ranges")
        }
        return String(localized: "All \(measuredCount) measured in usual range")
    }

    private func vitalButton(_ vital: Vital, compact: Bool) -> some View {
        let isSelected = vital.kind == selection
        return Button {
            selection = vital.kind
        } label: {
            Group {
                if compact {
                    VStack(spacing: DS.Spacing.xs) {
                        plotColumn(vital)
                        Image(systemName: vital.kind.icon)
                            .font(.caption.weight(.semibold))
                        Text(vital.kind.shortTitle)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        if !embedded {
                            Text(vital.status.bandTitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .multilineTextAlignment(.center)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            vitalRowLabel(vital).fixedSize()
                            Spacer(minLength: DS.Spacing.sm)
                            Text(vital.status.bandTitle).foregroundStyle(.secondary).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            vitalRowLabel(vital)
                            Text(vital.status.bandTitle).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, DS.Spacing.sm)
                }
            }
            .frame(minWidth: compact ? 44 : 0, maxWidth: .infinity, minHeight: 44)
            .padding(.bottom, compact ? DS.Spacing.xs : 0)
            .background(isSelected ? DS.Color.sleep.opacity(0.10) : .clear, in: .rect(cornerRadius: DS.Radius.sm))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(vital.kind.title)
        .accessibilityValue(accessibleReading(for: vital))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("night-sleep-vital-\(vital.kind.identifier)")
    }

    private func vitalRowLabel(_ vital: Vital) -> some View {
        Label(vital.kind.title, systemImage: vital.kind.icon)
    }

    private func accessibleReading(for vital: Vital) -> String {
        guard let value = vital.value else { return vital.status.bandTitle }
        return "\(vital.kind.formatted(value)), \(vital.status.bandTitle)"
    }

    private func plotColumn(_ vital: Vital) -> some View {
        VStack(spacing: 0) {
            if embedded && (vital.status == .unmeasured || vital.status == .calibrating) {
                Text(vital.status.bandTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(height: 44)
            } else {
                band(vital, status: .high)
                band(vital, status: .typical)
                band(vital, status: .low)
            }
        }
        .accessibilityHidden(true)
    }

    private func band(_ vital: Vital, status: Vital.Status) -> some View {
        Rectangle()
            .fill(status == .typical ? DS.Color.sleep.opacity(0.13) : .secondary.opacity(0.07))
            .overlay {
                if vital.status == status {
                    if status == .typical {
                        Circle()
                            .strokeBorder(DS.Color.sleep, lineWidth: 2.5)
                            .frame(width: 11, height: 11)
                            .offset(y: plotOffset(for: vital))
                    } else {
                        Image(systemName: "triangle.fill")
                            .font(.system(size: 10))
                            .rotationEffect(.degrees(status == .low ? 180 : 0))
                            .foregroundStyle(DS.Color.caution)
                    }
                }
            }
            .frame(height: embedded ? (status == .typical ? 16 : 14) : 24)
    }

    private func plotOffset(for vital: Vital) -> CGFloat {
        guard let range = vital.range, let value = vital.value, range.lowerBound < range.upperBound else { return 0 }
        let position = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGFloat(0.5 - position) * (embedded ? 5 : 10)
    }

    @ViewBuilder
    private func reading(_ vital: Vital) -> some View {
        if embedded {
            ViewThatFits(in: .horizontal) {
                HStack {
                    readingValue(vital).fixedSize()
                    Spacer(minLength: DS.Spacing.sm)
                    Text(readingNote(for: vital)).fixedSize()
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    readingValue(vital)
                    Text(readingNote(for: vital))
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("night-sleep-vital-reading")
        } else {
            InlineCard {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(vital.kind.readingTitle).font(.subheadline.weight(.semibold))
                    if let value = vital.value {
                        Text(vital.kind.formatted(value))
                            .font(.headline.monospacedDigit())
                    }
                    Text(readingNote(for: vital))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("night-sleep-vital-reading")
        }
    }

    private func readingValue(_ vital: Vital) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(vital.kind.readingTitle)
            if let value = vital.value { Text(vital.kind.formatted(value)).monospacedDigit() }
        }
        .font(.subheadline.weight(.semibold))
    }

    private func readingNote(for vital: Vital) -> String {
        if let range = vital.range, vital.value != nil {
            let lower = vital.kind.formatted(range.lowerBound)
            let upper = vital.kind.formatted(range.upperBound)
            return String(localized: "Usual range \(lower)–\(upper)")
        }
        return vital.status == .unmeasured
            ? String(localized: "No measurement for this night")
            : String(localized: "More nights are needed to calculate your usual range")
    }
}

private extension NightSleepInsights.Vital.Status {
    var bandTitle: String {
        switch self {
        case .high: String(localized: "High")
        case .typical: String(localized: "Usual")
        case .low: String(localized: "Low")
        case .unmeasured: String(localized: "Unmeasured")
        case .calibrating: String(localized: "Learning")
        }
    }
}

private extension NightSleepInsights.Vital.Kind {
    var title: String {
        switch self {
        case .heartRate: String(localized: "Heart Rate")
        case .respiratoryRate: String(localized: "Respiratory Rate")
        case .wristTemperature: String(localized: "Wrist Temperature")
        case .oxygenSaturation: String(localized: "Blood Oxygen")
        case .sleepDuration: String(localized: "Sleep Duration")
        }
    }

    var shortTitle: String {
        switch self {
        case .respiratoryRate: String(localized: "Breathing")
        case .wristTemperature: String(localized: "Wrist Temp")
        case .oxygenSaturation: String(localized: "Oxygen")
        case .sleepDuration: String(localized: "Sleep")
        default: title
        }
    }

    var readingTitle: String {
        self == .wristTemperature ? String(localized: "Wrist Temperature Change") : title
    }

    var icon: String {
        switch self {
        case .heartRate: "heart.fill"
        case .respiratoryRate: "lungs.fill"
        case .wristTemperature: "thermometer.medium"
        case .oxygenSaturation: "drop.fill"
        case .sleepDuration: "bed.double.fill"
        }
    }

    var identifier: String {
        switch self {
        case .heartRate: "heart-rate"
        case .respiratoryRate: "respiratory-rate"
        case .wristTemperature: "wrist-temperature"
        case .oxygenSaturation: "oxygen-saturation"
        case .sleepDuration: "sleep-duration"
        }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .heartRate:
            String(localized: "\(value.formatted(.number.precision(.fractionLength(0)))) bpm")
        case .respiratoryRate:
            String(localized: "\(value.formatted(.number.precision(.fractionLength(1)))) breaths/min")
        case .wristTemperature:
            String(localized: "\(value.formatted(.number.sign(strategy: .always(includingZero: false)).precision(.fractionLength(1))))°C")
        case .oxygenSaturation:
            (value / 100).formatted(.percent.precision(.fractionLength(0)))
        case .sleepDuration:
            NightSleepDuration.formatted(minutes: value)
        }
    }
}
