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

        func card(map: UIImage?) -> CardioEditionCard {
            CardioEditionCard(
                session: session, metrics: metrics, layout: layout, theme: theme,
                location: location, mapImage: map
            )
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    let input: Input
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var image: UIImage?
    @State private var failed = false
    @State private var missingMap = false
    @State private var retry = 0
    @State private var saving = false
    @State private var saveFailed = false

    var body: some View {
        ScrollView {
            if let image {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel(input.card(map: nil).spokenSummary)
                        .accessibilityIdentifier("edition-image")
                    if missingMap {
                        Label(locationStatus, systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                        Button("Try again") {
                            self.image = nil
                            retry += 1
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Text(locationStatus)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    actions(image)
                }
                .frame(maxWidth: CardioEditionCard.size.width)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity)
            } else if failed {
                ContentUnavailableView {
                    Label("Image unavailable", systemImage: "photo")
                } actions: {
                    Button("Try again") { retry += 1 }
                }
            } else {
                ProgressView("Preparing image").padding(DS.Spacing.xxl)
            }
        }
        .navigationTitle("Image Preview")
        .navigationBarTitleDisplayMode(.inline)
        .tint(input.theme.accentColor)
        .task(id: retry) {
            failed = false
            let map = try? await CardioEditionMap.snapshot(
                location: input.location, layout: input.layout, theme: input.theme
            )
            await Task.yield()
            guard !Task.isCancelled else { return }
            missingMap = !input.location.route.isEmpty && map == nil
            image = Self.render(input, map: map, locale: locale)
            failed = image == nil
        }
        .fileExporter(isPresented: $saving, item: image.map { EditionPNG(image: $0) },
                      contentTypes: [.png], defaultFilename: "DUNE") { result in
            if case .failure = result { saveFailed = true }
        }
        .alert("Couldn’t save the image", isPresented: $saveFailed) {
            Button("Done", role: .cancel) {}
        }
    }

    private var locationStatus: String {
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
            Button { saving = true } label: {
                Label("Save Image", systemImage: "folder").frame(minHeight: 34)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Choose where to save the PNG in Files.")
            .accessibilityIdentifier("edition-save")
            ShareLink(
                item: EditionPNG(image: image),
                preview: SharePreview(input.session.activityType.displayName, image: Image(uiImage: image))
            ) {
                Label("Share Image", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("edition-share")
        }
        .font(.subheadline.weight(.semibold))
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
