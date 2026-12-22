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

    func pageCount(style: BadgeGrandPosterStyle) -> Int {
        if case .badges(let collection) = self { return collection.pageCount(style: style) }
        return 1
    }

    @MainActor
    func render(format: HeroShareFormat, theme: AppTheme, scheme: ColorScheme,
                showsDate: Bool, showsQR: Bool = false,
                badgeStyle: BadgeGrandPosterStyle = .standard, page: Int = 0) -> UIImage? {
        switch self {
        case let .workout(data, unit):
            WorkoutShareService.renderPoster(data: data, weightUnit: unit, format: format,
                                             theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
        case let .badges(collection):
            collection.render(format: format, theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR,
                              style: badgeStyle, page: page)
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
    @State private var page = 0
    private struct Result {
        let request: String
        let image: UIImage?
        let pages: [BadgeSharePNG]
    }
    @State private var result: Result?
    @State private var retry = 0

    init(source: SpecializedShareSource, title: String) {
        self.source = source
        self.title = title
        _badgeStyle = State(initialValue: source.supportsBadgeStyles ? .crown : .standard)
    }

    private var selectionKey: String {
        "\(format.rawValue)|\(theme)|\(appearance)|\(showsDate)|\(showsQR)|\(badgeStyle.rawValue)|\(page)|\(retry)"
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
                        if result.pages.count > 1 {
                            pageControls(count: result.pages.count)
                        }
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
                    if let result, result.request == request {
                        if result.pages.count > 1, let rendered = result.image {
                            // The currently selected poster represents the complete collection in the share sheet.
                            ShareLink(items: result.pages, preview: { _ in
                                SharePreview(title, image: Image(uiImage: rendered))
                            }) {
                                Label("Share All Images", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(theme.accentColor)
                            .accessibilityIdentifier("share-image-send")
                        } else if let rendered = result.image {
                            ShareLink(item: EditionPNG(image: rendered),
                                      preview: SharePreview(title, image: Image(uiImage: rendered))) {
                                Label("Share Image", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 44)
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
            .onChange(of: badgeStyle) { _, _ in page = 0 }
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

    private func pageControls(count: Int) -> some View {
        HStack {
            Button { page -= 1 } label: {
                Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
            }
                .disabled(page == 0)
                .accessibilityLabel("Previous page")
                .accessibilityIdentifier("share-image-previous-page")
            Spacer()
            Text("Page \(page + 1) of \(count)")
                .font(.subheadline.monospacedDigit())
                .accessibilityIdentifier("share-image-page")
            Spacer()
            Button { page += 1 } label: {
                Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
            }
                .disabled(page >= count - 1)
                .accessibilityLabel("Next page")
                .accessibilityIdentifier("share-image-next-page")
        }
        .buttonStyle(.bordered)
    }

    @MainActor
    private func render(request: String) {
        let count = source.pageCount(style: badgeStyle)
        guard count > 0 else {
            result = Result(request: request, image: nil, pages: [])
            return
        }
        guard page < count else {
            page = 0
            return
        }
        let image = source.render(format: format, theme: theme, scheme: appearance,
                                  showsDate: showsDate, showsQR: showsQR, badgeStyle: badgeStyle, page: page)
        guard !Task.isCancelled, selectionKey == request else { return }
        // The preview retains one bitmap. System sharing requests the other immutable pages on demand.
        let pages: [BadgeSharePNG]
        if case .badges(let collection) = source, count > 1, image != nil {
            pages = (0..<count).map { index in
                BadgeSharePNG(collection: collection, format: format, theme: theme, appearance: appearance,
                              showsDate: showsDate, showsQR: showsQR, style: badgeStyle, page: index)
            }
        } else {
            pages = []
        }
        result = Result(request: request, image: image, pages: pages)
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

struct BadgeSharePNG: Transferable, Sendable {
    let collection: BadgeCollectionShare
    let format: HeroShareFormat
    let theme: AppTheme
    let appearance: ColorScheme
    let showsDate: Bool
    let showsQR: Bool
    let style: BadgeGrandPosterStyle
    let page: Int

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.exportPNG() }
            .suggestedFileName { "DUNE-\($0.page + 1).png" }
    }

    @MainActor
    func exportPNG() throws -> Data {
        try Task.checkCancellation()
        let data = autoreleasepool {
            collection.render(format: format, theme: theme, scheme: appearance, showsDate: showsDate,
                              showsQR: showsQR, style: style, page: page)?.pngData()
        }
        try Task.checkCancellation()
        guard let data else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}
