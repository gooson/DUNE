import SwiftUI

/// Frozen share input; every option change rerenders the source record.
enum SpecializedShareSource {
    case workout(WorkoutShareData, WeightUnit)
    case personalRecord(PRShareData, Color)
    case badges(BadgeCollectionShare)

    var supportsDate: Bool {
        if case .badges(let collection) = self { return collection.displayedDate != nil }
        return true
    }

    @MainActor
    func render(format: HeroShareFormat, theme: AppTheme, scheme: ColorScheme,
                showsDate: Bool, showsQR: Bool = false) -> UIImage? {
        switch self {
        case let .workout(data, unit):
            WorkoutShareService.renderPoster(data: data, weightUnit: unit, format: format,
                                             theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
        case let .badges(collection):
            collection.render(format: format, theme: theme, scheme: scheme, showsDate: showsDate, showsQR: showsQR)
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
    @State private var format: HeroShareFormat = .feed
    @State private var theme: AppTheme = .desertWarm
    @State private var appearance: ColorScheme = .light
    @State private var showsDate = false
    @State private var showsQR = false
    private struct Result {
        let request: String
        let image: UIImage?
    }
    @State private var result: Result?
    @State private var retry = 0

    init(source: SpecializedShareSource, title: String) {
        self.source = source
        self.title = title
    }

    private var selectionKey: String {
        "\(format.rawValue)|\(theme)|\(appearance)|\(showsDate)|\(showsQR)|\(retry)"
    }

    var body: some View {
        let request = selectionKey
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.lg) {
                    if let result, result.request == request, let rendered = result.image {
                        SharePosterImage(image: rendered, title: title)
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
                let image = source.render(format: format, theme: theme,
                                          scheme: appearance, showsDate: showsDate, showsQR: showsQR)
                guard !Task.isCancelled, selectionKey == request else { return }
                result = Result(request: request, image: image)
            }
            .onAppear {
                theme = appTheme
                appearance = colorScheme
            }
        }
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
