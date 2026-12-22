import SwiftUI
import UniformTypeIdentifiers

/// Frozen share input; every option change rerenders the source record.
enum SpecializedShareSource {
    case workout(WorkoutShareData, WeightUnit)
    case personalRecord(PRShareData, Color)
    case badges(BadgeCollectionShare)

    var supportsDate: Bool {
        if case .badges(let collection) = self { return collection.displayedDate != nil }
        return true
    }

    var supportsBadgeStyles: Bool {
        if case .badges(let collection) = self { return collection.supportsGrandPoster }
        return false
    }

    var isBadge: Bool {
        if case .badges = self { return true }
        return false
    }

    @MainActor
    func render(format: HeroShareFormat, theme: AppTheme, scheme: ColorScheme,
                showsDate: Bool, showsQR: Bool = false,
                badgeStyle: BadgeGrandPosterStyle = .standard) -> UIImage? {
        switch self {
        case let .workout(data, unit):
            WorkoutShareService.renderPoster(data: data, weightUnit: unit, format: format,
                                             theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
        case let .badges(collection):
            collection.render(format: format, theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR,
                              style: badgeStyle)
        case let .personalRecord(data, color):
            PRShareService.renderPoster(data: data, accentColor: color, format: format,
                                        theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
        }
    }
}

struct ShareImageSheet: View {
    let source: SpecializedShareSource
    let title: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var appTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var format: HeroShareFormat = .feed
    @State private var theme: AppTheme = .desertWarm
    @State private var appearance: ColorScheme = .light
    @State private var showsDate = true
    @State private var showsQR = true
    @State private var badgeStyle: BadgeGrandPosterStyle = .standard
    private struct Result {
        let request: String
        let image: UIImage?
    }
    @State private var result: Result?
    @State private var retry = 0

    init(source: SpecializedShareSource, title: String) {
        self.source = source
        self.title = title
        _badgeStyle = State(initialValue: source.supportsBadgeStyles ? .crown : .standard)
    }

    private var selectionKey: String {
        "\(format.rawValue)|\(theme)|\(appearance)|\(showsDate)|\(showsQR)|\(badgeStyle.rawValue)|\(retry)"
    }

    var body: some View {
        let request = selectionKey
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.lg) {
                    if let result, result.request == request, let rendered = result.image {
                        SharePosterImage(image: rendered, title: title, supportsOriginalSize: badgeStyle != .standard)
                            .frame(maxHeight: 380)
                            .accessibilityIdentifier("share-image-preview")
                    } else if let result, result.request == request {
                        ContentUnavailableView("Image unavailable", systemImage: "photo")
                        Button("Try again") { retry += 1 }
                            .accessibilityIdentifier("share-image-retry")
                    } else {
                        ProgressView("Preparing image")
                            .frame(height: 300)
                    }
                    if source.supportsBadgeStyles {
                        if dynamicTypeSize.isAccessibilitySize {
                            badgeStylePicker.pickerStyle(.menu)
                        } else {
                            badgeStylePicker.pickerStyle(.segmented)
                        }
                    }
                    Picker("Format", selection: $format) {
                        Text("Feed 4:5").tag(HeroShareFormat.feed)
                        Text("Story 9:16").tag(HeroShareFormat.story)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("share-image-format")
                    LabeledContent("Theme") {
                        Picker("Theme", selection: $theme) {
                            ForEach(AppTheme.allCases, id: \.self) { choice in
                                Text(choice.displayNameResource).tag(choice)
                            }
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("share-image-theme")
                    }
                    Picker("Appearance", selection: $appearance) {
                        Text("Light appearance").tag(ColorScheme.light)
                        Text("Dark appearance").tag(ColorScheme.dark)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("share-image-appearance")
                    if source.supportsDate {
                        Toggle("Show date", isOn: $showsDate)
                            .accessibilityIdentifier("share-image-date")
                    }
                    Toggle("Show app QR code", isOn: $showsQR)
                        .accessibilityIdentifier("share-image-qr")
                    if let result, result.request == request, let rendered = result.image {
                        if source.isBadge {
                            ShareLink(item: BadgeShareJPEG(image: rendered),
                                      preview: SharePreview(title, image: Image(uiImage: rendered))) {
                                shareLabel
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(theme.accentColor)
                            .accessibilityIdentifier("share-image-send")
                        } else {
                            ShareLink(item: EditionPNG(image: rendered),
                                      preview: SharePreview(title, image: Image(uiImage: rendered))) {
                                shareLabel
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(theme.accentColor)
                            .accessibilityIdentifier("share-image-send")
                        }
                    }
                }
                .frame(maxWidth: 460)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("share-image-sheet")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { sheetHeader }
            .background { SheetWaveBackground() }
            .task(id: request) {
                result = nil
                await Task.yield()
                guard !Task.isCancelled, selectionKey == request else { return }
                render(request: request)
            }
            .onAppear {
                theme = appTheme
                appearance = colorScheme
            }
        }
    }

    private var badgeStylePicker: some View {
        Picker("Poster Style", selection: $badgeStyle) {
            Text("Classic").tag(BadgeGrandPosterStyle.standard)
            Text("Celestial Crown").tag(BadgeGrandPosterStyle.crown)
            Text("Hall of Honor").tag(BadgeGrandPosterStyle.hall)
        }
        .accessibilityIdentifier("share-image-badge-style")
    }

    private var shareLabel: some View {
        Label("Share Image", systemImage: "square.and.arrow.up")
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    @MainActor
    private func render(request: String) {
        let image = source.render(format: format, theme: theme, scheme: appearance,
                                  showsDate: showsDate, showsQR: showsQR, badgeStyle: badgeStyle)
        guard !Task.isCancelled, selectionKey == request else { return }
        result = Result(request: request, image: image)
    }

    /// Remains reachable while the image options scroll, including the compact Duo sheet.
    private var sheetHeader: some View {
        HStack(spacing: DS.Spacing.md) {
            Button("Close") { dismiss() }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityIdentifier("share-image-close")
            Text(verbatim: title)
                .font(.headline)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            // Balance the close action while keeping the title centered.
            Text("Close").font(.body).padding(.horizontal, DS.Spacing.md)
                .hidden().accessibilityHidden(true)
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.xs)
        .background(.regularMaterial)
    }
}

/// Social platforms accept a single high-quality JPEG; keep its native feed/story dimensions.
struct BadgeShareJPEG: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { try $0.exportJPEG() }
            .suggestedFileName("DUNE.jpg")
    }

    func exportJPEG() throws -> Data {
        guard let data = image.jpegData(compressionQuality: 0.94) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data
    }
}
