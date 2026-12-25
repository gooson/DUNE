import SwiftUI
import SwiftData
import Charts

struct BodyHistoryDetailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Bindable var viewModel: BodyCompositionViewModel
    let onRecordsChanged: @MainActor () -> Void
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BodyCompositionRecord.date, order: .reverse) private var records: [BodyCompositionRecord]
    @Query(sort: \InBodyMeasurementRecord.date, order: .reverse) private var inBodyReports: [InBodyMeasurementRecord]

    @State private var recordToDelete: BodyCompositionRecord?
    @State private var isShowingDeleteConfirmation = false
    @State private var isShowingEditSheet = false
    @State private var reportToDelete: InBodyMeasurementRecord?
    @State private var isShowingReportDeletion = false
    @State private var reportDeletionFailed = false
    @State private var reportHealthCleanupIncomplete = false

    @State private var mode: HistoryMode = .records
    @State private var sourceFilter: BodyHistorySourceFilter = .all
    @State private var selectedMonth: Date?

    var body: some View {
        let events = viewModel.historyEvents(manualRecords: records, reports: inBodyReports)
        let visibleEvents = events.filter { sourceFilter.includes($0.source) }
        VStack(spacing: DS.Spacing.sm) {
            Color.clear.frame(height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("body-history-detail-screen")
            VStack(spacing: DS.Spacing.sm) {
                modePicker
                BodyHistorySourcePicker(selection: $sourceFilter)
                if viewModel.healthKitReadFailed && (sourceFilter == .all || sourceFilter == .healthkit) {
                    Label("Could not load health data. Try again.", systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .frame(maxWidth: 800)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if mode == .records {
                        recordContent(events: visibleEvents)
                    } else {
                        metricContent(events: visibleEvents)
                    }
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.bottom, DS.Spacing.xxl)
                .frame(maxWidth: 800)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await viewModel.loadHealthKitData() }
        }
        .background { DetailWaveBackground() }
        .task {
            await viewModel.loadHealthKitData()
        }
        .navigationDestination(for: BodyHistoryMetric.self) { metric in
            BodyHistoryMetricDetailView(metric: metric, events: events, initialSource: sourceFilter, healthKitReadFailed: viewModel.healthKitReadFailed)
        }
        .navigationDestination(for: BodyHistoryEventRoute.self) { route in
            if let event = events.first(where: { $0.id == route.id }) {
                eventDetail(event)
            }
        }
        .onChange(of: sourceFilter) { _, _ in selectedMonth = nil }
        .englishNavigationTitle("Body Records")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete InBody Result?", isPresented: $isShowingReportDeletion, presenting: reportToDelete) { report in
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        let healthKitRemoved = try await InBodyImportStore.delete(report, context: modelContext)
                        reportHealthCleanupIncomplete = !healthKitRemoved
                        await viewModel.loadHealthKitData()
                        onRecordsChanged()
                    } catch {
                        reportDeletionFailed = true
                    }
                    reportToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { reportToDelete = nil }
        } message: { _ in
            Text("The imported result and its linked measurements will be removed.")
        }
        .alert("Could Not Delete Result", isPresented: $reportDeletionFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
        .alert("Health App Cleanup Incomplete", isPresented: $reportHealthCleanupIncomplete) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The DUNE record was removed. Some measurements may remain in the Health app.")
        }
        .alert("Delete Record?", isPresented: $isShowingDeleteConfirmation, presenting: recordToDelete) { record in
            Button("Delete", role: .destructive) {
                let writeInput = BodyCompositionWriteInput(record: record)
                Task {
                    do {
                        try await BodyCompositionWriteService().delete(
                            recordID: record.id,
                            input: writeInput
                        )
                        await viewModel.loadHealthKitData()
                        await MainActor.run {
                            withAnimation {
                                modelContext.delete(record)
                            }
                            recordToDelete = nil
                            onRecordsChanged()
                        }
                    } catch {
                        AppLogger.healthKit.error("Deleting body record failed: \(error.localizedDescription)")
                        await MainActor.run {
                            recordToDelete = nil
                        }
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                recordToDelete = nil
            }
        } message: { record in
            Text("This record from \(record.date.formatted(date: .abbreviated, time: .omitted)) will be permanently deleted from all your devices.")
        }
        .sheet(isPresented: $isShowingEditSheet, onDismiss: {
            viewModel.editingRecord = nil
        }) {
            if let record = viewModel.editingRecord {
                BodyCompositionFormSheet(
                    viewModel: viewModel,
                    isEdit: true,
                    onSave: {
                        let previousInput = BodyCompositionWriteInput(record: record)
                        guard let draft = viewModel.createValidatedDraft() else {
                            return false
                        }
                        do {
                            try await BodyCompositionWriteService().update(
                                recordID: record.id,
                                previousInput: previousInput,
                                input: draft.writeInput
                            )
                            try modelContext.transaction {
                                viewModel.apply(draft, to: record)
                            }
                            viewModel.didFinishSaving()
                            await viewModel.loadHealthKitData()
                            isShowingEditSheet = false
                            onRecordsChanged()
                            return true
                        } catch {
                            viewModel.validationError = String(localized: "Failed to save record changes. Please try again.")
                            viewModel.didFinishSaving()
                        }
                        return false
                    }
                )
            }
        }
    }

    private enum HistoryMode: String, CaseIterable {
        case records, metrics

        var title: LocalizedStringKey {
            switch self {
            case .records: "Measurements"
            case .metrics: "Metric Trends"
            }
        }

        var icon: String {
            switch self {
            case .records: "list.bullet.rectangle"
            case .metrics: "chart.xyaxis.line"
            }
        }
    }

    private var modePicker: some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach(HistoryMode.allCases, id: \.self) { item in
                Button {
                    mode = item
                } label: {
                    Label(item.title, systemImage: item.icon)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, DS.Spacing.xs)
                        .background {
                            if mode == item {
                                RoundedRectangle(cornerRadius: DS.Radius.xl)
                                    .fill(.regularMaterial)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == item ? .isSelected : [])
                .accessibilityIdentifier("body-history-mode-\(item.rawValue)")
            }
        }
        .padding(DS.Spacing.xs)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.xxl))
    }

    @ViewBuilder
    private func recordContent(events: [BodyHistoryEvent]) -> some View {
        let calendar = Calendar.current
        let months = Set(events.compactMap { calendar.dateInterval(of: .month, for: $0.date)?.start }).sorted(by: >)
        let filtered = events.filter { event in
            guard let selectedMonth else { return true }
            return calendar.isDate(event.date, equalTo: selectedMonth, toGranularity: .month)
        }
        let groups = Dictionary(grouping: filtered, by: { calendar.startOfDay(for: $0.date) })
        let days = groups.keys.sorted(by: >)
        let manualIDs = filtered.filter { if case .manual = $0.source { true } else { false } }.map(\.id)
        let manualIndices = Dictionary(manualIDs.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let reportCount = filtered.filter { $0.reportID != nil }.count
        ViewThatFits(in: .horizontal) {
            HStack {
                monthMenu(months: months)
                Spacer(minLength: DS.Spacing.sm)
                recordCount(total: filtered.count, reports: reportCount)
            }
            VStack(alignment: .leading) {
                monthMenu(months: months)
                recordCount(total: filtered.count, reports: reportCount)
            }
        }
        if filtered.isEmpty {
            historyEmpty(message: "No records in this period")
        } else {
            ForEach(days, id: \.self) { day in
                Text(day, format: .dateTime.year().month(.wide).day().weekday(.wide))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, DS.Spacing.sm)
                    .accessibilityAddTraits(.isHeader)
                ForEach(groups[day] ?? []) { event in
                    if let reportID = event.reportID {
                        inBodyRow(event, reportID: reportID)
                    } else {
                        eventRow(event, manualIndex: manualIndices[event.id])
                    }
                }
            }
        }
    }

    private func monthMenu(months: [Date]) -> some View {
        Menu {
            Button("All Periods") { selectedMonth = nil }
                .accessibilityIdentifier("body-history-period-all")
            ForEach(months, id: \.self) { month in
                Button {
                    selectedMonth = month
                } label: {
                    if selectedMonth == month {
                        Label(month.formatted(.dateTime.year().month(.wide)), systemImage: "checkmark")
                    } else {
                        Text(month, format: .dateTime.year().month(.wide))
                    }
                }
            }
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                if let selectedMonth {
                    Text(selectedMonth, format: .dateTime.year().month(.wide))
                } else {
                    Text("All Periods")
                }
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .frame(minHeight: 44)
            .foregroundStyle(.primary)
        }
        .accessibilityIdentifier("body-history-month-filter")
    }

    private func recordCount(total: Int, reports: Int) -> some View {
        VStack(alignment: .trailing, spacing: DS.Spacing.xxs) {
            Text("\(total) records")
                .font(.subheadline.weight(.semibold))
            if sourceFilter == .all, reports > 0 {
                Text("\(reports) InBody reports")
                    .font(.caption)
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: String(total)))
        .accessibilityIdentifier("body-history-count")
    }

    private func historyEmpty(message: LocalizedStringKey) -> some View {
        VStack(spacing: DS.Spacing.md) {
            if viewModel.isLoadingHealthKit {
                ProgressView()
            } else {
                Image(systemName: "figure.stand")
                    .font(.largeTitle)
                    .foregroundStyle(DS.Color.body)
                Text(message)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                if sourceFilter != .all || selectedMonth != nil {
                    Button("Show All Records") {
                        sourceFilter = .all
                        selectedMonth = nil
                    }
                    .frame(minHeight: 44)
                    .buttonStyle(.bordered)
                } else {
                    Text("Your body composition records will appear here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(DS.Spacing.xxl)
    }

    private func inBodyRow(_ event: BodyHistoryEvent, reportID: UUID) -> some View {
        NavigationLink(value: InBodyReportDestination(id: reportID)) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            BodyHistorySourceIcon(source: event.source)
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text("InBody Result").font(.headline)
                                Text(event.source.methodTitle).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: DS.Spacing.sm)
                            Text(event.date, style: .time).font(.subheadline.weight(.semibold))
                        }
                        VStack(alignment: .leading) {
                            Label("InBody Result", systemImage: "doc.text.viewfinder").font(.headline)
                            Text(event.source.methodTitle).font(.caption).foregroundStyle(.secondary)
                            Text(event.date, style: .time).font(.subheadline.weight(.semibold))
                        }
                    }
                    reportMeasurements(event)
                    Divider()
                    HStack(alignment: .center) {
                        if !event.matchedHealthKitSources.isEmpty {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Label("Health App Linked", systemImage: "link")
                                Text(event.matchedHealthKitSources.sorted().joined(separator: " · "))
                            }
                            .foregroundStyle(.secondary)
                        } else {
                            Text("\(event.values.count) measurements")
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: DS.Spacing.xs)
                        Label("View Report", systemImage: "chevron.right")
                            .foregroundStyle(DS.Color.body)
                            .fontWeight(.semibold)
                    }
                    .font(.caption)
                    .minimumScaleFactor(0.8)
                }
            }
            .contentShape(Rectangle())
            .overlay {
                RoundedRectangle(cornerRadius: sizeClass == .regular ? DS.Radius.lg : DS.Radius.md)
                    .strokeBorder(DS.Color.body.opacity(0.36), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("body-history-inbody-row")
        .contextMenu {
            if let report = inBodyReports.first(where: { $0.id == reportID }) {
                Button(role: .destructive) {
                    reportToDelete = report
                    isShowingReportDeletion = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    @ViewBuilder
    private func reportMeasurements(_ event: BodyHistoryEvent) -> some View {
        let primary: [BodyHistoryMetric] = [.measurement(.weight), .measurement(.skeletalMuscleMass), .measurement(.bodyFatPercentage)]
        let selected = primary.filter { event.values[$0] != nil }
        let shown = selected.isEmpty ? BodyHistoryMetric.all.filter { event.values[$0] != nil }.prefix(3).map { $0 } : selected
        let columns = dynamicTypeSize.isAccessibilitySize ? 1 : max(1, shown.count)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.sm, alignment: .leading), count: columns), alignment: .leading, spacing: DS.Spacing.md) {
            ForEach(shown) { metric in
                if let value = event.values[metric] {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(metric.label).font(.caption).foregroundStyle(.secondary)
                        BodyHistoryNumber(value: value, metric: metric, font: DS.Typography.cardScore)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func eventRow(_ event: BodyHistoryEvent, manualIndex: Int?) -> some View {
        NavigationLink(value: BodyHistoryEventRoute(id: event.id)) {
            StandardCard {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Spacing.md) {
                        BodyHistorySourceIcon(source: event.source)
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(event.source.displayTitle).font(.subheadline.weight(.semibold))
                            if let name = event.source.healthAppName { Text(name).font(.caption).foregroundStyle(.secondary) }
                            Text(event.date, style: .time).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: DS.Spacing.xs)
                        eventValues(event, alignment: .trailing)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        HStack {
                            BodyHistorySourceIcon(source: event.source)
                            VStack(alignment: .leading) {
                                Text(event.source.displayTitle).font(.subheadline.weight(.semibold))
                                if let name = event.source.healthAppName { Text(name).font(.caption).foregroundStyle(.secondary) }
                                Text(event.date, style: .time).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        eventValues(event, alignment: .leading)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(manualIndex.map { "body-history-row-manual-\($0)" } ?? "body-history-row-healthkit-\(event.id)")
        .contextMenu { manualActions(event) }
    }

    private func eventValues(_ event: BodyHistoryEvent, alignment: HorizontalAlignment) -> some View {
        let available = BodyHistoryMetric.all.filter { event.values[$0] != nil }
        return VStack(alignment: alignment, spacing: DS.Spacing.xs) {
            ForEach(available) { metric in
                if let value = event.values[metric] {
                    VStack(alignment: alignment, spacing: DS.Spacing.xxs) {
                        Text(metric.label).font(.caption).foregroundStyle(.secondary)
                        BodyHistoryNumber(value: value, metric: metric, font: .title3.weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func eventDetail(_ event: BodyHistoryEvent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        HStack {
                            BodyHistorySourceIcon(source: event.source)
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text(event.source.displayTitle).font(.headline)
                                if let name = event.source.healthAppName {
                                    Text(name).foregroundStyle(.secondary)
                                }
                                Text(event.date, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        if !event.matchedHealthKitSources.isEmpty {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Label("Health App Linked", systemImage: "link")
                                Text(event.matchedHealthKitSources.sorted().joined(separator: " · "))
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        if !event.memo.isEmpty { Text(event.memo).font(.subheadline) }
                        if case .healthKit = event.source {
                            Text("This Health App record is read-only.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Measurements").font(DS.Typography.sectionTitle)
                StandardCard {
                    VStack(spacing: DS.Spacing.sm) {
                        let metrics = BodyHistoryMetric.all.filter { event.values[$0] != nil }
                        ForEach(metrics) { metric in
                            if let value = event.values[metric] {
                                NavigationLink(value: metric) {
                                    HStack {
                                        Text(metric.label)
                                        Spacer(minLength: DS.Spacing.xs)
                                        BodyHistoryNumber(value: value, metric: metric, font: .headline)
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            if metric != metrics.last { Divider() }
                        }
                    }
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Measurement Details")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("body-history-event-detail")
        .toolbar {
            if case .manual = event.source, let id = event.bodyRecordID,
               let record = records.first(where: { $0.id == id }) {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        viewModel.startEditing(record, presentsSheet: false)
                        isShowingEditSheet = true
                    } label: {
                        Image(systemName: "pencil")
                            .accessibilityLabel("Edit")
                    }
                    .accessibilityIdentifier("body-history-edit-action")
                }
            }
        }
    }

    @ViewBuilder
    private func manualActions(_ event: BodyHistoryEvent) -> some View {
        if case .manual = event.source,
           let id = event.bodyRecordID,
           let record = records.first(where: { $0.id == id }) {
            Button {
                viewModel.startEditing(record, presentsSheet: false)
                isShowingEditSheet = true
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .accessibilityIdentifier("body-history-edit-action")
            Button(role: .destructive) {
                recordToDelete = record
                isShowingDeleteConfirmation = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func metricContent(events: [BodyHistoryEvent]) -> some View {
        let available = Set(events.flatMap { $0.values.keys })
        let standard: [BodyHistoryMetric] = [.measurement(.weight), .measurement(.bodyFatPercentage), .measurement(.leanBodyMass), .measurement(.bodyMassIndex)]
        let primary = standard.filter { available.contains($0) }
            + BodyHistoryMetric.all.filter { available.contains($0) && $0.isShared && !standard.contains($0) }
        let others = BodyHistoryMetric.all.filter { available.contains($0) && !$0.isShared }
        if primary.isEmpty && others.isEmpty {
            historyEmpty(message: "No measurements for this source")
        } else {
            if !primary.isEmpty {
                HStack {
                    Text("Basic Metrics").font(DS.Typography.sectionTitle)
                    Spacer()
                    Text("Latest 10 Measurements").font(.caption).foregroundStyle(.secondary)
                }
                StandardCard {
                    VStack(spacing: DS.Spacing.md) {
                        ForEach(primary) { metric in
                            let points = BodyCompositionViewModel.metricPoints(events: events, metric: metric)
                            if let latest = points.first {
                                NavigationLink(value: metric) {
                                    metricRow(metric, latest: latest, points: points)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("body-history-metric-\(metric.id)")
                                if metric != primary.last { Divider() }
                            }
                        }
                    }
                }
            }
            if !others.isEmpty {
                HStack {
                    Text("InBody Metrics").font(DS.Typography.sectionTitle)
                    Spacer()
                    Text("InBody Result").font(.caption).foregroundStyle(.secondary)
                }
                StandardCard {
                    LazyVStack(spacing: DS.Spacing.sm) {
                        ForEach(others) { metric in
                            let points = BodyCompositionViewModel.metricPoints(events: events, metric: metric)
                            if let latest = points.first {
                                NavigationLink(value: metric) {
                                    ViewThatFits(in: .horizontal) {
                                        HStack(spacing: DS.Spacing.sm) {
                                            metricListTitle(metric, point: latest)
                                            Spacer(minLength: DS.Spacing.xs)
                                            if points.count > 1 && !metric.isCategoricalCode {
                                                BodyHistoryChart(points: Array(points.prefix(10)), metric: metric, mini: true)
                                                    .frame(width: 66, height: 30)
                                            }
                                            BodyHistoryNumber(value: latest.value, metric: metric, font: .headline)
                                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                        }
                                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                            metricListTitle(metric, point: latest)
                                            BodyHistoryNumber(value: latest.value, metric: metric, font: .headline)
                                        }
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("body-history-metric-\(metric.id)")
                            }
                            if metric != others.last { Divider() }
                        }
                    }
                }
            }
        }
    }

    private func metricListTitle(_ metric: BodyHistoryMetric, point: BodyHistoryPoint) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(metric.label).font(.subheadline.weight(.semibold))
            Text(point.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func metricRow(_ metric: BodyHistoryMetric, latest: BodyHistoryPoint, points: [BodyHistoryPoint]) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.md) {
                    metricTitle(metric)
                    Spacer(minLength: 0)
                    BodyHistoryNumber(value: latest.value, metric: metric, font: DS.Typography.cardScore, includesLabel: false)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    HStack {
                        metricTitle(metric)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    BodyHistoryNumber(value: latest.value, metric: metric, font: DS.Typography.cardScore, wrapValue: true, includesLabel: false)
                }
            }
            if points.count > 1 {
                BodyHistoryChart(points: Array(points.prefix(10)), metric: metric, mini: true)
                    .frame(height: 42)
            } else {
                Text("First Measurement")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) { metricSource(latest) }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) { metricSource(latest) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func metricTitle(_ metric: BodyHistoryMetric) -> some View {
        Label {
            Text(metric.label).font(.subheadline.weight(.semibold))
        } icon: {
            Image(systemName: metric.iconName).foregroundStyle(DS.Color.body)
        }
    }

    @ViewBuilder
    private func metricSource(_ point: BodyHistoryPoint) -> some View {
        Text(point.date, format: .dateTime.month(.abbreviated).day().hour().minute())
        Text(point.source.displayTitle)
    }
}

private struct BodyHistoryEventRoute: Hashable { let id: String }

/// The displayed source is derived solely from the stored measurement provenance.
private enum BodyHistorySourceFilter: String, CaseIterable, Identifiable {
    case all, inbody, healthkit, manual

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .inbody: "InBody"
        case .healthkit: "Health App"
        case .manual: "Manual Entry"
        }
    }

    var shareTitle: String {
        switch self {
        case .all: String(localized: "All")
        case .inbody: String(localized: "InBody")
        case .healthkit: String(localized: "Health App")
        case .manual: String(localized: "Manual Entry")
        }
    }

    func includes(_ source: BodyHistorySource) -> Bool { self == .all || self == source.filter }

    var color: Color {
        switch self {
        case .all, .inbody: DS.Color.body
        case .healthkit: DS.Color.rhr
        case .manual: DS.Color.activity
        }
    }
}

private extension BodyHistorySource {
    var filter: BodyHistorySourceFilter {
        switch self {
        case .inBody: .inbody
        case .healthKit: .healthkit
        case .manual: .manual
        }
    }

    var displayTitle: String {
        switch self {
        case .inBody: String(localized: "InBody Result")
        case .healthKit: String(localized: "Health App")
        case .manual: String(localized: "Manual Entry")
        }
    }

    var methodTitle: String {
        if case .inBody(let method) = self { return method.label }
        return displayTitle
    }

    var healthAppName: String? {
        if case .healthKit(let name, let bundleID) = self { return name ?? bundleID }
        return nil
    }

    var iconName: String {
        switch self {
        case .inBody: "doc.text.viewfinder"
        case .healthKit: "heart.fill"
        case .manual: "pencil"
        }
    }

    var chartSymbol: BasicChartSymbolShape {
        switch self {
        case .inBody: .circle
        case .healthKit: .square
        case .manual: .diamond
        }
    }
}

private extension BodyHistoryMetric {
    var iconName: String {
        switch self {
        case .measurement(.weight): "scalemass"
        case .measurement(.bodyFatPercentage): "percent"
        case .measurement(.leanBodyMass): "figure.strengthtraining.traditional"
        case .measurement(.bodyMassIndex): "figure.stand"
        default: "chart.xyaxis.line"
        }
    }
}

private struct BodyHistorySourcePicker: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var selection: BodyHistorySourceFilter
    var identifierPrefix = "body-history-source"
    var available: Set<BodyHistorySourceFilter>? = nil

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.xs), count: dynamicTypeSize >= .xxxLarge ? 2 : 4), spacing: DS.Spacing.xs) {
            ForEach(BodyHistorySourceFilter.allCases) { source in
                Button {
                    selection = source
                } label: {
                    Text(source.title)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(dynamicTypeSize >= .xxxLarge ? 1 : 0.8)
                        .foregroundStyle(selection == source ? DS.Color.body : Color.secondary)
                        .padding(.horizontal, DS.Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selection == source ? DS.Color.body.opacity(0.16) : Color.clear, in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(source != .all && source != selection && available.map { !$0.contains(source) } == true)
                .accessibilityAddTraits(selection == source ? .isSelected : [])
                .accessibilityIdentifier("\(identifierPrefix)-\(source.rawValue)")
            }
        }
    }
}

private struct BodyHistorySourceIcon: View {
    let source: BodyHistorySource

    var body: some View {
        Image(systemName: source.iconName)
            .font(.title3.weight(.semibold))
            .foregroundStyle(source.filter.color)
            .frame(width: 44, height: 44)
            .background(source.filter.color.opacity(0.15), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .accessibilityHidden(true)
    }
}

private struct BodyHistoryNumber: View {
    let value: Double
    let metric: BodyHistoryMetric
    let font: Font
    var wrapValue = false
    var includesLabel = true

    var body: some View {
        // Preserve precision for regional and water-ratio readings without inflating ordinary readings.
        let formatted = Self.formatted(value: value, metric: metric)
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
            Text(formatted)
                .font(font)
                .monospacedDigit()
                .foregroundStyle(.primary)
            if !metric.unit.isEmpty {
                Text(metric.unit).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: !wrapValue, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [includesLabel ? "\(metric.label):" : "", formatted, metric.unit]
            .filter { !$0.isEmpty }.joined(separator: " ")))
    }

    static func formatted(value: Double, metric: BodyHistoryMetric) -> String {
        value.formatted(.number.precision(.fractionLength(minimumFractionDigits(metric)...fractionDigits(metric))))
    }

    private static func fractionDigits(_ metric: BodyHistoryMetric) -> Int {
        switch metric {
        case .regionalWaterRatio, .extra(.extracellularWaterRatio): 3
        case .regionalMuscle, .regionalFat, .measurement(.waistHipRatio): 2
        default: 1
        }
    }

    private static func minimumFractionDigits(_ metric: BodyHistoryMetric) -> Int {
        switch metric {
        case .measurement(.weight), .measurement(.bodyFatPercentage), .measurement(.leanBodyMass),
            .measurement(.bodyMassIndex), .measurement(.skeletalMuscleMass), .measurement(.bodyFatMass): 1
        default: 0
        }
    }
}

private struct BodyHistoryMetricDetailView: View {
    let metric: BodyHistoryMetric
    let events: [BodyHistoryEvent]
    let healthKitReadFailed: Bool
    @State private var source: BodyHistorySourceFilter
    @State private var period: MetricPeriod = .days90

    init(metric: BodyHistoryMetric, events: [BodyHistoryEvent], initialSource: BodyHistorySourceFilter, healthKitReadFailed: Bool) {
        self.metric = metric
        self.events = events
        self.healthKitReadFailed = healthKitReadFailed
        _source = State(initialValue: initialSource)
    }

    private enum MetricPeriod: String, CaseIterable, Identifiable {
        case days30 = "30", days90 = "90", days365 = "365", all
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .days30: "30 Days"
            case .days90: "90 Days"
            case .days365: "365 Days"
            case .all: "All"
            }
        }
        var minimumDate: Date? {
            guard let days = Int(rawValue) else { return nil }
            return Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date()))
        }
    }

    var body: some View {
        let allPoints = BodyCompositionViewModel.metricPoints(events: events, metric: metric)
        let minimumDate = period.minimumDate
        let points = allPoints.filter { point in
            source.includes(point.source) && (minimumDate.map { point.date >= $0 } ?? true)
        }
        VStack(spacing: DS.Spacing.sm) {
            VStack(spacing: DS.Spacing.sm) {
                periodPicker
                BodyHistorySourcePicker(selection: $source, identifierPrefix: "body-history-metric-source",
                    available: Set(allPoints.map { $0.source.filter }))
                if healthKitReadFailed && metric.isShared && (source == .all || source == .healthkit) {
                    Label("Could not load health data. Try again.", systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .frame(maxWidth: 800)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    if let latest = points.first {
                        StandardCard {
                            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                                ViewThatFits(in: .horizontal) {
                                    HStack {
                                        Text("Latest Measurement").font(.subheadline)
                                        Spacer()
                                        Text(latest.date, format: .dateTime.year().month(.abbreviated).day().hour().minute()).font(.caption)
                                    }
                                    VStack(alignment: .leading) {
                                        Text("Latest Measurement").font(.subheadline)
                                        Text(latest.date, format: .dateTime.year().month(.abbreviated).day().hour().minute()).font(.caption)
                                    }
                                }
                                .foregroundStyle(.secondary)
                                HStack {
                                    BodyHistoryNumber(value: latest.value, metric: metric, font: DS.Typography.heroScore)
                                    Spacer(minLength: DS.Spacing.xs)
                                    Text(latest.source.displayTitle)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if metric.isCategoricalCode {
                                    Text("Reported codes are shown as recorded.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else if points.count > 1 {
                                    BodyHistoryChart(points: points, metric: metric, mini: false,
                                        dateDomain: minimumDate.map { $0...Date() })
                                        .frame(height: 205)
                                        .accessibilityIdentifier("body-history-metric-chart")
                                    legend(points)
                                } else {
                                    Text("Two measurements are needed to show a trend.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                PeriodShareFooter(snapshot: shareSnapshot(points: points, minimumDate: minimumDate),
                                                  tint: DS.Color.body)
                            }
                        }
                        HStack {
                            Text("Measurement History").font(DS.Typography.sectionTitle)
                            Spacer()
                            Text("\(points.count) records").font(.caption).foregroundStyle(.secondary)
                                .accessibilityIdentifier("body-history-metric-count")
                        }
                        .overlay(alignment: .topLeading) {
                            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                                .accessibilityIdentifier("body-history-point-list")
                        }
                        ForEach(points) { point in
                            pointRow(point)
                        }
                    } else {
                        VStack(spacing: DS.Spacing.md) {
                            Image(systemName: "chart.xyaxis.line")
                                .font(.largeTitle).foregroundStyle(DS.Color.body)
                            Text("No measurements in the selected period")
                                .font(.headline).multilineTextAlignment(.center)
                            Button("Show All Records") {
                                period = .all
                                source = .all
                            }
                            .frame(minHeight: 44)
                            .buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(DS.Spacing.xxl)
                    }
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 800)
                .frame(maxWidth: .infinity)
            }
        }
        .background { DetailWaveBackground() }
        .navigationTitle(metric.label)
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                .accessibilityIdentifier("body-history-metric-detail")
        }
    }

    private func shareSnapshot(points: [BodyHistoryPoint], minimumDate: Date?) -> PeriodShareSnapshot? {
        guard !metric.isCategoricalCode, points.count > 1, let latest = points.first,
              let earliest = points.map(\.date).min(),
              let end = Calendar.current.dateInterval(of: .day, for: Date())?.end else { return nil }
        let start = minimumDate ?? Calendar.current.startOfDay(for: earliest)
        guard start < end else { return nil }
        let sources = Set(points.map { $0.source.filter })
        let series = BodyHistorySourceFilter.allCases.filter { sources.contains($0) }.map { filter in
            PeriodShareSnapshot.Series(label: filter.shareTitle, kind: .line,
                points: points.filter { $0.source.filter == filter }.map {
                    ChartDataPoint(date: $0.date, value: $0.value)
                }, category: metric.category)
        }
        let lastDay = end.addingTimeInterval(-1)
        let range = start.formatted(date: .abbreviated, time: .omitted) + " – " +
            lastDay.formatted(date: .abbreviated, time: .omitted)
        let values = points.map(\.value).filter(\.isFinite)
        guard !values.isEmpty else { return nil }
        let facts: [HeroShareSnapshot.Fact] = [
            .init(title: String(localized: "Avg"), value: BodyHistoryNumber.formatted(value: values.reduce(0, +) / Double(values.count), metric: metric)),
            .init(title: String(localized: "Min"), value: BodyHistoryNumber.formatted(value: values.min() ?? 0, metric: metric)),
            .init(title: String(localized: "Max"), value: BodyHistoryNumber.formatted(value: values.max() ?? 0, metric: metric))
        ]
        let notice = healthKitReadFailed && metric.isShared && (source == .all || source == .healthkit)
            ? String(localized: "Partial records") : nil
        return PeriodShareSnapshot(title: metric.label, rangeLabel: range,
            basis: String(localized: "Measurements"), primaryLabel: String(localized: "Latest Measurement"),
            primaryValue: BodyHistoryNumber.formatted(value: latest.value, metric: metric), unit: metric.unit,
            start: start, end: end, series: series, facts: facts,
            source: series.map(\.label).joined(separator: " · "), notice: notice, preset: .wellness, seriesAreSources: true)
    }

    private var periodPicker: some View {
        HStack(spacing: DS.Spacing.xxs) {
            ForEach(MetricPeriod.allCases) { option in
                Button {
                    period = option
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .minimumScaleFactor(0.7)
                        .background {
                            if period == option { Capsule().fill(.regularMaterial) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(period == option ? .isSelected : [])
                .accessibilityIdentifier("body-history-metric-period-\(option.rawValue)")
            }
        }
        .padding(DS.Spacing.xs)
        .background(.thinMaterial, in: Capsule())
    }

    private func legend(_ points: [BodyHistoryPoint]) -> some View {
        let sources = Set(points.map { $0.source.filter })
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Spacing.md) { legendItems(sources) }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) { legendItems(sources) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func legendItems(_ sources: Set<BodyHistorySourceFilter>) -> some View {
        ForEach(BodyHistorySourceFilter.allCases.filter { sources.contains($0) }) { item in
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: item == .healthkit ? "square.fill" : item == .manual ? "diamond.fill" : "circle.fill")
                    .foregroundStyle(item.color).accessibilityHidden(true)
                Text(item.title)
            }
        }
    }

    @ViewBuilder
    private func pointRow(_ point: BodyHistoryPoint) -> some View {
        if let reportID = point.reportID {
            NavigationLink(value: InBodyReportDestination(id: reportID)) {
                pointCard(point)
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: BodyHistoryEventRoute(id: point.eventID)) {
                pointCard(point)
            }
            .buttonStyle(.plain)
        }
    }

    private func pointCard(_ point: BodyHistoryPoint) -> some View {
        StandardCard(padding: DS.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) {
                    BodyHistorySourceIcon(source: point.source)
                    pointDate(point)
                    Spacer(minLength: DS.Spacing.xs)
                    BodyHistoryNumber(value: point.value, metric: metric, font: .headline)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    pointDate(point)
                    BodyHistoryNumber(value: point.value, metric: metric, font: .title3.weight(.semibold))
                }
            }
        }
        .accessibilityIdentifier("body-history-point-row")
    }

    private func pointDate(_ point: BodyHistoryPoint) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            if case .inBody = point.source {
                Text(verbatim: "\(point.source.displayTitle) · \(point.source.methodTitle)")
                    .font(.subheadline.weight(.semibold))
            } else {
                Text(point.source.displayTitle).font(.subheadline.weight(.semibold))
            }
            if let name = point.source.healthAppName { Text(name).font(.caption).foregroundStyle(.secondary) }
            if !point.matchedHealthKitSources.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Label("Health App Linked", systemImage: "link")
                    Text(point.matchedHealthKitSources.sorted().joined(separator: " · "))
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Text(point.date, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct BodyHistoryChart: View {
    let points: [BodyHistoryPoint]
    let metric: BodyHistoryMetric
    let mini: Bool
    var dateDomain: ClosedRange<Date>? = nil

    private var yDomain: ClosedRange<Double> {
        let minValue = points.map(\.value).min() ?? 0
        let maxValue = points.map(\.value).max() ?? minValue
        let padding = max((maxValue - minValue) * 0.12, max(abs(maxValue) * 0.005, 0.001))
        return (minValue - padding)...(maxValue + padding)
    }

    var body: some View {
        let chronological = points.sorted { $0.date < $1.date }
        let sourceKinds = Set(points.map { $0.source.filter })
        Chart(chronological) { point in
            if sourceKinds.count == 1 && chronological.count > 1 {
                LineMark(x: .value("Date", point.date), y: .value(metric.label, point.value))
                    .foregroundStyle(point.source.filter.color)
                    .lineStyle(StrokeStyle(lineWidth: mini ? 1.5 : 2, lineCap: .round))
            }
            PointMark(x: .value("Date", point.date), y: .value(metric.label, point.value))
                .symbol(point.source.chartSymbol)
                .foregroundStyle(point.source.filter.color)
                .symbolSize(mini ? 15 : 40)
        }
        .chartYScale(domain: yDomain)
        .applyBodyHistoryDateDomain(dateDomain)
        .chartLegend(.hidden)
        .applyBodyHistoryAxes(mini: mini)
        .accessibilityLabel(Text(verbatim: "\(metric.label), \(String(localized: "\(points.count) measurements"))"))
        .accessibilityValue(Text(verbatim: [chronological.first, chronological.last].compactMap { point in
            point.map { "\($0.date.formatted(date: .abbreviated, time: .shortened)), \($0.source.displayTitle), \($0.value.formatted()) \(metric.unit)" }
        }.joined(separator: " · ")))
    }
}

private extension View {
    @ViewBuilder
    func applyBodyHistoryDateDomain(_ domain: ClosedRange<Date>?) -> some View {
        if let domain { chartXScale(domain: domain) }
        else { self }
    }

    @ViewBuilder
    func applyBodyHistoryAxes(mini: Bool) -> some View {
        if mini {
            self.chartXAxis(.hidden).chartYAxis(.hidden).accessibilityHidden(true)
        } else {
            self.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisGridLine(stroke: StrokeStyle(dash: [3, 3]))
                    AxisValueLabel()
                }
            }
        }
    }
}
