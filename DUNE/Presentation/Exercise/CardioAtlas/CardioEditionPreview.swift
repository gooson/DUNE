import SwiftUI
import UniformTypeIdentifiers

struct CardioEditionPreview: View {
    struct Input: Equatable {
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

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.session.id == rhs.session.id && lhs.session.date == rhs.session.date
                && lhs.session.activityType == rhs.session.activityType
                && lhs.session.duration == rhs.session.duration && lhs.session.distanceMeters == rhs.session.distanceMeters
                && lhs.metrics == rhs.metrics && lhs.layout == rhs.layout && lhs.theme == rhs.theme
                && lhs.location == rhs.location
        }
    }

    private struct Request: Equatable {
        let input: Input
        let source: WorkoutLocationPayload
        let format: HeroShareFormat
        let appearance: ColorScheme
        let showsDate: Bool
        let showsQR: Bool
        let locale: Locale
        let retry: Int
    }

    private struct MapKey: Equatable {
        let route: [WorkoutRoutePoint]
        let theme: AppTheme
        let appearance: ColorScheme
    }

    private struct RenderResult {
        let request: Request
        let image: UIImage?
        let missingMap: Bool
        let description: String
    }

    let session: CardioAtlasSession
    let metrics: CardioShareMetrics
    let location: WorkoutLocationPayload
    @State private var options = CardioEditionOptions()
    @Environment(\.appTheme) private var appTheme

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var format: HeroShareFormat = .feed
    @State private var showsDate = true
    @State private var showsQR = true
    @State private var appearance: ColorScheme = .light
    @State private var prepared: (source: WorkoutLocationPayload, trimmed: WorkoutLocationPayload)?
    @State private var cachedMap: (key: MapKey, image: UIImage)?
    @State private var result: RenderResult?
    @State private var retry = 0
    @State private var saving = false
    @State private var exportImage: UIImage?
    @State private var saveFailed = false

    private var request: Request? {
        guard let prepared, prepared.source == location else { return nil }
        let selection = options.selection(from: prepared.trimmed)
        let input = Input(
            session: session, metrics: options.publishedMetrics(metrics),
            layout: appearance == .light ? .record : .poster, theme: options.theme, location: selection
        )
        return Request(input: input, source: location, format: format, appearance: appearance, showsDate: showsDate,
                       showsQR: showsQR, locale: locale, retry: retry)
    }

    var body: some View {
        let request = request
        let currentResult = result?.request == request ? result : nil
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if let currentResult, let image = currentResult.image {
                    let input = currentResult.request.input
                    SharePosterImage(image: image, title: input.session.activityType.displayName)
                        .accessibilityLabel(input.card(map: nil, showsDate: showsDate).spokenSummary)
                        .accessibilityValue(Text(verbatim: currentResult.description))
                        .accessibilityIdentifier("edition-image")
                    if currentResult.missingMap {
                        Label(locationStatus(input.location, missingMap: true), systemImage: "exclamationmark.triangle")
                            .accessibilityIdentifier("edition-status")
                            .font(.subheadline.weight(.semibold))
                        Button("Try again") { retry += 1 }
                            .buttonStyle(.bordered)
                    } else {
                        Text(locationStatus(input.location, missingMap: false))
                            .accessibilityIdentifier("edition-status")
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
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(format.size, contentMode: .fit)
                        .frame(maxHeight: 430)
                }

                Picker("Format", selection: $format) {
                    Text("Feed 4:5").tag(HeroShareFormat.feed)
                    Text("Story 9:16").tag(HeroShareFormat.story)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("edition-format")
                LabeledContent("Theme") {
                    Picker("Theme", selection: $options.theme) {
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
                CardioEditionFields(
                    metrics: metrics, location: prepared?.trimmed ?? .init(),
                    hasRoute: !location.route.isEmpty, routeVisible: currentResult?.missingMap == false,
                    options: $options
                )
                if let currentResult, let image = currentResult.image {
                    actions(image)
                }
            }
            .frame(maxWidth: CardioEditionCard.size.width)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Share workout image")
        .navigationBarTitleDisplayMode(.inline)
        .tint(options.theme.accentColor)
        .onChange(of: appTheme, initial: true) { options.theme = appTheme }
        .onChange(of: location, initial: true) { _, source in
            prepared = (source, CardioEditionOptions().publishedLocation(source))
        }
        .task(id: request) {
            // Never offer the previous image while a new selection is rendering.
            guard !Task.isCancelled, let request, self.request == request else { return }
            result = nil
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            let input = request.input
            let key = MapKey(route: input.location.route, theme: input.theme, appearance: request.appearance)
            let map: UIImage?
            if key.route.isEmpty {
                cachedMap = nil
                map = nil
            } else if let cachedMap, cachedMap.key == key {
                map = cachedMap.image
            } else {
                map = try? await CardioEditionMap.snapshot(
                    location: input.location, layout: input.layout, theme: key.theme, scheme: key.appearance
                )
                guard !Task.isCancelled, self.request == request else { return }
                if let map { cachedMap = (key, map) }
            }
            guard !Task.isCancelled, self.request == request else { return }
            let image = Self.renderPoster(input, map: map, locale: request.locale,
                                          format: request.format, showsDate: request.showsDate,
                                          theme: key.theme, scheme: key.appearance, showsQR: request.showsQR)
            let missingMap = !key.route.isEmpty && map == nil
            var details = [
                String(localized: request.format.label), key.theme.displayName,
                key.appearance == .light ? String(localized: "Light appearance") : String(localized: "Dark appearance"),
                locationStatus(input.location, missingMap: missingMap)
            ]
            if request.showsQR { details.append(String(localized: "Show app QR code")) }
            result = RenderResult(request: request, image: image, missingMap: missingMap,
                                  description: details.joined(separator: ", "))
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

    private func locationStatus(_ selection: WorkoutLocationPayload, missingMap: Bool) -> String {
        var items = [selection.place?.name].compactMap { $0 }
        if missingMap {
            items.append(String(localized: "Map unavailable. The image leaves out the map and route."))
        } else if !selection.route.isEmpty {
            items.append(String(localized: "Route · First and last 300 m hidden"))
        } else if options.route, !location.route.isEmpty {
            items.append(String(localized: "Route hidden by endpoint trimming"))
        }
        return items.isEmpty ? String(localized: "Location excluded") : items.joined(separator: " · ")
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
                preview: SharePreview(session.activityType.displayName, image: Image(uiImage: image))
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
