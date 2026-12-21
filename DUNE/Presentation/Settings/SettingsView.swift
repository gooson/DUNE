import SwiftUI

enum SettingsHubRoute: Hashable, Identifiable {
    case home, search, gallery, preview(AppTheme), icons, tabs
    case workout, exerciseDefaults, preferredExercises, liveActivity, runningVoice
    case alerts, healthAlerts, bedtime, otherAlerts, gameCenter, privacy, about, news, mockData, diagnostics

    var id: Self { self }

    var navigationTitle: String {
        switch self {
        case .home: "Settings"
        case .search: "Search Settings"
        case .gallery: "Themes"
        case .preview: "Theme Preview"
        case .icons: "App Icon"
        case .tabs: "Edit Tabs"
        case .workout: "Workout Settings"
        case .exerciseDefaults: "Exercise Defaults"
        case .preferredExercises: "Preferred Exercises"
        case .liveActivity: "Workout Live Activity"
        case .runningVoice: "Running Voice"
        case .alerts: "Notifications & Briefing"
        case .healthAlerts: "Health Alerts"
        case .bedtime: "Bedtime"
        case .otherAlerts: "Other Alerts"
        case .gameCenter: "Game Center"
        case .privacy: "Data & Privacy"
        case .about: "About"
        case .news: "Notifications"
        case .mockData: "Mock Data"
        case .diagnostics: "Diagnostics"
        }
    }

    var category: Self {
        switch self {
        case .preview: .gallery
        case .liveActivity, .exerciseDefaults, .preferredExercises, .runningVoice: .workout
        case .healthAlerts, .bedtime, .otherAlerts: .alerts
        case .news: .about
        default: self
        }
    }
}

struct SettingsView: View {
    let sharedHealthDataService: SharedHealthDataService?
    let canLoadHealthKitData: Bool
    let hasFailedHealthKitAuthorization: Bool
    private let entry: SettingsHubRoute
    private let selectInRootColumn: ((SettingsHubRoute) -> Void)?
    private let didApplySearchResult: (() -> Void)?

    init(
        sharedHealthDataService: SharedHealthDataService? = nil,
        canLoadHealthKitData: Bool = true,
        hasFailedHealthKitAuthorization: Bool = false,
        entry: SettingsHubRoute = .home,
        selectInRootColumn: ((SettingsHubRoute) -> Void)? = nil,
        didApplySearchResult: (() -> Void)? = nil
    ) {
        self.sharedHealthDataService = sharedHealthDataService
        self.canLoadHealthKitData = canLoadHealthKitData
        self.hasFailedHealthKitAuthorization = hasFailedHealthKitAuthorization
        self.entry = entry
        self.selectInRootColumn = selectInRootColumn
        self.didApplySearchResult = didApplySearchResult
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.tabSettingsActions) private var tabSettingsActions
    @State private var pushed: SettingsHubRoute?
    @State private var columnHistory: [SettingsHubRoute] = []
    @State private var searchQuery = ""
    @State private var showingAppliedGallery = false
    @State private var diagnosticsAvailable = false

    private var page: SettingsHubRoute { showingAppliedGallery ? .gallery : entry }

