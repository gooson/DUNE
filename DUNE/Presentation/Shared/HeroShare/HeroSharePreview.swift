import SwiftUI
import UIKit

struct HeroShareButton: View {
    let snapshot: HeroShareSnapshot
    var tint: Color = .primary

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var selection: Selection?

    private struct Selection: Identifiable {
        let id = UUID()
        let snapshot: HeroShareSnapshot
        let theme: AppTheme
        let scheme: ColorScheme
    }

    var body: some View {
        Button {
            selection = Selection(snapshot: snapshot, theme: theme, scheme: scheme)
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.body.weight(.medium))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Share Image")
        .accessibilityValue(Text(snapshot.metric.title))
        .accessibilityIdentifier("hero-share-\(snapshot.metric.rawValue)")
        .sheet(item: $selection) { selection in
            HeroSharePreview(snapshot: selection.snapshot, theme: selection.theme, scheme: selection.scheme)
        }
    }
}

struct HeroSharePreview: View {
    private enum Appearance: String, Hashable {
        case light, dark

        var scheme: ColorScheme { self == .dark ? .dark : .light }
    }

    private struct Request: Equatable {
        let format: HeroShareFormat
        let theme: AppTheme
        let appearance: Appearance
        let showsDate: Bool
        let locale: Locale
        let retry: Int
    }

    private struct Result {
        let request: Request
        let image: UIImage?
    }

    let snapshot: HeroShareSnapshot

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var theme: AppTheme
    @State private var appearance: Appearance
    @State private var format: HeroShareFormat = .feed
    @State private var showsDate = false
    @State private var retry = 0
    @State private var result: Result?
    @State private var linkCopied = false

    init(snapshot: HeroShareSnapshot, theme: AppTheme, scheme: ColorScheme) {
        self.snapshot = snapshot
        _theme = State(initialValue: theme)
        _appearance = State(initialValue: scheme == .dark ? .dark : .light)
    }

    private var request: Request {
        Request(format: format, theme: theme, appearance: appearance, showsDate: showsDate,
                locale: locale, retry: retry)
    }

    var body: some View {
        let request = request
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.lg) {
                    preview(for: request)
                    options
                    if let result, result.request == request, let image = result.image {
                        actions(image)
                    }
                }
                .frame(maxWidth: 460)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Image Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("hero-share-close")
                }
            }
            .accessibilityIdentifier("hero-share-preview")
            .task(id: request) {
                result = nil
                await Task.yield()
                guard !Task.isCancelled else { return }
                let image = HeroShareRenderer.render(snapshot, format: request.format, theme: request.theme,
                                                     scheme: request.appearance.scheme, showsDate: request.showsDate,
                                                     locale: request.locale)
                result = Result(request: request, image: image)
            }
        }
    }

    @ViewBuilder
    private func preview(for request: Request) -> some View {
        if let result, result.request == request {
            if let image = result.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 340)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .accessibilityLabel(Text(snapshot.metric.title))
                    .accessibilityValue(snapshot.value.formatted())
                    .accessibilityIdentifier("hero-share-image")
            } else {
                ContentUnavailableView {
                    Label("Image unavailable", systemImage: "photo")
                } actions: {
                    Button("Try again") { retry += 1 }
                }
            }
        } else {
            ProgressView("Preparing image")
                .frame(maxWidth: .infinity, minHeight: 160)
        }
    }

    private var options: some View {
        VStack(spacing: DS.Spacing.md) {
            Picker("Image format", selection: $format) {
                Text("Feed 4:5").tag(HeroShareFormat.feed)
                Text("Story 9:16").tag(HeroShareFormat.story)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("hero-share-format")

            LabeledContent("Theme") {
                Picker("Theme", selection: $theme) {
                    ForEach(AppTheme.allCases, id: \.self) { theme in
                        Text(theme.displayNameResource).tag(theme)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("hero-share-theme")
            }
            Picker("Appearance", selection: $appearance) {
                Text("Light appearance").tag(Appearance.light)
                Text("Dark appearance").tag(Appearance.dark)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("hero-share-appearance")

            Toggle("Show date", isOn: $showsDate)
                .accessibilityIdentifier("hero-share-date")
        }
    }

    private func actions(_ image: UIImage) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            ShareLink(item: EditionPNG(image: image),
                      preview: SharePreview(String(localized: snapshot.metric.title), image: Image(uiImage: image))) {
                Label("Share Image", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("hero-share-send")

            Button {
                UIPasteboard.general.string = HeroShareRenderer.storeURL
                linkCopied = true
            } label: {
                if linkCopied {
                    Text("App Store link copied")
                } else {
                    Text("Copy App Store link")
                }
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("hero-share-copy-link")

            if format == .story {
                Text("Add the App Store link with the link sticker when you post your story.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

@MainActor
enum HeroShareRenderer {
    static let storeURL = "https://apps.apple.com/kr/app/dune/id6759668686"

    static func render(_ snapshot: HeroShareSnapshot, format: HeroShareFormat, theme: AppTheme,
                       scheme: ColorScheme, showsDate: Bool, locale: Locale) -> UIImage? {
        let size = format.size
        let content = HeroSharePoster(snapshot: snapshot, format: format, theme: theme, scheme: scheme,
                                      showsDate: showsDate, qrCode: UIImage(named: "HeroShareStoreQR"))
            .frame(width: size.width, height: size.height)
            .environment(\.locale, locale)
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, .medium)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
