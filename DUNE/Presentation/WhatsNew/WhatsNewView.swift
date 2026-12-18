import AVKit
import SwiftUI

@MainActor
enum WhatsNewArtwork {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    static func image(named name: String) -> UIImage? {
        guard name.hasPrefix("WhatsNew/") else { return UIImage(named: name) }
        if let cached = cache.object(forKey: name as NSString) { return cached }

        let resource = String(name.dropFirst("WhatsNew/".count))
        let file = Bundle.main.bundleURL.appendingPathComponent("WhatsNewMedia", isDirectory: true)
            .appendingPathComponent(resource).appendingPathExtension("heic")
        guard let image = UIImage(contentsOfFile: file.path) else {
            return UIImage(named: name)
        }
        if let pixels = image.cgImage {
            cache.setObject(image, forKey: name as NSString, cost: pixels.bytesPerRow * pixels.height)
        }
        return image
    }

    /// Prefer a portrait screen when the first asset is a wide, cropped illustration.
    static func thumbnail(for feature: WhatsNewFeatureItem) -> UIImage? {
        guard let media = feature.media.first, let first = image(named: media.assetName) else {
            return nil
        }
        guard first.size.width > first.size.height else { return first }
        return feature.media.dropFirst().lazy
            .compactMap { image(named: $0.assetName) }
            .first { $0.size.height >= $0.size.width } ?? first
    }
}

enum WhatsNewPresentationMode: Equatable {
    case automatic
    case manual
}

struct WhatsNewView: View {
    let release: WhatsNewReleaseData
    let mode: WhatsNewPresentationMode
    var onPresented: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let manager = WhatsNewManager.shared
        let announcement = manager.announcement(for: release)
        let history = manager.previousAnnouncements(before: release)
        let featured = announcement.features.first { $0.isFeatured && !$0.media.isEmpty }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.xl) {
                sectionHeader(history: history)

                let countLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                    : AnyLayout(HStackLayout(alignment: .center))
                countLayout {
                    Text("Changes in this version")
                        .font(DS.Typography.sectionTitle)
                        .accessibilityAddTraits(.isHeader)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: DS.Spacing.sm) }
                    Text("\(announcement.features.count) features")
                        .font(.subheadline)
                        .foregroundStyle(DS.Color.textSecondary)
                        .accessibilityIdentifier("whatsnew-current-count")
                }

                if let featured {
                    WhatsNewFeatureLink(release: announcement, feature: featured, mode: mode, isFeatured: true)
                }

                let remaining = announcement.features.filter { $0.id != featured?.id }
                WhatsNewFeatureGrid(release: announcement, features: remaining, mode: mode)
            }
            .frame(maxWidth: 860)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { WhatsNewBackground(mode: mode) }
        .navigationTitle("What's New")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: onPresented)
        .toolbar {
            if mode == .automatic {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("whatsnew-close-button")
                }
            }
        }
        .accessibilityIdentifier("whatsnew-screen")
    }

    private func sectionHeader(history: [WhatsNewReleaseData]) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.sm))

        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            layout {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Spacing.sm) { versionLabel }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) { versionLabel }
                }

                if !history.isEmpty {
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    NavigationLink {
                        WhatsNewHistoryView(releases: history, mode: mode)
                    } label: {
                        HStack(spacing: DS.Spacing.xs) {
                            Text("Previous Versions")
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(.tint)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("whatsnew-history-link")
                }
            }

            Text(release.intro)
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, DS.Spacing.md)
    }

    @ViewBuilder
    private var versionLabel: some View {
        Text("Version")
            .font(.system(.largeTitle, design: .rounded, weight: .bold))
        Text(verbatim: release.version)
            .font(.system(.largeTitle, design: .rounded, weight: .bold))
            .foregroundStyle(DS.Color.textSecondary)
            .monospacedDigit()
    }
}

private struct WhatsNewHistoryView: View {
    let releases: [WhatsNewReleaseData]
    let mode: WhatsNewPresentationMode

    @State private var expandedVersions: Set<String> = []
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Previous Versions")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.vertical, DS.Spacing.sm)

