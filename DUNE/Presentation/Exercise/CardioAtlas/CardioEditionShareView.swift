import SwiftUI

struct CardioEditionFields: View {
    let metrics: CardioShareMetrics
    let location: WorkoutLocationPayload
    let hasRoute: Bool
    let routeVisible: Bool

    @Binding var options: CardioEditionOptions
    @State private var expanded = false

    var body: some View {
        Button {
            expanded.toggle()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Visible items").font(.body.weight(.semibold))
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
        .accessibilityIdentifier("edition-items")

        if expanded {
            metric("Average Pace", value: metrics.pace.map {
                CardioEditionCard.paceValue($0) + " /km"
            }, enabled: $options.pace, id: "edition-pace")
            metric("Average Heart Rate", value: metrics.heartRate.map {
                $0.formatted(.number.precision(.fractionLength(0))) + " bpm"
            }, enabled: $options.heart, id: "edition-heart")
            metric("Workout Weather", value: metrics.weather, enabled: $options.weather, id: "edition-weather")
            if let name = location.place?.name, !name.isEmpty {
                metric("Place name", value: name, enabled: $options.place, id: "edition-place")
            }
            if hasRoute {
                Toggle("Workout route", isOn: $options.route)
                    .accessibilityIdentifier("edition-route")
                Text("The first and last 300 m of the route stay hidden.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var summary: String {
        var items: [String] = []
        if options.pace, metrics.pace != nil { items.append(String(localized: "Pace")) }
        if options.heart, metrics.heartRate != nil { items.append(String(localized: "Heart Rate")) }
        if options.weather, metrics.weather != nil { items.append(String(localized: "Weather")) }
        if options.place, let name = location.place?.name, !name.isEmpty { items.append(String(localized: "Place")) }
        if options.route, routeVisible, !location.route.isEmpty { items.append(String(localized: "Route")) }
        return items.isEmpty ? String(localized: "Basic workout details") : items.joined(separator: " · ")
    }

    private func metric(_ title: LocalizedStringKey, value: String?, enabled: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: Binding(get: { value != nil && enabled.wrappedValue }, set: { enabled.wrappedValue = $0 })) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(title)
                Text(value ?? String(localized: "Not recorded"))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(value == nil)
        .accessibilityIdentifier(id)
    }
}
