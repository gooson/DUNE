import SwiftUI
import UIKit

/// Selecting a poster opens a preview without changing the stored theme.
struct ThemeGalleryView: View {
    let onPreview: (AppTheme) -> Void

    @AppStorage(AppTheme.storageKey) private var selectedTheme: AppTheme = .desertWarm
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func columns(for width: CGFloat) -> [GridItem] {
        let count = width < 270 ? 1 : (width < 340 || dynamicTypeSize >= .xxxLarge ? 2 : 3)
        return Array(repeating: GridItem(.flexible(minimum: 0), spacing: DS.Spacing.sm), count: count)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns(for: proxy.size.width), alignment: .leading, spacing: DS.Spacing.lg) {
                    ForEach(AppTheme.allCases, id: \.self) { theme in
                        Button { onPreview(theme) } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                ThemePoster(theme: theme)
                                    .aspectRatio(1.05, contentMode: .fit)
                                    .overlay(alignment: .bottomTrailing) {
                                        if selectedTheme == theme {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.title3)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, theme.accentColor)
                                                .padding(DS.Spacing.sm)
                                        }
                                    }
                                    .overlay {
                                        RoundedRectangle(cornerRadius: DS.Radius.md)
                                            .strokeBorder(selectedTheme == theme ? theme.accentColor : .clear, lineWidth: 3)
                                    }
                                Text(theme.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(theme.displayName)
                        .accessibilityHint("Preview theme")
                        .accessibilityAddTraits(selectedTheme == theme ? .isSelected : [])
                        .accessibilityIdentifier("settings-theme-\(theme.rawValue)")
                    }
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 660)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("settings-theme-gallery")
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The hub card reflects the saved theme after Apply.
struct SettingsCurrentThemeCard: View {
    let onOpen: () -> Void