                ForEach(releases) { release in
                    releaseGroup(release)
                }
            }
            .frame(maxWidth: 860)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { WhatsNewBackground(mode: mode) }
        .navigationTitle("Previous Versions")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("whatsnew-history-screen")
    }

    private func releaseGroup(_ release: WhatsNewReleaseData) -> some View {
        let isExpanded = expandedVersions.contains(release.version)
        let preview = release.features.first { $0.isFeatured } ?? release.features.first
        let aliases = WhatsNewManager.shared.aliases(for: release)
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.md))

        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Button {
                withAnimation(reduceMotion ? nil : DS.Animation.standard) {
                    if isExpanded {
                        expandedVersions.remove(release.version)
                    } else {
                        expandedVersions.insert(release.version)
                    }
                }
            } label: {
                rowLayout {
                    if let preview {
                        WhatsNewThumbnail(feature: preview, width: 68, height: 86)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(verbatim: release.version)
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        Text("\(release.features.count) release notes")
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                        if !aliases.isEmpty {
                            Text("Same release notes for \(aliases.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(verbatim: release.features.prefix(3).map(\.title).joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(DS.Spacing.md)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("\(release.version), \(release.features.count) release notes"))
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            .accessibilityIdentifier("whatsnew-history-release-\(release.version)")

            if isExpanded {
                WhatsNewFeatureGrid(release: release, features: release.features, mode: mode)
                    .padding([.horizontal, .bottom], DS.Spacing.sm)
            }
        }
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.xl))
    }
}

private struct WhatsNewFeatureGrid: View {
    let release: WhatsNewReleaseData
    let features: [WhatsNewFeatureItem]
    let mode: WhatsNewPresentationMode

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let size: GridItem.Size = dynamicTypeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 260)
        LazyVGrid(columns: [GridItem(size, spacing: DS.Spacing.md)], alignment: .leading, spacing: DS.Spacing.md) {
            ForEach(features) { feature in
                WhatsNewFeatureLink(release: release, feature: feature, mode: mode, isFeatured: false)
            }
        }
    }
}

private struct WhatsNewFeatureLink: View {
    let release: WhatsNewReleaseData
    let feature: WhatsNewFeatureItem
    let mode: WhatsNewPresentationMode
    let isFeatured: Bool

    var body: some View {
        NavigationLink {
            WhatsNewFeatureDetailView(release: release, feature: feature, mode: mode)
        } label: {
            WhatsNewVisualCard(feature: feature, isFeatured: isFeatured)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("whatsnew-row-\(feature.id)")
    }
}

private struct WhatsNewBackground: View {
    let mode: WhatsNewPresentationMode

    var body: some View {
        switch mode {
        case .automatic:
            SheetWaveBackground()
        case .manual:
            DetailWaveBackground()
        }
    }
}

private struct WhatsNewThumbnail: View {
    let feature: WhatsNewFeatureItem
    let width: CGFloat
    let height: CGFloat

    private var tint: Color { WhatsNewStyle.tintColor(for: feature.area) }

    var body: some View {
        Group {
            if let image = WhatsNewArtwork.thumbnail(for: feature) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: image.size.width > image.size.height ? .fit : .fill)
                    .frame(width: width, height: height, alignment: .top)
            } else {
                Image(systemName: feature.symbolName)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: width, height: height)
            }
        }
        .background(tint.opacity(0.12))
        .clipShape(.rect(cornerRadius: DS.Radius.md))
        .accessibilityHidden(true)
    }
}

// MARK: - Visual Feature Card

private struct WhatsNewVisualCard: View {
    let feature: WhatsNewFeatureItem
    let isFeatured: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var tint: Color { WhatsNewStyle.tintColor(for: feature.area) }

