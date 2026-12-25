import SwiftUI

enum NotificationHubMetricResolver {
    private static let firstNumberRegex = try! NSRegularExpression(pattern: #"[-+]?\d+(?:[.,]\d+)*"#)
    private static let sleepHourMinuteRegex = [
        try! NSRegularExpression(pattern: #"(\d+)\s*h\s*(\d+)\s*m"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(\d+)\s*시간\s*(\d+)\s*분"#)
    ]
    private static let sleepHourRegex = [
        try! NSRegularExpression(pattern: #"(\d+)\s*h"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(\d+)\s*시간"#)
    ]
    private static let sleepMinuteRegex = [
        try! NSRegularExpression(pattern: #"(\d+)\s*m"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(\d+)\s*분"#)
    ]

    static func category(for insightType: HealthInsight.InsightType) -> HealthMetric.Category? {
        switch insightType {
        case .hrvAnomaly:
            .hrv
        case .rhrAnomaly:
            .rhr
        case .sleepComplete, .sleepDebt:
            .sleep
        case .stepGoal:
            .steps
        case .waterGoal:
            nil
        case .weightUpdate:
            .weight
        case .bodyFatUpdate:
            .bodyFat
        case .bmiUpdate:
            .bmi
        case .workoutPR:
            .exercise
        case .lifeChecklistReminder:
            nil
        case .postureReminder:
            nil
        case .dailyDigest, .healthTrend:
            nil
        }
    }

    static func metric(for item: NotificationInboxItem) -> HealthMetric? {
        guard let category = category(for: item.insightType) else { return nil }
        guard !isMergedBodyComposition(item) else { return nil }

        let parsedValue = metricValue(for: item)
        let unit = switch category {
        case .sleep, .bmi:
            ""
        default:
            category.unitLabel
        }

        return HealthMetric(
            id: "notification-\(item.id)",
            name: category.displayName,
            value: parsedValue ?? 0,
            unit: unit,
            change: nil,
            date: item.createdAt,
            category: category,
            isHistorical: true
        )
    }

    static func isMergedBodyComposition(_ item: NotificationInboxItem) -> Bool {
        [.weightUpdate, .bodyFatUpdate, .bmiUpdate].contains(item.insightType)
            && item.body.contains("\n")
    }

    private static func metricValue(for item: NotificationInboxItem) -> Double? {
        switch item.insightType {
        case .stepGoal:
            item.celebration?.metrics.first(where: { $0.unit == .steps })?.value ?? firstNumber(in: item.body)
        case .sleepComplete, .sleepDebt:
            parseSleepMinutes(in: item.body)
        case .workoutPR:
            // Legacy workout notifications might not have route payload.
            // Keep destination available without guessing a potentially wrong value.
            nil
        case .lifeChecklistReminder:
            nil
        default:
            firstNumber(in: item.body)
        }
    }

    private static func parseSleepMinutes(in text: String) -> Double? {
        for regex in sleepHourMinuteRegex {
            if let pair = integerPair(in: text, with: regex) {
                return Double(pair.0 * 60 + pair.1)
            }
        }

        for regex in sleepHourRegex {
            if let hours = firstInteger(in: text, with: regex) {
                return Double(hours * 60)
            }
        }

        for regex in sleepMinuteRegex {
            if let minutes = firstInteger(in: text, with: regex) {
                return Double(minutes)
            }
        }

        return firstNumber(in: text)
    }

    private static func firstNumber(in text: String) -> Double? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = firstNumberRegex.firstMatch(in: text, range: range),
              let numberRange = Range(match.range(at: 0), in: text) else {
            return nil
        }
        return parseNormalizedNumber(String(text[numberRange]))
    }

    private static func parseNormalizedNumber(_ numberText: String) -> Double? {
        let normalizedNumberText = numberText.replacingOccurrences(of: " ", with: "")

        if normalizedNumberText.contains("."), normalizedNumberText.contains(",") {
            return Double(normalizedNumberText.replacingOccurrences(of: ",", with: ""))
        }

        if normalizedNumberText.contains(",") {
            let components = normalizedNumberText.split(separator: ",")
            if components.count == 2, components[1].count <= 2 {
                return Double(normalizedNumberText.replacingOccurrences(of: ",", with: "."))
            }
            return Double(normalizedNumberText.replacingOccurrences(of: ",", with: ""))
        }

        return Double(normalizedNumberText)
    }

    private static func integerPair(in text: String, with regex: NSRegularExpression) -> (Int, Int)? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let firstRange = Range(match.range(at: 1), in: text),
              let secondRange = Range(match.range(at: 2), in: text),
              let firstValue = Int(text[firstRange]),
              let secondValue = Int(text[secondRange]) else {
            return nil
        }
        return (firstValue, secondValue)
    }

    private static func firstInteger(in text: String, with regex: NSRegularExpression) -> Int? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let valueRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return Int(text[valueRange])
    }
}

/// Latest-first notification inbox accessed from the Today tab toolbar.
struct NotificationHubView: View {
    enum Filter: Hashable {
        case all, health, news
    }

