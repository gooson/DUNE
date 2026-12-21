import SwiftUI
import UniformTypeIdentifiers

/// This screen owns a frozen, privacy-filtered selection. Editing it creates a new preview.
struct CardioEditionPreview: View {
    struct Input: Hashable {
        private let id = UUID()
        let session: CardioAtlasSession
        let metrics: CardioShareMetrics
        let layout: CardioShareLayout
        let theme: AppTheme
        let location: WorkoutLocationPayload

        func card(map: UIImage?, showsDate: Bool = true) -> CardioEditionCard {
            CardioEditionCard(
                session: session, metrics: metrics, layout: layout, theme: theme,
                location: location, mapImage: map, showsDate: showsDate
            )
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private struct RenderResult {
        let request: String
        let image: UIImage?
        let missingMap: Bool
    }

    let input: Input
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var format: HeroShareFormat = .feed
    @State private var showsDate = false
    @State private var showsQR = false
    @State private var theme: AppTheme
    @State private var appearance: ColorScheme
    @State private var result: RenderResult?
    @State private var retry = 0
    @State private var saving = false
    @State private var exportImage: UIImage?
    @State private var saveFailed = false

    init(input: Input) {
        self.input = input
        _theme = State(initialValue: input.theme)
        _appearance = State(initialValue: input.layout == .record ? .light : .dark)
    }

    private var request: String {
        "\(retry)|\(format.rawValue)|\(showsDate)|\(showsQR)|\(theme.rawValue)|\(appearance)|\(locale.identifier)"
    }

    private var currentResult: RenderResult? {
        guard let result, result.request == request else { return nil }
        return result
    }

    var body: some View {
        let request = request
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if let currentResult, let image = currentResult.image {
                    SharePosterImage(image: image, title: input.session.activityType.displayName)
                        .accessibilityLabel(input.card(map: nil, showsDate: showsDate).spokenSummary)
                        .accessibilityIdentifier("edition-image")
                    if currentResult.missingMap {
                        Label(locationStatus(missingMap: true), systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                        Button("Try again") { retry += 1 }
                            .buttonStyle(.bordered)
                    } else {
                        Text(locationStatus(missingMap: false))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else if currentResult != nil {
                    ContentUnavailableView {
                        Label("Image unavailable", systemImage: "photo")
                    } actions: {
                        Button("Try again") { retry += 1 }
                    }
                } else {
                    ProgressView("Preparing image")
                        .frame(maxWidth: .infinity, minHeight: 280)
                }

                Picker("Format", selection: $format) {
                    Text("Feed 4:5").tag(HeroShareFormat.feed)
                    Text("Story 9:16").tag(HeroShareFormat.story)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("edition-format")
                LabeledContent("Theme") {
                    Picker("Theme", selection: $theme) {
                        ForEach(AppTheme.allCases, id: \.self) { choice in
                            Text(choice.displayNameResource).tag(choice)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("edition-theme")
                }
                Picker("Appearance", selection: $appearance) {
                    Text("Light appearance").tag(ColorScheme.light)
                    Text("Dark appearance").tag(ColorScheme.dark)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("edition-appearance")
                Toggle("Show date", isOn: $showsDate)
                    .accessibilityIdentifier("edition-date")
                Toggle("Show app QR code", isOn: $showsQR)
                    .accessibilityIdentifier("edition-qr")
                if let currentResult, let image = currentResult.image {
                    actions(image)
                }
            }
            .frame(maxWidth: CardioEditionCard.size.width)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Image Preview")
        .navigationBarTitleDisplayMode(.inline)
        .tint(theme.accentColor)
        .task(id: request) {
            result = nil
            let map = try? await CardioEditionMap.snapshot(
                location: input.location, layout: input.layout, theme: theme, scheme: appearance
            )
            await Task.yield()
            guard !Task.isCancelled, self.request == request else { return }
            let missingMap = !input.location.route.isEmpty && map == nil
            let image = Self.renderPoster(input, map: map, locale: locale,
                                          format: format, showsDate: showsDate,
                                          theme: theme, scheme: appearance, showsQR: showsQR)
            guard !Task.isCancelled, self.request == request else { return }
            result = RenderResult(request: request, image: image, missingMap: missingMap)
        }
        .fileExporter(isPresented: $saving, item: exportImage.map { EditionPNG(image: $0) },
                      contentTypes: [.png], defaultFilename: "DUNE") { output in
            if case .failure = output { saveFailed = true }
            exportImage = nil
        }
        .alert("Couldn’t save the image", isPresented: $saveFailed) {
            Button("Done", role: .cancel) {}
        }
    }

    private func locationStatus(missingMap: Bool) -> String {
        if missingMap {
            return String(localized: "Map unavailable. The image leaves out the map and route.")
        }
        if !input.location.route.isEmpty {
            return String(localized: "Location shared · First and last 300 m hidden")
        }
        return input.location.place == nil
            ? String(localized: "Location excluded")
            : String(localized: "Only the place name is shown")
    }

    private func actions(_ image: UIImage) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Button {
                exportImage = image
                saving = true
            } label: {
                Label("Save Image", systemImage: "folder").frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Choose where to save the PNG in Files.")
            .accessibilityIdentifier("edition-save")
            ShareLink(
                item: EditionPNG(image: image),
                preview: SharePreview(input.session.activityType.displayName, image: Image(uiImage: image))
            ) {
                Label("Share Image", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("edition-share")
        }
        .font(.subheadline.weight(.semibold))
    }

    static func renderPoster(_ input: Input, map: UIImage?, locale: Locale,
                             format: HeroShareFormat, showsDate: Bool,
                             theme: AppTheme? = nil, scheme: ColorScheme? = nil,
                             showsQR: Bool = false) -> UIImage? {
        let chosenTheme = theme ?? input.theme
        let chosenScheme = scheme ?? (input.layout == .record ? .light : .dark)
        let card = CardioEditionCard(
            session: input.session, metrics: input.metrics, layout: input.layout,
            theme: chosenTheme, location: input.location, mapImage: map, showsDate: showsDate,
            shareAppearance: chosenScheme)
        let renderer = ImageRenderer(content: card
            .environment(\.locale, locale)
            .environment(\.colorScheme, chosenScheme)
            .environment(\.dynamicTypeSize, .medium))
        renderer.proposedSize = ProposedViewSize(CardioEditionCard.size)
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return SpecializedSharePoster.render(card: image, format: format,
                                             theme: chosenTheme, scheme: chosenScheme, showsQR: showsQR)
    }

    static func render(_ input: Input, map: UIImage?, locale: Locale) -> UIImage? {
        let card = input.card(map: map)
        let renderer = ImageRenderer(content: card
            .environment(\.locale, locale)
            .environment(\.colorScheme, input.layout == .record ? .light : .dark)
            .environment(\.dynamicTypeSize, .medium))
        renderer.proposedSize = ProposedViewSize(CardioEditionCard.size)
        renderer.scale = 3
        return renderer.uiImage
    }
}

struct EditionPNG: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            guard let data = item.image.pngData() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName("DUNE.png")
    }
}