    private var cover: UIImage? {
        guard isFeatured, let name = feature.videoResource,
              let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "ArtistEditions")
        else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        if !isFeatured {
            compactCard
        } else {
            featuredCard
        }
    }

    private var featuredCard: some View {
        let previews = Array(feature.media.prefix(1)) + Array(feature.media.dropFirst().suffix(1))
        let images = previews.compactMap { WhatsNewArtwork.image(named: $0.assetName) }
        let cover = cover
        let wide = horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
        return Group {
            if wide {
                HStack(spacing: 0) {
                    cardCopy(overCover: cover != nil)
                    if !images.isEmpty { stage(images, hasCover: cover != nil, wide: true) }
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if !images.isEmpty { stage(images, hasCover: cover != nil, wide: false) }
                    cardCopy(overCover: cover != nil)
                }
            }
        }
        .background {
            if let cover {
                GeometryReader { geometry in
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .overlay {
                            LinearGradient(
                                colors: [.black.opacity(0.92), Color(red: 0.25, green: 0.08, blue: 0.06).opacity(0.87),
                                         .black.opacity(0.1)],
                                startPoint: wide ? .leading : .bottom,
                                endPoint: wide ? .trailing : .top
                            )
                        }
                }
            } else {
                Rectangle().fill(.thinMaterial)
            }
        }
        .clipShape(.rect(cornerRadius: DS.Radius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: DS.Radius.xl)
                .strokeBorder(tint.opacity(DS.Opacity.light))
        }
        .accessibilityElement(children: .combine)
    }

    private var compactCard: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.md))
        return layout {
            WhatsNewThumbnail(feature: feature, width: 82, height: 92)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(verbatim: feature.platform ?? feature.area.badgeTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)
                Text(feature.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(feature.summary)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(DS.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        .overlay {
            RoundedRectangle(cornerRadius: DS.Radius.lg)
                .strokeBorder(tint.opacity(DS.Opacity.light))
        }
        .accessibilityElement(children: .combine)
    }

    private func stage(_ images: [UIImage], hasCover: Bool, wide: Bool) -> some View {
        let height: CGFloat = wide ? 280 : 180
        return GeometryReader { geometry in
            HStack(alignment: .top, spacing: DS.Spacing.md) {
                ForEach(images.indices, id: \.self) { index in
                    let image = images[index]
                    let ratio = image.size.width / max(image.size.height, 1)
                    let compact = ratio > 0.64
                    let maximumWidth: CGFloat = images.count == 1 ? 250 : 180
                    let width = min(geometry.size.width * (images.count == 1 ? 0.72 : 0.43),
                                    compact ? (height - 34) * ratio : maximumWidth)
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: width, height: width / max(ratio, 0.01))
                        .clipShape(.rect(cornerRadius: DS.Radius.lg))
                        .overlay {
                            RoundedRectangle(cornerRadius: DS.Radius.lg)
                                .strokeBorder(.white.opacity(DS.Opacity.light))
                        }
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 6)
                        .rotationEffect(.degrees(images.count == 1 ? 0 : (index == 0 ? -6 : 7)))
                        .padding(.top, index == 0 ? DS.Spacing.lg : DS.Spacing.xxl)
                }
            }
            .frame(width: geometry.size.width, height: height, alignment: .top)
        }
        .frame(height: height)
        .background {
            if !hasCover {
                LinearGradient(colors: [tint.opacity(0.23), tint.opacity(0.53)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipShape(.rect(cornerRadius: DS.Radius.lg))
        .padding(DS.Spacing.xs)
        .accessibilityHidden(true)
    }

    private func cardCopy(overCover: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(verbatim: feature.platform ?? feature.area.badgeTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(overCover ? Color.white.opacity(0.86) : DS.Color.textSecondary)
            Text(feature.title)
                .font(.system(isFeatured ? .title : .title3, design: .rounded, weight: .bold))
                .foregroundStyle(overCover ? Color.white : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text(feature.summary)
                .font(.subheadline)
                .foregroundStyle(overCover ? Color.white.opacity(0.9) : DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Label("View feature", systemImage: "arrow.up.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(overCover ? Color.black : Color.primary)
                .padding(.horizontal, overCover ? DS.Spacing.md : 0)
                .padding(.vertical, DS.Spacing.xs)
                .background(overCover ? Color.white : .clear, in: Capsule())
                .accessibilityHidden(true)
        }
        .padding(isFeatured ? DS.Spacing.lg : DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Feature Detail

private struct WhatsNewFeatureDetailView: View {
    let release: WhatsNewReleaseData
    let feature: WhatsNewFeatureItem
    let mode: WhatsNewPresentationMode

    @State private var showsVideo = false
    @State private var selectedImage: WhatsNewImagePreview?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var tintColor: Color {
        WhatsNewStyle.tintColor(for: feature.area)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                let headerLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
                headerLayout {
                    Image(systemName: feature.symbolName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(
                            tintColor.gradient,
                            in: RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        WhatsNewBadge(title: feature.platform ?? feature.area.badgeTitle, tint: tintColor)

                        Text(feature.title)
                            .font(.system(.title2, design: .rounded, weight: .bold))

                        Text(feature.summary)
                            .font(.subheadline)
                            .foregroundStyle(DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }

                    WhatsNewVersionBadge(version: release.version)
                }

                mediaGallery

                if let path = feature.path {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Label("Where to find it", systemImage: "location")
                                .font(.headline)
                            Text(path)
                                .font(.subheadline)
                                .foregroundStyle(DS.Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("whatsnew-feature-path")
                }

                if videoURL != nil {
                    Button {
                        showsVideo = true
                    } label: {
                        Label("Watch video", systemImage: "play.circle.fill")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("whatsnew-video-\(feature.id)")
                }
            }
            .frame(maxWidth: 680)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { WhatsNewBackground(mode: mode) }
        .navigationTitle(feature.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("whatsnew-detail-\(feature.id)")
        .fullScreenCover(item: $selectedImage) { preview in
            WhatsNewImageSheet(preview: preview)
        }
        .sheet(isPresented: $showsVideo) {
            if let url = videoURL {
                WhatsNewVideoSheet(url: url)
            }
        }
    }

    private var videoURL: URL? {
        guard let name = feature.videoResource, !name.isEmpty else { return nil }
        return Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: "ArtistEditions")
            ?? Bundle.main.url(forResource: name, withExtension: "mp4")
    }

    @ViewBuilder
    private var mediaGallery: some View {
        if feature.media.isEmpty {
            if let name = feature.screenshotAsset, let image = WhatsNewArtwork.image(named: name) {
                screenshot(image, altText: feature.title, index: 0)
            } else {
                symbolHero
            }
        } else {
            ForEach(feature.media.indices, id: \.self) { index in
                let media = feature.media[index]
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    if let image = WhatsNewArtwork.image(named: media.assetName) {
                        screenshot(image, altText: media.altText, index: index)
                    }
                    Text(media.caption)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(DS.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: .rect(cornerRadius: DS.Radius.xl))
            }
        }
    }

    private func screenshot(_ image: UIImage, altText: String, index: Int) -> some View {
        let step = index == 0 ? "hero" : "step-\(index + 1)"
        return Button {
            selectedImage = WhatsNewImagePreview(id: index, image: image, altText: altText)
        } label: {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 420)
                .clipShape(.rect(cornerRadius: DS.Radius.lg))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
                .frame(maxWidth: .infinity)
                .padding(DS.Spacing.sm)
                .background(tintColor.opacity(DS.Opacity.subtle), in: .rect(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(altText)
        .accessibilityIdentifier("whatsnew-artwork-\(feature.id)-\(step)")
    }

    /// Fallback SF Symbol hero — used when no screenshot is available.
    private var symbolHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tintColor.opacity(0.95), tintColor.opacity(0.45), DS.Color.primaryText.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(.white.opacity(0.16))
                .frame(width: 180, height: 180)
                .offset(x: 110, y: -50)

            Circle()
                .fill(.white.opacity(0.10))
                .frame(width: 120, height: 120)
                .offset(x: -100, y: 60)

            VStack(spacing: DS.Spacing.sm) {
                Image(systemName: feature.symbolName)
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(.white)

                Text(feature.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .padding(DS.Spacing.xl)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                .strokeBorder(.white.opacity(0.12))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(feature.title)
        .accessibilityIdentifier("whatsnew-artwork-\(feature.id)-hero")
    }
}

private struct WhatsNewImagePreview: Identifiable {
    let id: Int
    let image: UIImage
    let altText: String
}

private struct WhatsNewImageSheet: View {
    let preview: WhatsNewImagePreview

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Image(uiImage: preview.image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(DS.Spacing.sm)
                .accessibilityLabel(preview.altText)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .accessibilityIdentifier("whatsnew-image-done")
                    }
                }
        }
    }
}

private struct WhatsNewVideoSheet: View {
    let url: URL

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            VideoPlayer(player: player)
                .navigationTitle("Feature video")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .accessibilityIdentifier("whatsnew-video-done")
                    }
                }
        }
        .task {
            guard player == nil else { return }
            player = AVPlayer(url: url)
            player?.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

// MARK: - Style & Badges

private enum WhatsNewStyle {
    static func tintColor(for area: WhatsNewArea) -> Color {
        switch area {
        case .today:
            DS.Color.vitals
        case .activity:
            DS.Color.activity
        case .wellness:
            DS.Color.body
        case .life:
            DS.Color.tabLife
        case .watch:
            DS.Color.positive
        case .settings:
            DS.Color.desertBronze
        }
    }
}

private struct WhatsNewBadge: View {
    let title: String
    let tint: Color

    var body: some View {
        Text(verbatim: title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xs)
            .foregroundStyle(.primary)
            .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
            .overlay {
                Capsule().strokeBorder(tint.opacity(DS.Opacity.overlay))
            }
    }
}

private struct WhatsNewVersionBadge: View {
    let version: String

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Text("Version")
                .font(.caption.weight(.semibold))
            Text(verbatim: version)
                .font(.caption.monospacedDigit())
        }
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.vertical, DS.Spacing.xs)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

#Preview {
    NavigationStack {
        if let release = WhatsNewManager.shared.latestRelease {
            WhatsNewView(release: release, mode: .manual)
        }
    }
}