    let sharedHealthDataService: SharedHealthDataService?
    let canLoadHealthKitData: Bool
    let hasFailedHealthKitAuthorization: Bool
    let requestedItemID: String?
    let navigationRequestID: Int

    @State private var items: [NotificationInboxItem] = []
    @State private var unreadCount = 0
    @State private var release: WhatsNewInboxRelease?
    @State private var filter: Filter
    @State private var destination: HubDestination?
    @State private var badgePresentation: BadgePresentation?
    @State private var pendingBadgeRecordsItemID: String?
    @State private var showDeleteAllConfirmation = false
    @State private var animatedIDs: Set<String> = []
    @State private var handledNavigationRequestID: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    private let inboxManager = NotificationInboxManager.shared
    private let whatsNewStore = WhatsNewStore.shared

    init(
        sharedHealthDataService: SharedHealthDataService? = nil,
        canLoadHealthKitData: Bool = true,
        hasFailedHealthKitAuthorization: Bool = false,
        requestedItemID: String? = nil,
        navigationRequestID: Int = 0,
        initialFilter: Filter = .all
    ) {
        self.sharedHealthDataService = sharedHealthDataService
        self.canLoadHealthKitData = canLoadHealthKitData
        self.hasFailedHealthKitAuthorization = hasFailedHealthKitAuthorization
        self.requestedItemID = requestedItemID
        self.navigationRequestID = navigationRequestID
        _filter = State(initialValue: initialFilter)
    }

    private struct BadgePresentation: Identifiable {
        let id: String
        let awards: [WorkoutBadgeAward]
    }

    private enum HubDestination: Hashable, Identifiable {
        case healthTrend(metric: HealthTrendMetric, referenceDate: Date, itemID: String)
        case metric(HealthMetric, itemID: String)
        case settings
        case unavailable(itemID: String)
        case personalRecords(itemID: String)
        case competition(itemID: String)
        case sleepDetail(itemID: String)
        case postureAssessment(itemID: String)
        case dailyDigest(itemID: String)
        case message(itemID: String, title: String, body: String, createdAt: Date, insightType: HealthInsight.InsightType)

        var id: String {
            switch self {
            case .healthTrend(_, _, let itemID):
                return "health-trend-\(itemID)"
            case .metric(let metric, let itemID):
                let category = metric.category
                return "metric-\(category.rawValue)-\(itemID)"
            case .settings:
                return "settings"
            case .unavailable(let itemID):
                return "unavailable-\(itemID)"
            case .personalRecords(let itemID):
                return "personal-records-\(itemID)"
            case .competition(let itemID):
                return "competition-\(itemID)"
            case .sleepDetail(let itemID):
                return "sleep-detail-\(itemID)"
            case .postureAssessment(let itemID):
                return "posture-assessment-\(itemID)"
            case .dailyDigest(let itemID):
                return "daily-digest-\(itemID)"
            case .message(let itemID, _, _, _, _):
                return "message-\(itemID)"
            }
        }
    }