    // A sidebar selection belongs to the hub root even after expanding a pushed phone page.
    private func selectColumn(_ route: SettingsHubRoute) {
        if let selectInRootColumn {
            selectInRootColumn(route)
        } else {
            pushed = nil
            columnHistory = [route]
            searchQuery = ""
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 700
            let current = columnHistory.last ?? page
            Group {
                if wide {
                    HStack(spacing: 0) {
                        home(selection: current == .home ? .gallery : current.category, onOpen: selectColumn)
                        .frame(width: min(340, proxy.size.width * 0.38))
                        Divider()
                        column(current == .home ? .gallery : current)
                    }
                } else if !columnHistory.isEmpty {
                    // A narrowed split window keeps its selected detail and back history.
                    column(current)
                } else if page == .home {
                    home(selection: nil) { pushed = $0 }
                } else {
                    destination(page, onOpen: { pushed = $0 }, onCancel: { dismiss() },
                                preservesGalleryAfterApply: didApplySearchResult != nil, onFinish: {
                        didApplySearchResult?()
                        dismiss()
                    })
                }
            }
            .englishNavigationTitle(wide ? "Settings" : current.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(!wide && !columnHistory.isEmpty)
        }
        .toolbar(.hidden, for: .tabBar)
        .navigationDestination(item: $pushed) { next in
            SettingsView(
                sharedHealthDataService: sharedHealthDataService,
                canLoadHealthKitData: canLoadHealthKitData,
                hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization,
                entry: next,
                selectInRootColumn: selectColumn,
                didApplySearchResult: page == .search ? { showingAppliedGallery = true } : nil
            )
        }
        .task { diagnosticsAvailable = await SiriDiagnosticGate.isAvailable() }
    }

    private func home(selection: SettingsHubRoute?, onOpen: @escaping (SettingsHubRoute) -> Void) -> some View {
        SettingsHome(selected: selection, diagnosticsAvailable: diagnosticsAvailable, onOpen: onOpen)
    }

    private func column(_ route: SettingsHubRoute) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if !columnHistory.isEmpty {
                    Button {
                        columnHistory.removeLast()
                    } label: {
                        Image(systemName: "chevron.backward")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text("Go Back"))
                    .accessibilityIdentifier("settings-detail-back")
                }
                Text(verbatim: route.navigationTitle)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            .padding(.horizontal, DS.Spacing.lg)
            .frame(minHeight: 48)
            destination(route, onOpen: { columnHistory.append($0) }, onCancel: {
                if !columnHistory.isEmpty { columnHistory.removeLast() }
            }, preservesGalleryAfterApply: columnHistory.contains(.search) || didApplySearchResult != nil, onFinish: {
                selectColumn(.gallery)
            })
            .id(route)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func destination(
        _ route: SettingsHubRoute,
        onOpen: @escaping (SettingsHubRoute) -> Void,
        onCancel: @escaping () -> Void,
        preservesGalleryAfterApply: Bool,
        onFinish: @escaping () -> Void
    ) -> some View {
        switch route {
        case .gallery:
            ThemeGalleryView { onOpen(.preview($0)) }
        case .preview(let theme):
            SettingsThemePreview(theme: theme, onApply: {
                if let tabSettingsActions, !preservesGalleryAfterApply {
                    tabSettingsActions.finishTheme()
                } else {
                    onFinish()
                }
            })
        case .tabs:
            if let tabSettingsActions {
                TabLayoutEditor(
                    current: tabSettingsActions.layout,
                    active: tabSettingsActions.section,
                    onCancel: onCancel,
                    onSave: tabSettingsActions.saveLayout
                )
            }
        case .search:
            SettingsHubSearchView(query: $searchQuery, onOpen: onOpen)
        case .icons:
            AppIconPickerView()
        case .diagnostics:
            SiriDiagnosticsView()
        default:
            SettingsDetailView(
                route: route, sharedHealthDataService: sharedHealthDataService,
                canLoadHealthKitData: canLoadHealthKitData,
                hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization,
                onOpen: onOpen
            )
        }
    }
}

private struct SettingsHome: View {
    let selected: SettingsHubRoute?
    let diagnosticsAvailable: Bool
    let onOpen: (SettingsHubRoute) -> Void

    @Environment(\.appTheme) private var theme
    @AppStorage(AppIconStyle.storageKey) private var icon: AppIconStyle = .defaultStyle
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.tabSettingsActions) private var tabSettingsActions

    private var gameCenterSubtitle: LocalizedStringKey {
        switch CompetitionModel.shared.connection {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .disconnected, .unavailable: "Disconnected"
        }
    }

