import SwiftUI
import UIKit

/// Shared icon-only entry label. The capsule is smaller than its full touch target.
struct ShareCardIcon: View {
    var tint: Color = .primary
    @Environment(\.appTheme) private var theme

    var body: some View {
        Image(systemName: "square.and.arrow.up")
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .frame(width: 48, height: 36)
            .background(theme.accentColor.opacity(0.13), in: Capsule())
            .overlay { Capsule().strokeBorder(theme.accentColor.opacity(0.26), lineWidth: 1) }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

struct SharePosterImage: View {
    let image: UIImage
    let title: String
    var supportsOriginalSize = false
    @State private var enlarged = false
    @State private var originalSize = false

    var body: some View {
        Button {
            originalSize = false
            enlarged = true
        } label: {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 430)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint("View image full size")
        .fullScreenCover(isPresented: $enlarged) {
            NavigationStack {
                Group {
                    if originalSize {
                        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
                        ScrollView([.horizontal, .vertical]) {
                            enlargedImage
                                .frame(width: pixels.width, height: pixels.height)
                                .padding(DS.Spacing.lg)
                        }
                    } else {
                        enlargedImage
                            .scaledToFit()
                            .padding(DS.Spacing.lg)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                    .navigationTitle(Text(verbatim: title))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { enlarged = false }
                                .accessibilityIdentifier("share-poster-enlarged-close")
                        }
                        if supportsOriginalSize {
                            ToolbarItem(placement: .primaryAction) {
                                Button {
                                    originalSize.toggle()
                                } label: {
                                    Text(originalSize ? "Fit to screen" : "Original size")
                                }
                                .accessibilityIdentifier("share-poster-original-size")
                            }
                        }
                    }
            }
        }
    }

    private var enlargedImage: some View {
        Image(uiImage: image)
            .resizable()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityIdentifier("share-poster-enlarged-image")
    }
}

struct ShareCardFooter<Content: View>: View {
    var tint: Color = .primary
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .trailing, spacing: DS.Spacing.xs) {
            Rectangle().fill(tint.opacity(0.16)).frame(height: 1)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct HeroShareFooter: View {
    let snapshot: HeroShareSnapshot
    var tint: Color = .primary

    var body: some View {
        ShareCardFooter(tint: tint) {
            HeroShareButton(snapshot: snapshot, tint: tint)
        }
    }
}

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
            ShareCardIcon(tint: tint)
                .dynamicTypeSize(...(snapshot.metric == .recovery ? .large : .accessibility5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Share Image")
        .accessibilityValue(Text(snapshot.metric.title))
        .accessibilityIdentifier("hero-share-\(snapshot.metric.rawValue)")
        .sheet(item: $selection) { selection in
            HeroSharePreview(snapshot: selection.snapshot, theme: selection.theme, scheme: selection.scheme)
                .foregroundStyle(Color.primary)
                .tint(selection.theme.accentColor)
        }
    }
}

struct PeriodShareFooter: View {
    let isAvailable: Bool
    let tint: Color
    let makeSnapshot: () -> PeriodShareSnapshot?

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var selection: Selection?

    private struct Selection: Identifiable {
        let id = UUID()
        let snapshot: PeriodShareSnapshot
        let theme: AppTheme
        let scheme: ColorScheme
    }

    init(snapshot: PeriodShareSnapshot?, tint: Color = .primary) {
        self.init(isAvailable: snapshot != nil, tint: tint) { snapshot }
    }

    init(isAvailable: Bool, tint: Color = .primary, makeSnapshot: @escaping () -> PeriodShareSnapshot?) {
        self.isAvailable = isAvailable
        self.tint = tint
        self.makeSnapshot = makeSnapshot
    }

    var body: some View {
        ZStack {
            if isAvailable {
                ShareCardFooter(tint: tint) {
                    Button {
                        guard let snapshot = makeSnapshot() else { return }
                        selection = Selection(snapshot: snapshot, theme: theme, scheme: scheme)
                    } label: {
                        ShareCardIcon(tint: tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share Image")
                    .accessibilityIdentifier("period-share-button")
                }
            }
        }
        .sheet(item: $selection) { selection in
            HeroSharePreview(payload: .period(selection.snapshot), theme: selection.theme, scheme: selection.scheme)
                .foregroundStyle(Color.primary)
                .tint(selection.theme.accentColor)
        }
    }
}

struct HeroSharePreview: View {
    enum Payload {
        case hero(HeroShareSnapshot)
        case period(PeriodShareSnapshot)

        var title: String {
            switch self {
            case .hero(let snapshot): String(localized: snapshot.metric.title)
            case .period(let snapshot): snapshot.title
            }
        }

        var hasSources: Bool {
            switch self {
            case .hero(let snapshot): snapshot.hasSources
            case .period(let snapshot): snapshot.source != nil
            }
        }
    }

    private enum Appearance: String, Hashable {
        case light, dark

        var scheme: ColorScheme { self == .dark ? .dark : .light }

        var label: LocalizedStringResource {
            switch self {
            case .light: "Light appearance"
            case .dark: "Dark appearance"
            }
        }
    }

    private struct Request: Equatable {
        let layout: PeriodShareLayout
        let format: HeroShareFormat
        let theme: AppTheme
        let appearance: Appearance
        let showsDate: Bool
        let showsEventTimes: Bool
        let showsNames: Bool
        let showsSources: Bool
        let showsQR: Bool
        let locale: Locale
        let retry: Int
    }

    private struct Result {
        let request: Request
        let image: UIImage?
    }

    let payload: Payload

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.appTheme) private var appTheme
    @Environment(\.colorScheme) private var colorScheme
    @State private var theme: AppTheme
    @State private var appearance: Appearance
    @State private var layout: PeriodShareLayout = .complete
    @State private var format: HeroShareFormat = .feed
    @State private var showsDate = true
    @State private var showsEventTimes = true
    @State private var showsNames = true
    @State private var showsSources = true
    @State private var showsQR = true
    @State private var retry = 0
    @State private var result: Result?
    @State private var linkCopied = false

    init(snapshot: HeroShareSnapshot, theme: AppTheme, scheme: ColorScheme) {
        self.init(payload: .hero(snapshot), theme: theme, scheme: scheme)
    }

    init(payload: Payload, theme: AppTheme, scheme: ColorScheme) {
        self.payload = payload
        _theme = State(initialValue: theme)
        _appearance = State(initialValue: scheme == .dark ? .dark : .light)
    }

    private var request: Request {
        Request(layout: layout, format: format, theme: theme, appearance: appearance,
                showsDate: showsDate, showsEventTimes: showsEventTimes,
                showsNames: showsNames, showsSources: showsSources, showsQR: showsQR,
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
            .navigationTitle(Text(verbatim: payload.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                        .accessibilityIdentifier("hero-share-close")
                }
            }
            .accessibilityIdentifier("hero-share-preview")
            .task(id: request) {
                result = nil
                do {
                    // Coalesce quick changes before the render starts on the main actor.
                    try await Task.sleep(for: .milliseconds(120))
                } catch {
                    return
                }
                let image: UIImage?
                switch payload {
                case .period(let snapshot):
                    image = HeroShareRenderer.render(snapshot, layout: request.layout, format: request.format,
                                                     theme: request.theme, scheme: request.appearance.scheme,
                                                     locale: request.locale, showsSources: request.showsSources,
                                                     showsQR: request.showsQR)
                case .hero(let snapshot):
                    image = HeroShareRenderer.render(snapshot, format: request.format, theme: request.theme,
                                                     scheme: request.appearance.scheme, showsDate: request.showsDate,
                                                     locale: request.locale, showsEventTimes: request.showsEventTimes,
                                                     showsNames: request.showsNames, showsSources: request.showsSources,
                                                     showsQR: request.showsQR)
                }
                guard !Task.isCancelled else { return }
                result = Result(request: request, image: image)
            }
        }
    }

    @ViewBuilder
    private func preview(for request: Request) -> some View {
        if let result, result.request == request {
            if let image = result.image {
                SharePosterImage(image: image, title: payload.title)
                    .accessibilityValue(Text(verbatim: accessibilityDescription(for: request)))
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

    private func accessibilityDescription(for request: Request) -> String {
        let snapshot: HeroShareSnapshot
        switch payload {
        case .period(let period):
            var details = [period.title, period.rangeLabel, period.primaryLabel, period.primaryValue,
                           period.unit, period.basis, String(localized: request.layout.label),
                           String(localized: request.format.label), request.theme.displayName,
                           String(localized: request.appearance.label)]
            if !period.seriesAreSources || request.showsSources { details += period.series.map(\.label) }
            if request.layout == .complete {
                details += period.facts.map { "\($0.title), \($0.value)" }
                if let comparison = period.comparison { details.append(comparison) }
            }
            if let notice = period.notice { details.append(notice) }
            if request.showsSources, let source = period.source {
                details += [String(localized: "Show sources"), source]
            }
            if request.showsQR { details.append(String(localized: "Show app QR code")) }
            return details.filter { !$0.isEmpty }.joined(separator: ", ")
        case .hero(let hero):
            snapshot = hero
        }
        let quantity: String
        if let display = snapshot.displayValue {
            quantity = [display, snapshot.unit].compactMap { $0 }.joined(separator: " ")
        } else if let total = snapshot.total {
            quantity = "\(snapshot.value.formatted()) / \(total.formatted())"
        } else if snapshot.metric == .energy {
            quantity = (Double(snapshot.value) / 100).formatted(.percent.locale(request.locale))
        } else {
            quantity = [snapshot.value.formatted(), snapshot.unit].compactMap { $0 }.joined(separator: " ")
        }
        var details = [quantity, String(localized: request.format.label), request.theme.displayName,
                       String(localized: request.appearance.label)]
        if snapshot.isCalibrating { details.append(String(localized: "Calibrating")) }
        if snapshot.isExample { details.append(String(localized: "Example Estimate")) }
        if let status = snapshot.status { details.append(status) }
        if snapshot.isPartial { details.append(String(localized: "Partial records")) }
        if let note = snapshot.footerNote { details.append(note) }
        if request.showsNames, let name = snapshot.privateName { details.append(name) }
        if request.showsSources, let source = snapshot.source { details.append(source) }
        switch snapshot.evidence {
        case .facts(let facts):
            details += facts.prefix(4).map { "\($0.title), \($0.value)" }
            if snapshot.metric == .insight {
                details += snapshot.insightFacts.prefix(3).map { "\($0.title), \($0.value)" }
                let rowLimit = request.format == .story ? 6 : (request.showsSources ? 4 : 5)
                details += snapshot.insightWorkouts.prefix(rowLimit).map { event in
                    var parts = [request.showsNames ? (event.privateName ?? event.title) : event.title]
                    if let seconds = event.durationSeconds { parts.append((seconds / 60).hoursMinutesFormatted) }
                    if request.showsSources, let source = event.source { parts.append(source) }
                    if request.showsEventTimes, let start = event.time {
                        parts.append(start.formatted(.dateTime.hour().minute().locale(request.locale)))
                    }
                    return parts.joined(separator: ", ")
                }
            }
        case .components(let components):
            details += components.map { String(localized: $0.title) }
        case .timeline(let events):
            for event in events.prefix(6) {
                var eventDetails = [request.showsNames ? (event.privateName ?? event.title) : event.title]
                if let status = event.status { eventDetails.append(status) }
                if let seconds = event.durationSeconds { eventDetails.append((seconds / 60).hoursMinutesFormatted) }
                if request.showsSources, let source = event.source { eventDetails.append(source) }
                if request.showsEventTimes, let time = event.time {
                    eventDetails.append(time.formatted(.dateTime.hour().minute().locale(request.locale)))
                }
                details.append(eventDetails.joined(separator: ", "))
            }
        case .bars(let minutes):
            details.append(String(localized: "Sleep History (hours)"))
            details += minutes.map { minutes in
                minutes.map { Double($0).hoursMinutesFormatted } ?? String(localized: "No data")
            }
        case .range(let lower, let upper, _, _):
            details.append(String(localized: "Suggested range") + " "
                           + WorkoutLoadDisplay.points(lower) + "–" + WorkoutLoadDisplay.points(upper))
        case .trend, .habits, .meter, .none:
            break
        }
        if request.showsEventTimes { details.append(String(localized: "Show event times")) }
        if request.showsEventTimes, let referenceTime = snapshot.referenceTime {
            details.append(referenceTime.formatted(.dateTime.hour().minute().locale(request.locale)))
        }
        if request.showsNames { details.append(String(localized: "Show activity names")) }
        if request.showsSources { details.append(String(localized: "Show sources")) }
        if request.showsQR { details.append(String(localized: "Show app QR code")) }
        if request.showsDate {
            details.append(snapshot.date.formatted(.dateTime.year().month(.abbreviated).day().locale(request.locale)))
        }
        return details.joined(separator: ", ")
    }

    private var options: some View {
        VStack(spacing: DS.Spacing.md) {
            if case .period = payload {
                Picker("History layout", selection: $layout) {
                    ForEach(PeriodShareLayout.allCases, id: \.self) { layout in
                        Text(layout.label).tag(layout)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("period-share-layout")
            }

            Picker("Image format", selection: $format) {
                ForEach(HeroShareFormat.allCases, id: \.self) { format in
                    Text(format.label).tag(format)
                }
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
                Text(Appearance.light.label).tag(Appearance.light)
                Text(Appearance.dark.label).tag(Appearance.dark)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("hero-share-appearance")

            if case .hero(let snapshot) = payload {
                Toggle("Show date", isOn: $showsDate)
                    .accessibilityIdentifier("hero-share-date")
                if snapshot.hasEventTimes {
                    Toggle("Show event times", isOn: $showsEventTimes)
                        .accessibilityIdentifier("hero-share-times")
                }
                if snapshot.hasPrivateNames {
                    Toggle("Show activity names", isOn: $showsNames)
                        .accessibilityIdentifier("hero-share-names")
                }
            }
            if payload.hasSources {
                Toggle("Show sources", isOn: $showsSources)
                    .accessibilityIdentifier("hero-share-sources")
            }
            Toggle("Show app QR code", isOn: $showsQR)
                .accessibilityIdentifier("hero-share-qr")
        }
    }

    private func actions(_ image: UIImage) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            ShareLink(item: EditionPNG(image: image),
                      preview: SharePreview(payload.title, image: Image(uiImage: image))) {
                Label("Share Image", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(appTheme.prominentButtonForegroundColor(for: colorScheme))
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
            .foregroundStyle(appTheme.accentColor)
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
                       scheme: ColorScheme, showsDate: Bool, locale: Locale, showsEventTimes: Bool = false,
                       showsNames: Bool = false, showsSources: Bool = false, showsQR: Bool = false) -> UIImage? {
        let poster = HeroSharePoster(snapshot: snapshot, format: format, theme: theme, scheme: scheme,
                                      showsDate: showsDate, qrCode: showsQR ? UIImage(named: "HeroShareStoreQR") : nil,
                                      showsEventTimes: showsEventTimes, showsNames: showsNames, showsSources: showsSources)
        return renderPoster(poster, size: format.size, scheme: scheme, locale: locale)
    }

    static func render(_ snapshot: PeriodShareSnapshot, layout: PeriodShareLayout, format: HeroShareFormat,
                       theme: AppTheme, scheme: ColorScheme, locale: Locale,
                       showsSources: Bool = true, showsQR: Bool = true) -> UIImage? {
        let poster = PeriodSharePoster(snapshot: snapshot, layout: layout, format: format,
                                       theme: theme, scheme: scheme, showsSources: showsSources,
                                       qrCode: showsQR ? UIImage(named: "HeroShareStoreQR") : nil)
        return renderPoster(poster, size: format.size, scheme: scheme, locale: locale)
    }

    private static func renderPoster(_ poster: some View, size: CGSize, scheme: ColorScheme,
                                     locale: Locale) -> UIImage? {
        let content = poster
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