    var body: some View {
        List {
            summarySection
            filterSection

            if visibleHealthItems.isEmpty && !showsRelease {
                emptySection
            } else {
                if showsRelease { releaseSection }
                if !visibleHealthItems.isEmpty { inboxSection }
            }
        }
        .accessibilityIdentifier("notification-hub-screen")
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .background { DetailWaveBackground() }
        .navigationBarTitleDisplayMode(.inline)
        .englishNavigationTitle("Notifications")
        .toolbar(.visible, for: .tabBar)
        .confirmationDialog("Delete all notifications?", isPresented: $showDeleteAllConfirmation, titleVisibility: .visible) {
            Button("Delete All", role: .destructive) {
                inboxManager.deleteAll()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This action removes every notification from your inbox.")
        }
        .fullScreenCover(item: $badgePresentation, onDismiss: openBadgeRecordsIfRequested) { presentation in
            WorkoutBadgeRevealView(awards: presentation.awards) {
                badgePresentation = nil
            } onViewRecords: {
                pendingBadgeRecordsItemID = presentation.id
                badgePresentation = nil
            }
        }
        .navigationDestination(item: $destination) { target in
            switch target {
            case .healthTrend(let metric, let date, _):
                MetricDetailView(metric: metric.notificationMetric(referenceDate: date), trendReferenceDate: date)
            case .metric(let metric, _):
                MetricDetailView(metric: metric)
            case .settings:
                SettingsView(
                    sharedHealthDataService: sharedHealthDataService,
                    canLoadHealthKitData: canLoadHealthKitData,
                    hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
                )
            case .unavailable(let itemID):
                NotificationDestinationUnavailableView(itemID: itemID)
            case .personalRecords:
                NotificationPersonalRecordsPushView(sharedHealthDataService: sharedHealthDataService)
            case .competition:
                CompetitionHubView(canLoadHealthKitData: canLoadHealthKitData)
            case .sleepDetail:
                NotificationSleepDetailPushView(sharedHealthDataService: sharedHealthDataService)
            case .postureAssessment:
                PostureHistoryView()
            case .dailyDigest:
                DailyDigestNotificationView(
                    sharedHealthDataService: sharedHealthDataService,
                    canLoadHealthKitData: canLoadHealthKitData,
                    hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
                )
            case .message(_, let title, let body, let createdAt, let insightType):
                NotificationMessageDetailView(
                    title: title, message: body, createdAt: createdAt, insightType: insightType
                )
            }
        }
        .task {
            reload()
        }
        .task(id: navigationRequestID) {
            guard navigationRequestID > 0,
                  handledNavigationRequestID != navigationRequestID,
                  let requestedItemID else { return }
            await Task.yield()
            guard !Task.isCancelled,
                  let item = inboxManager.item(withID: requestedItemID) else { return }
            handleTap(on: item)
            handledNavigationRequestID = navigationRequestID
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NotificationInboxManager.inboxDidChangeNotification)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: WhatsNewStore.didChangeNotification)) { _ in
            reload()
        }
    }

    private var combinedUnreadCount: Int {
        unreadCount + (release?.isUnread == true ? 1 : 0)
    }

    private var visibleHealthItems: [NotificationInboxItem] {
        filter == .news ? [] : items
    }

    private var showsRelease: Bool {
        filter != .health && release != nil
    }