    private var diagnosticsBadge: Text {
        #if DEBUG
        if !SiriDiagnosticGate.usesSimulatorFixture { return Text("DEBUG") }
        #endif
        return Text("TestFlight")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.md) {
                HStack {
                    Text("Appearance").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { onOpen(.search) } label: {
                        Image(systemName: "magnifyingglass")
                            .frame(minWidth: 44, minHeight: 44)
                            .background(theme.cardBackground, in: Circle())
                    }
                    .accessibilityLabel(Text("Search Settings"))
                    .accessibilityIdentifier("settings-hub-search")
                }
                SettingsCurrentThemeCard { onOpen(.gallery) }
                Button { onOpen(.icons) } label: {
                    HStack(spacing: DS.Spacing.md) {
                        Image(icon.previewAssetName)
                            .resizable()
                            .frame(width: 32, height: 32)
                            .clipShape(.rect(cornerRadius: DS.Radius.sm))
                            .accessibilityHidden(true)
                        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())) {
                            Text("App Icon").font(.body.weight(.semibold))
                            if !typeSize.isAccessibilitySize { Spacer() }
                            Text(icon.displayName).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        chevron
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("settings-row-app-icon")
                if let tabSettingsActions {
                    tabSettings(tabSettingsActions)
                }
                Divider()
                VStack(spacing: 0) {
                    menuRow(.workout, id: "workout", title: "Workout Settings", subtitle: "Rest time and exercise defaults", symbol: "dumbbell")
                    Divider()
                    menuRow(.alerts, id: "alerts", title: "Notifications & Briefing", subtitle: "Health alerts and bedtime reminders", symbol: "bell")
                    Divider()
                    menuRow(.gameCenter, id: "game-center", title: "Game Center", subtitle: gameCenterSubtitle, symbol: "trophy")
                    Divider()
                    menuRow(.privacy, id: "privacy", title: "Data & Privacy", subtitle: "iCloud sync and permissions", symbol: "hand.raised")
                    Divider()
                    menuRow(.about, id: "about", title: "App Information", subtitle: "What's new and version", symbol: "info.circle")
                    if diagnosticsAvailable {
                        Divider()
                        HStack(spacing: DS.Spacing.sm) {
                            menuRow(.diagnostics, id: "diagnostics", title: "Diagnostics", subtitle: "Voice and notification test", symbol: "waveform")
                            diagnosticsBadge
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(theme.accentColor)
                                .padding(.horizontal, DS.Spacing.xs)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .padding(.horizontal, DS.Spacing.md)
                .background(theme.cardBackground, in: .rect(cornerRadius: DS.Radius.lg))
                if SimulatorAdvancedMockDataModeStore.isSimulatorAvailable {
                    menuRow(.mockData, id: "mockData", title: "Mock Data", subtitle: nil, symbol: "shippingbox")
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Color.surfacePrimary)
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-hub-home")
    }

    private func tabSettings(_ actions: TabSettingsActions) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Tab Layout")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            menuRow(.tabs, id: "tabs", title: "Edit Tabs", subtitle: nil, symbol: "rectangle.bottomthird.inset.filled")
            if !actions.layout.hidden.isEmpty {
                Text("Hidden Tabs")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(actions.layout.hidden) { section in
                        Button { actions.openHidden(section) } label: {
                            HStack(spacing: DS.Spacing.sm) {
                                Label {
                                    Text(verbatim: section.title)
                                } icon: {
                                    Image(systemName: section.icon)
                                        .foregroundStyle(theme.accentColor)
                                }
                                Spacer()
                                chevron
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("Open \(section.title)"))
                        .accessibilityIdentifier("settings-hidden-tab-\(section.rawValue)")
                    }
                }
                .padding(.horizontal, DS.Spacing.md)
                .background(theme.cardBackground, in: .rect(cornerRadius: DS.Radius.lg))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }

    private func menuRow(
        _ route: SettingsHubRoute, id: String, title: LocalizedStringKey,
        subtitle: LocalizedStringKey?, symbol: String
    ) -> some View {
        Button { onOpen(route) } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: symbol)
                    .foregroundStyle(theme.accentColor)
                    .frame(width: DS.Spacing.xxl)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title).font(.body.weight(.semibold))
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                chevron
            }
            .frame(minHeight: 44)
            .padding(.vertical, DS.Spacing.xs)
            .contentShape(Rectangle())
        }
        .background(selected == route ? theme.accentColor.opacity(0.10) : .clear)
        .accessibilityAddTraits(selected == route ? .isSelected : [])
        .accessibilityIdentifier(route == .tabs ? "settings-tab-layout" : "settings-hub-\(id)")
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
