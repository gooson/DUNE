import SwiftUI

struct CardioEditionShareView: View {
    let session: CardioAtlasSession
    let metrics: CardioShareMetrics
    let location: WorkoutLocationPayload

    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var options = CardioEditionOptions()
    @State private var trimmed = WorkoutLocationPayload()
    @State private var preview: CardioEditionPreview.Input?

    private var accent: Color { options.theme.accentColor }
    private var choices: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                choices {
                    styleButton(.record, "Record Card", icon: "sun.max")
                    styleButton(.poster, "Route Poster", icon: "moon.stars")
                }

                VStack(spacing: DS.Spacing.sm) {
                    metric("Workout Weather", value: metrics.weather, enabled: $options.weather, id: "edition-weather")
                    Divider()
                    metric("Average Pace", value: metrics.pace.map {
                        let seconds = Int($0.rounded())
                        return String(format: "%d:%02d /km", seconds / 60, seconds % 60)
                    }, enabled: $options.pace, id: "edition-pace")
                    Divider()
                    metric("Average Heart Rate", value: metrics.heartRate.map {
                        $0.formatted(.number.precision(.fractionLength(0))) + " bpm"
                    }, enabled: $options.heart, id: "edition-heart")
                }
                .padding(DS.Spacing.md)
                .background(panel)

                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Toggle("Share Location", isOn: $options.location)
                        .disabled(location.route.isEmpty && location.place == nil)
                        .accessibilityIdentifier("edition-location")
                        .padding(DS.Spacing.md)
                        .background(panel)
                    Text(locationHint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Card Theme").font(.subheadline.weight(.semibold))
                    choices {
                        themeButton(.desertWarm, "Dune", id: "edition-dune")
                        themeButton(.contourAtlas, "Contour", id: "edition-contour")
                    }
                }
            }
            .font(.body.weight(.medium))
            .frame(maxWidth: 500)
            .padding(DS.Spacing.lg)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                preview = CardioEditionPreview.Input(
                    session: session, metrics: options.publishedMetrics(metrics),
                    layout: options.layout, theme: options.theme,
                    location: options.location ? trimmed : WorkoutLocationPayload()
                )
            } label: {
                Label("Image Preview", systemImage: "chevron.forward")
                    .frame(maxWidth: 460, minHeight: 36)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("edition-preview")
            .padding(DS.Spacing.lg)
            .background(.regularMaterial)
        }
        .tint(accent)
        .navigationTitle("Share Card")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $preview) { input in
            CardioEditionPreview(input: input)
        }
        .onChange(of: options.location ? location : nil, initial: true) { _, source in
            trimmed = source.map { options.publishedLocation($0) } ?? WorkoutLocationPayload()
        }
        .onChange(of: appTheme, initial: true) {
            options.theme = appTheme == .contourAtlas ? .contourAtlas : .desertWarm
        }
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: DS.Radius.lg)
            .fill(options.theme.cardBackground)
            .stroke(accent.opacity(0.22), lineWidth: 1)
    }

    private var locationHint: String {
        if location.route.isEmpty {
            return location.place == nil
                ? String(localized: "Location not recorded")
                : String(localized: "Only the place name will appear when enabled.")
        }
        if options.location, trimmed.route.isEmpty {
            return location.place == nil
                ? String(localized: "Route hidden by endpoint trimming")
                : String(localized: "The route is too short. Only the place name will appear.")
        }
        return String(localized: "Show the recorded location and map. The first and last 300 m stay hidden.")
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

    private func styleButton(_ layout: CardioShareLayout, _ title: LocalizedStringKey, icon: String) -> some View {
        choice(selected: options.layout == layout, id: "edition-" + layout.rawValue) {
            options.layout = layout
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private func themeButton(_ theme: AppTheme, _ title: String, id: String) -> some View {
        choice(selected: options.theme == theme, id: id) {
            options.theme = theme
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Circle().fill(theme.accentColor).frame(width: 12, height: 12)
                Text(verbatim: title)
            }
        }
    }

    private func choice<Content: View>(
        selected: Bool, id: String, action: @escaping () -> Void, @ViewBuilder label: () -> Content
    ) -> some View {
        Button(action: action) {
            label()
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.vertical, DS.Spacing.xs)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(accent.opacity(selected ? 0.14 : 0.03), in: .rect(cornerRadius: DS.Radius.md))
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.md)
                        .strokeBorder(accent.opacity(selected ? 1 : 0.25), lineWidth: selected ? 2 : 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}