    private var summarySection: some View {
        Section {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    if dynamicTypeSize.isAccessibilitySize {
                        unreadSummary
                        readAllButton
                        HStack(spacing: DS.Spacing.sm) {
                            settingsButton
                            moreOptionsMenu
                        }
                    } else {
                        unreadSummary
                        HStack(spacing: DS.Spacing.sm) {
                            readAllButton
                            Spacer(minLength: DS.Spacing.sm)
                            settingsButton
                            moreOptionsMenu
                        }
                    }
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: DS.Spacing.sm, leading: DS.Spacing.lg, bottom: DS.Spacing.sm, trailing: DS.Spacing.lg))
        }
    }

    private var unreadSummary: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    unreadStatusIcon
                    unreadStatusText
                }
            } else {
                HStack(alignment: .center, spacing: DS.Spacing.md) {
                    unreadStatusIcon
                    unreadStatusText
                }
            }
        }
    }

    private var unreadStatusIcon: some View {
        Image(systemName: combinedUnreadCount > 0 ? "bell.badge.fill" : "bell")
            .font(.title2.weight(.semibold))
            .foregroundStyle(.tint)
            .frame(width: 52, height: 52)
            .background(DS.Color.warmGlow.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var unreadStatusText: some View {
        if combinedUnreadCount > 0 {
            Text("\(combinedUnreadCount) unread notifications")
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Inbox is all caught up")
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var settingsButton: some View {
        Button {
            destination = .settings
        } label: {
            Image(systemName: "gearshape")
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Notification Settings")
        .accessibilityIdentifier("notifications-open-settings-button")
    }

    private var readAllButton: some View {
        Button {
            inboxManager.markAllRead()
            if let release { whatsNewStore.markOpened(version: release.release.version, build: release.build) }
        } label: {
            Text("Read All")
                .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
        }
        .buttonStyle(.borderedProminent)
        .disabled(combinedUnreadCount == 0)
        .accessibilityIdentifier("notifications-read-all-button")
    }

    private var moreOptionsMenu: some View {
        Menu {
            Button("Delete All", role: .destructive) {
                showDeleteAllConfirmation = true
            }
            .disabled(items.isEmpty)
            .accessibilityIdentifier("notifications-delete-all-button")
        } label: {
            Image(systemName: "ellipsis")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("More Options")
        .accessibilityIdentifier("notifications-more-options-button")
    }

    private var filterSection: some View {
        Section {
            Picker("Notifications Filter", selection: $filter) {
                Text("All").tag(Filter.all)
                Text("Health").tag(Filter.health)
                Text("News").tag(Filter.news)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("notifications-filter")
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: DS.Spacing.sm, leading: DS.Spacing.lg, bottom: DS.Spacing.sm, trailing: DS.Spacing.lg))
        }
    }

    private var releaseSection: some View {
        Section {
            if let release {
                let feature = release.release.features.first(where: \.isFeatured) ?? release.release.features.first
                NavigationLink {
                    WhatsNewView(release: release.release, mode: .manual) {
                        whatsNewStore.markOpened(version: release.release.version, build: release.build)
                    }
                } label: {
                    InlineCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            let headerLayout = dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                                : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
                            headerLayout {
                                Image(systemName: "sparkles")
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(.tint)
                                    .frame(width: 44, height: 44)
                                    .background(DS.Color.warmGlow.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(feature?.title ?? String(localized: "What's New"))
                                        .font(.headline.weight(.semibold))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("notifications-news-title")
                                    Text(verbatim: release.release.version)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .layoutPriority(1)
                                if !dynamicTypeSize.isAccessibilitySize,
                                   let feature,
                                   let image = WhatsNewArtwork.thumbnail(for: feature)
                                      ?? feature.screenshotAsset.flatMap({ WhatsNewArtwork.image(named: $0) }) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 62, height: 62)
                                        .clipShape(.rect(cornerRadius: DS.Radius.md))
                                        .accessibilityHidden(true)
                                }
                            }
                            Text(release.release.intro)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("notifications-news-intro")
                            if release.isUnread {
                                Text("Unread")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(release.isUnread ? Text("Unread") : Text("Read"))
                .accessibilityIdentifier("notifications-news-release")
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }

    private var emptySection: some View {
        Section {
            EmptyStateView(
                icon: "bell.slash",
                title: emptyTitle,
                message: emptyMessage
            )
            .accessibilityIdentifier("notifications-empty-state")
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: DS.Spacing.sm, leading: DS.Spacing.lg, bottom: DS.Spacing.sm, trailing: DS.Spacing.lg))
        }
    }

    private var emptyTitle: LocalizedStringKey {
        switch filter {
        case .all: "No Notifications"
        case .health: "No Notifications"
        case .news: "No App Updates"
        }
    }

    private var emptyMessage: LocalizedStringKey {
        switch filter {
        case .all: "Updates and notifications will appear here when they arrive."
        case .health: "Notifications will appear here when they arrive."
        case .news: "App updates will appear here when available."
        }
    }

    private var inboxSection: some View {
        Section {
            ForEach(Array(visibleHealthItems.enumerated()), id: \.element.id) { index, item in
                notificationButton(for: item, index: index)
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button(item.isRead ? "Unread" : "Read") {
                        item.isRead ? inboxManager.markUnread(id: item.id) : inboxManager.markRead(id: item.id)
                    }
                    .tint(.blue)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("Delete", role: .destructive) {
                        _ = inboxManager.delete(id: item.id)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: DS.Spacing.xs, leading: DS.Spacing.lg, bottom: DS.Spacing.xs, trailing: DS.Spacing.lg))
            }
        }
    }

    private func reload() {
        items = inboxManager.items()
        unreadCount = inboxManager.unreadCount()
        release = WhatsNewInboxRelease.current()
    }

    private func openBadgeRecordsIfRequested() {
        guard let itemID = pendingBadgeRecordsItemID else { return }
        pendingBadgeRecordsItemID = nil
        destination = .personalRecords(itemID: itemID)
    }

    private func handleTap(on item: NotificationInboxItem) {
        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-notification-details"),
           item.title == "Unavailable Route Fixture" {
            destination = .unavailable(itemID: item.id)
            return
        }
        let resolvedRoute = inboxManager.resolvedRoute(for: item)
        let route = resolvedRoute?.destination
        if route == .workoutDetail || route == .lifeChecklist || route == .checkIn {
            if inboxManager.open(itemID: item.id) == nil {
                destination = .unavailable(itemID: item.id)
            }
            return
        }

        guard let opened = inboxManager.openLocally(itemID: item.id) else {
            destination = .unavailable(itemID: item.id)
            return
        }

        switch route {
        case .activityPersonalRecords:
            if item.insightType == .workoutPR, let awards = resolvedRoute?.badgeAwards, !awards.isEmpty {
                badgePresentation = BadgePresentation(id: opened.id, awards: awards)
            } else {
                destination = .personalRecords(itemID: opened.id)
            }
        case .healthTrend:
            if let metric = resolvedRoute?.trendMetric, let date = resolvedRoute?.trendReferenceDate {
                destination = .healthTrend(metric: metric, referenceDate: date, itemID: opened.id)
            } else {
                destination = .unavailable(itemID: opened.id)
            }
        case .sleepDetail:
            destination = .sleepDetail(itemID: opened.id)
        case .postureAssessment:
            destination = .postureAssessment(itemID: opened.id)
        case .dailyDigest:
            destination = .dailyDigest(itemID: opened.id)
        case .notificationHub:
            destination = messageDestination(for: opened)
        case .competition:
            destination = .competition(itemID: opened.id)
        case .workoutDetail, .lifeChecklist, .checkIn:
            break
        case nil:
            if let metric = NotificationHubMetricResolver.metric(for: opened) {
                destination = .metric(metric, itemID: opened.id)
            } else {
                destination = messageDestination(for: opened)
            }
        }
    }

    private func messageDestination(for item: NotificationInboxItem) -> HubDestination {
        .message(
            itemID: item.id, title: item.title, body: item.body,
            createdAt: item.createdAt, insightType: item.insightType
        )
    }

    @ViewBuilder
    private func notificationButton(for item: NotificationInboxItem, index: Int) -> some View {
        let button = Button {
            handleTap(on: item)
        } label: {
            notificationRow(for: item, index: index)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(notificationRowAccessibilityIdentifier(for: item))
        if NotificationPreviewContent.resolve(for: item) != nil {
            button.accessibilityElement(children: .contain)
        } else {
            button
        }
    }

    private func notificationRow(for item: NotificationInboxItem, index: Int) -> some View {
        let hint = destinationHint(for: item)

        return InlineCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(alignment: .top, spacing: DS.Spacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: DS.Radius.md)
                            .fill(iconTint(for: item.insightType).opacity(0.18))
                            .frame(width: 44, height: 44)

                        Image(systemName: item.insightType.settingsIcon)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(iconTint(for: item.insightType))
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        if dynamicTypeSize.isAccessibilitySize || NotificationPreviewContent.resolve(for: item) != nil {
                            Text(item.title)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.createdAt, format: .relative(presentation: .named))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                                Text(item.title)
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Spacer(minLength: DS.Spacing.xs)
                                Text(item.createdAt, format: .relative(presentation: .named))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !item.isRead {
                            Text("Unread")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.primary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !dynamicTypeSize.isAccessibilitySize {
                        notificationPreview(for: item)
                    }
                }

                Text(item.body)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)

                if dynamicTypeSize.isAccessibilitySize {
                    notificationPreview(for: item)
                }
                if hint.title != item.title {
                    Label(hint.title, systemImage: hint.symbol)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .stroke(item.isRead ? Color.clear : Color.accentColor.opacity(0.30), lineWidth: 1)
        }
        .opacity(reduceMotion || animatedIDs.contains(item.id) ? 1 : 0)
        .offset(y: reduceMotion || animatedIDs.contains(item.id) ? 0 : 10)
        .onAppear {
            animateRowIfNeeded(itemID: item.id, index: index)
        }
    }

    private func animateRowIfNeeded(itemID: String, index: Int) {
        guard !animatedIDs.contains(itemID) else { return }
        guard !reduceMotion else {
            animatedIDs.insert(itemID)
            return
        }

        let delay = min(Double(index), 12) * 0.035
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(DS.Animation.standard) {
                _ = animatedIDs.insert(itemID)
            }
        }
    }

    @ViewBuilder
    private func notificationPreview(for item: NotificationInboxItem) -> some View {
        if let preview = NotificationPreviewContent.resolve(for: item) {
            switch preview {
            case .badge(let artwork):
                WorkoutBadgeMedalArtwork(artwork: artwork, isUnlocked: true, diameter: 64)
                    .padding(DS.Spacing.xs)
                    .background(DS.Color.warmGlow.opacity(0.10), in: .rect(cornerRadius: DS.Radius.md))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: item.title))
                    .accessibilityIdentifier("notification-preview-badge")
            case .metric(let metric):
                VStack(spacing: DS.Spacing.xxs) {
                    Text(metric.value)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.55)
                    Text(metric.label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                }
                .multilineTextAlignment(.center)
                .padding(DS.Spacing.xs)
                .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 64, height: dynamicTypeSize.isAccessibilitySize ? nil : 64)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                .foregroundStyle(.primary)
                .background(iconTint(for: item.insightType).opacity(0.12), in: .rect(cornerRadius: DS.Radius.md))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(metric.value) \(metric.label)"))
                .accessibilityIdentifier("notification-preview-metric")
            }
        }
    }

    private func destinationHint(for item: NotificationInboxItem) -> (title: String, symbol: String) {
        let route = inboxManager.resolvedRoute(for: item)?.destination
        if route == .workoutDetail {
            return (String(localized: "Workout Detail"), "figure.strengthtraining.traditional")
        }
        if route == .activityPersonalRecords {
            return (String(localized: "Personal Records"), "trophy.fill")
        }
        if route == .sleepDetail {
            return (String(localized: "Sleep Details"), "moon.zzz")
        }
        if route == .postureAssessment {
            return (String(localized: "Posture Assessment"), "figure.stand")
        }
        if route == .dailyDigest {
            return (String(localized: "Today's Summary"), "doc.text")
        }
        if route == .lifeChecklist {
            return (String(localized: "Life Checklist"), "checklist")
        }
        if route == .notificationHub {
            return (String(localized: "Notification Detail"), "arrow.triangle.branch")
        }

        guard let category = NotificationHubMetricResolver.category(for: item.insightType),
              !NotificationHubMetricResolver.isMergedBodyComposition(item) else {
            return (String(localized: "Notification Detail"), "arrow.triangle.branch")
        }

        return (String(localized: "\(category.displayName) Detail"), category.iconName)
    }

    private func notificationRowAccessibilityIdentifier(for item: NotificationInboxItem) -> String {
        if item.route?.destination == .workoutDetail,
           let workoutID = item.route?.workoutID,
           !workoutID.isEmpty {
            return "notification-row-workout-\(workoutID)"
        }

        return "notification-row-\(item.id)"
    }

    private func iconTint(for type: HealthInsight.InsightType) -> Color {
        switch type {
        case .hrvAnomaly:
            DS.Color.hrv
        case .rhrAnomaly:
            DS.Color.rhr
        case .sleepComplete, .sleepDebt:
            DS.Color.sleep
        case .stepGoal:
            DS.Color.steps
        case .waterGoal:
            DS.Color.waterAction
        case .weightUpdate, .bodyFatUpdate, .bmiUpdate:
            DS.Color.body
        case .workoutPR:
            DS.Color.activity
        case .lifeChecklistReminder:
            DS.Color.tabLife
        case .postureReminder:
            DS.Color.body
        case .dailyDigest, .healthTrend:
            DS.Color.warmGlow
        }
    }
}