    @AppStorage(AppTheme.storageKey) private var selectedTheme: AppTheme = .desertWarm
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 0) {
                ThemePoster(theme: selectedTheme, cornerRadius: 0)
                    .frame(height: 118)
                Group {
                    if dynamicTypeSize >= .xxxLarge {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            themeTitle
                            changeAction
                        }
                    } else {
                        HStack(alignment: .center, spacing: DS.Spacing.sm) {
                            themeTitle
                            Spacer(minLength: 0)
                            changeAction
                        }
                    }
                }
                .padding(.horizontal, DS.Spacing.md)
                .padding(.vertical, DS.Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.lg)
                    .strokeBorder(Color(uiColor: .separator), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Change theme, current \(selectedTheme.displayName)"))
        .accessibilityHint("Open theme gallery")
        .accessibilityIdentifier("settings-section-appearance")
    }

    private var themeTitle: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Current theme")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(selectedTheme.displayName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var changeAction: some View {
        HStack(spacing: DS.Spacing.xs) {
            Text("Change theme")
            Image(systemName: "chevron.right")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(selectedTheme.accentColor)
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.vertical, DS.Spacing.xs)
        .background(selectedTheme.accentColor.opacity(0.1), in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// The selected candidate and appearance are local until Apply is pressed.
struct SettingsThemePreview: View {
    let theme: AppTheme
    let onApply: () -> Void

    @AppStorage(AppTheme.storageKey) private var selectedTheme: AppTheme = .desertWarm
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var previewColorScheme: ColorScheme?
    @State private var previewTab: ThemeSampleTab = .today
    @State private var showingDetail = false

    private var colorScheme: ColorScheme { previewColorScheme ?? systemColorScheme }

    private var isCurrentTheme: Bool { selectedTheme == theme }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(theme.displayName)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: DS.Spacing.xs) {
                    appearanceButton("Light appearance", symbol: "sun.max", scheme: .light, identifier: "settings-preview-light")
                    appearanceButton("Dark appearance", symbol: "moon", scheme: .dark, identifier: "settings-preview-dark")
                }
                .padding(DS.Spacing.xs)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Preview appearance")

                Text("Preview appearance only. Applying a theme follows the system appearance.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ThemeTabSample(theme: theme, tab: $previewTab, showingDetail: $showingDetail)
                    .environment(\.colorScheme, colorScheme)

                applyButton
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("settings-theme-preview-scroll")
    }

    private var applyButton: some View {
        Button {
            selectedTheme = theme
            onApply()
        } label: {
            Group {
                if isCurrentTheme {
                    Label("Current theme", systemImage: "checkmark")
                } else {
                    Text("Apply this theme")
                }
            }
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(isCurrentTheme ? Color.primary : theme.prominentButtonForegroundColor(for: systemColorScheme))
            .glassEffect(isCurrentTheme ? .regular : .regular.tint(theme.accentColor).interactive(), in: .capsule)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isCurrentTheme)
        .accessibilityIdentifier("settings-theme-apply")
    }

    private func appearanceButton(
        _ title: LocalizedStringKey,
        symbol: String,
        scheme: ColorScheme,
        identifier: String
    ) -> some View {
        let isSelected = colorScheme == scheme
        return Button {
            previewColorScheme = scheme
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: DS.Radius.sm)
                            .fill(Color(uiColor: .systemBackground))
                            .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

private struct ThemePoster: View {
    let theme: AppTheme
    var cornerRadius: CGFloat = DS.Radius.md
    var preset: WavePreset = .today
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                theme.accentColor
                if let edition = ArtistThemeEdition.forTheme(theme),
                   let poster = edition.artwork(for: preset, scheme: colorScheme).poster {
                    edition.ground(for: colorScheme)
                    let art = edition.artworkLayout(in: proxy.size, preset: preset)
                    Image(uiImage: poster)
                        .resizable()
                        .scaledToFill()
                        .frame(width: art.size.width, height: art.size.height)
                        .clipped()
                        .offset(art.offset)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .accessibilityHidden(true)
    }
}

/// Fixed examples keep the preview independent of HealthKit and saved navigation.
private enum ThemeSampleTab: String, CaseIterable, Identifiable {
    case today, activity, wellness, life

    var id: String { rawValue }
    var section: AppSection {
        switch self {
        case .today: .today
        case .activity: .train
        case .wellness: .wellness
        case .life: .life
        }
    }
    var preset: WavePreset {
        switch self {
        case .today: .today
        case .activity: .train
        case .wellness: .wellness
        case .life: .life
        }
    }
    var score: Int {
        switch self {
        case .today: 84
        case .activity: 76
        case .wellness: 88
        case .life: 2
        }
    }
    var metric: LocalizedStringKey {
        switch self {
        case .today: "Condition"
        case .activity: "Workout readiness"
        case .wellness: "Wellness score"
        case .life: "Habits completed"
        }
    }
    var values: [CGFloat] {
        switch self {
        case .today: [64, 72, 69, 81, 74, 79, 84]
        case .activity: [71, 78, 74, 82, 80, 69, 76]
        case .wellness: [74, 75, 80, 79, 85, 87, 88]
        case .life: [3, 2, 1, 3, 2, 3, 2]
        }
    }
}

private struct ThemeTabSample: View {
    let theme: AppTheme
    @Binding var tab: ThemeSampleTab
    @Binding var showingDetail: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var tint: Color {
        switch tab {
        case .today: theme.tabTodayColor
        case .activity: theme.tabTrainColor
        case .wellness: theme.tabWellnessColor
        case .life: theme.tabLifeColor
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ThemePoster(theme: theme, cornerRadius: 0, preset: tab.preset)
                .frame(height: 145)
                .overlay(alignment: .bottomLeading) {
                    Text(verbatim: tab.section.title)
                        .font(.title.weight(.bold))
                        .foregroundStyle(theme == .redBreath || theme == .nacre ? Color.primary : .white)
                        .shadow(color: theme == .redBreath || theme == .nacre ? .clear : .black.opacity(0.55), radius: 4)
                        .padding(DS.Spacing.lg)
                }
                .accessibilityHidden(true)

            let chooser = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: DS.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.xxs))
            chooser {
                ForEach(ThemeSampleTab.allCases) { candidate in
                    Button {
                        tab = candidate
                        showingDetail = false
                    } label: {
                        VStack(spacing: DS.Spacing.xs) {
                            Image(systemName: candidate.section.icon)
                            Text(verbatim: candidate.section.title)
                                .font(.caption)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Capsule()
                                .fill(tab == candidate ? theme.accentColor : .clear)
                                .frame(width: 13, height: 2)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .contentShape(Rectangle())
                        .foregroundStyle(tab == candidate ? theme.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == candidate ? .isSelected : [])
                    .accessibilityIdentifier("settings-preview-tab-\(candidate.rawValue)")
                }
            }
            .padding(.horizontal, DS.Spacing.sm)
            .background(Color(uiColor: .secondarySystemGroupedBackground))

            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Sample data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings-theme-sample")
                if showingDetail {
                    Button {
                        showingDetail = false
                    } label: {
                        Label("Back to preview", systemImage: "chevron.left")
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("settings-preview-detail-back")
                    sampleDetail
                } else {
                    sampleSummary
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)

        }
        .background { TabWaveBackground() }
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
        .environment(\.appTheme, theme)
        .environment(\.wavePreset, tab.preset)
        .environment(\.weatherAtmosphere, .default)
        .environment(\.waveAnimationEnabled, false)
        .environment(\.scenePhase, .inactive)
        .transaction {
            $0.animation = nil
            $0.disablesAnimations = true
        }
    }

    private var sampleSummary: some View {
        VStack(spacing: DS.Spacing.md) {
            StandardCard(padding: DS.Spacing.lg) {
                HStack(spacing: DS.Spacing.lg) {
                    ZStack {
                        ProgressRingView(progress: Double(tab.score) / (tab == .life ? 3 : 100), ringColor: tint, lineWidth: 7, size: 76)
                        Text(verbatim: "\(tab.score)\(tab == .life ? "/3" : "")")
                            .font(.title3.weight(.bold).monospacedDigit())
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(tab.metric).font(.headline)
                        Text(tab == .life ? "Two of three" : "Good")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
            StandardCard(padding: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Text("Last 7 days").font(.subheadline.weight(.semibold))
                    HStack(alignment: .bottom, spacing: DS.Spacing.sm) {
                        ForEach(Array(tab.values.enumerated()), id: \.offset) { day in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(tint.gradient)
                                .frame(maxWidth: .infinity)
                                .frame(height: max(8, day.element / (tab == .life ? 3 : 100) * 64))
                        }
                    }
                    .frame(height: 68, alignment: .bottom)
                    .accessibilityLabel("Seven day sample chart")
                }
            }
            Button {
                showingDetail = true
            } label: {
                HStack {
                    Text("View sample detail")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .foregroundStyle(theme.accentColor)
            }
            .accessibilityIdentifier("settings-preview-detail-open")
        }
    }

    private var sampleDetail: some View {
        StandardCard(padding: DS.Spacing.lg) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(tab.metric).font(.headline)
                    .accessibilityIdentifier("settings-preview-detail")
                Text(verbatim: "\(tab.score)\(tab == .life ? "/3" : "")")
                    .font(.largeTitle.weight(.bold).monospacedDigit())
                    .foregroundStyle(theme.accentColor)
                Text("Example record for theme preview")
                    .font(.subheadline).foregroundStyle(.secondary)
                Divider()
                Text("Last 7 days").font(.subheadline.weight(.semibold))
                ForEach(Array(tab.values.enumerated()), id: \.offset) { day in
                    HStack {
                        Text("Day \(day.offset + 1)")
                        Spacer()
                        Text(verbatim: "\(Int(day.element))")
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}