private struct NotificationMessageDetailView: View {
    let title: String
    let message: String
    let createdAt: Date
    let insightType: HealthInsight.InsightType

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let content: NotificationMessageContent

    init(title: String, message: String, createdAt: Date, insightType: HealthInsight.InsightType) {
        self.title = title
        self.message = message
        self.createdAt = createdAt
        self.insightType = insightType
        content = NotificationMessageContent(message: message, insightType: insightType)
    }

    private var palette: ScoreHeroPalette { ScoreHeroPalette(theme: theme, colorScheme: colorScheme) }
    @ScaledMetric(relativeTo: .largeTitle) private var featuredSize: CGFloat = 54

    private var changeAccent: Color {
        guard theme == .redBreath, let edition = ArtistThemeEdition.forTheme(theme) else {
            return palette.heroAccent
        }
        return edition.accent(for: .dark)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if content.measurements.isEmpty {
                    header
                    StandardCard {
                        Text(message)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("notification-message-body")
                    }
                } else {
                    measurementCards
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .padding(DS.Spacing.lg)
        }
        .accessibilityIdentifier("notification-message-detail-screen")
        .background { DetailWaveBackground() }
        .navigationBarTitleDisplayMode(.inline)
        .englishNavigationTitle("Notification")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: DS.Spacing.lg) {
            if content.measurements.isEmpty && !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: insightType.settingsIcon)
                    .font(.title2)
                    .foregroundStyle(palette.heroAccent)
                    .padding(DS.Spacing.md)
                    .background(palette.muted.opacity(DS.Opacity.overlay), in: .rect(cornerRadius: DS.Radius.lg))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text(title)
                    .font(.title2.bold())
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("notification-message-title")
                    .accessibilityAddTraits(.isHeader)
                Text(createdAt, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("notification-message-date")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.xl)
        .background(content.measurements.isEmpty ? palette.surface : .clear, in: .rect(cornerRadius: DS.Radius.xxl))
    }

    private var measurementCards: some View {
        let featured = content.featuredIndex
        let remaining = content.measurements.indices.filter { $0 != featured }
        return VStack(spacing: DS.Spacing.lg) {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                header
                if let featured {
                    measurement(at: featured, prominent: true)
                        .padding(.horizontal, DS.Spacing.xl)
                        .padding(.bottom, DS.Spacing.xl)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: DS.Radius.xxl)
                    .fill(palette.surface)
                    .overlay(alignment: .trailing) {
                        if theme == .redBreath, let edition = ArtistThemeEdition.forTheme(theme),
                           let image = edition.artwork(for: .today, scheme: colorScheme).poster {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing))
                                .opacity(colorScheme == .dark ? 0.48 : 0.32)
                                .overlay {
                                    LinearGradient(
                                        colors: [palette.surface.opacity(0.85), .clear, palette.surface.opacity(0.8)],
                                        startPoint: .top, endPoint: .bottom
                                    )
                                }
                                .accessibilityHidden(true)
                        }
                    }
                    .clipShape(.rect(cornerRadius: DS.Radius.xxl))
            }
            if !remaining.isEmpty {
                StandardCard {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.lg))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.lg))
                    layout {
                        ForEach(remaining, id: \.self) { index in
                            measurement(at: index, prominent: false)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notification-message-measurements")
    }

    private func measurement(at index: Int, prominent: Bool) -> some View {
        let item = content.measurements[index]
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(item.label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(prominent ? palette.muted : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(item.reading)
                .font(prominent ? .system(size: featuredSize, weight: .bold, design: .rounded) : DS.Typography.heroScore)
                .foregroundStyle(prominent ? palette.ink : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("notification-measurement-value-\(index)")
            if let change = item.change {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Spacing.sm) { changeLabel(change, index: index, prominent: prominent) }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        changeLabel(change, index: index, prominent: prominent)
                    }
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func changeLabel(_ change: String, index: Int, prominent: Bool) -> some View {
        Text("Since last measurement")
            .font(.caption)
            .foregroundStyle(prominent ? palette.muted : Color.secondary)
        Text(change)
            .font(.headline.monospacedDigit())
            .foregroundStyle(prominent ? changeAccent : theme.accentColor)
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xs)
            .background(changeAccent.opacity(0.14), in: Capsule())
            .accessibilityIdentifier("notification-measurement-change-\(index)")
    }
}

private struct NotificationDestinationUnavailableView: View {
    let itemID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 46

    private var palette: ScoreHeroPalette { ScoreHeroPalette(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xxl) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: min(symbolSize, 64), weight: .medium))
                        .foregroundStyle(palette.heroAccent)
                        .accessibilityHidden(true)

                    Text("Destination Unavailable")
                        .font(.largeTitle.bold())
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    Text("Could not find where this notification should open. Check your notification settings.")
                        .font(.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DS.Spacing.xxl)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: DS.Radius.xxl))

                Button {
                    dismiss()
                } label: {
                    Text("Go Back")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.md)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
                .accessibilityIdentifier("notification-destination-unavailable-back-button")

                Text("ID: \(itemID)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.top, DS.Spacing.xxl)
            .padding(.bottom, DS.Spacing.xxl)
        }
        .accessibilityIdentifier("notification-destination-unavailable-screen")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Notification")
    }
}

#Preview {
    NavigationStack {
        NotificationHubView()
    }
}


extension HealthTrendMetric {
    func notificationMetric(referenceDate: Date) -> HealthMetric {
        HealthMetric(id: "trend-" + rawValue, name: category.displayName,
                     value: 0, unit: category.unitLabel, change: nil,
                     date: referenceDate, category: category, isHistorical: true)
    }
}
