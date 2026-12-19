import SwiftUI
import SwiftData

struct BodyHistoryDetailView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    private static let lightBodyIconColor = DS.Color.body.mix(with: .black, by: 0.35)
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

    private var allItems: [BodyCompositionListItem] {
        let items = viewModel.allItems(manualRecords: records)
        let recordIDs = Set(records.map(\.id))
        let remaining = inBodyReports.compactMap { report -> BodyCompositionListItem? in
            guard !recordIDs.contains(report.bodyRecordID), let measurement = report.measurement else { return nil }
            return BodyCompositionListItem(id: report.bodyRecordID.uuidString, date: report.date,
                                           weight: measurement.values[.weight], bodyFatPercentage: measurement.values[.bodyFatPercentage],
                                           muscleMass: measurement.values[.leanBodyMass], memo: "", source: .manual)
        }
        return (items + remaining).sorted { $0.date > $1.date }
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("body-history-detail-screen")

            Group {
                if allItems.isEmpty {
                    EmptyStateView(
                        icon: "figure.stand",
                        title: "No Records",
                        message: "Your body composition records will appear here."
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: DS.Spacing.sm) {
                            ForEach(Array(allItems.enumerated()), id: \.element.id) { index, item in
                                if let report = inBodyReports.first(where: { $0.bodyRecordID.uuidString == item.id }) {
                                    inBodyRow(report, item: item)
                                } else {
                                    historyRow(item, rowIndex: index)
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
        }
        .background { DetailWaveBackground() }
        .task {
            await viewModel.loadHealthKitData()
        }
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

    private func inBodyRow(_ report: InBodyMeasurementRecord, item: BodyCompositionListItem) -> some View {
        NavigationLink(value: InBodyReportDestination(id: report.id)) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack {
                    Label("InBody Result", systemImage: "doc.text.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.Color.body)
                    Spacer()
                    Text(report.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ViewThatFits(in: .horizontal) {
                    HStack { metricValues(for: item) }
                    VStack(alignment: .leading) { metricValues(for: item) }
                }
                if let muscle = report.measurement?.values[.skeletalMuscleMass] {
                    HStack(spacing: DS.Spacing.xs) {
                        Text("Skeletal Muscle Mass")
                        Text("\(muscle.formattedWithSeparator(fractionDigits: 1)) kg")
                            .fontWeight(.semibold)
                    }
                    .font(.caption)
                    .foregroundStyle(.primary)
                }
            }
            .padding(DS.Spacing.md)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("body-history-inbody-row")
        .contextMenu {
            Button(role: .destructive) {
                reportToDelete = report
                isShowingReportDeletion = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func metricValues(for item: BodyCompositionListItem) -> some View {
        if let weight = item.weight {
            metricValue(Text("\(weight.formattedWithSeparator(fractionDigits: 1)) kg"), category: .weight)
        }
        if let fat = item.bodyFatPercentage {
            metricValue(Text("\(fat.formattedWithSeparator(fractionDigits: 1))%"), category: .bodyFat)
        }
        if let muscle = item.muscleMass {
            metricValue(
                Text("\(muscle.formattedWithSeparator(fractionDigits: 1)) kg"),
                category: .leanBodyMass,
                accessibilityLabel: item.source == .manual
                    ? Text("Lean Body Mass (kg): \(muscle.formattedWithSeparator(fractionDigits: 1))")
                    : nil
            )
        }
    }

    private func metricValue(
        _ value: Text,
        category: HealthMetric.Category,
        accessibilityLabel: Text? = nil
    ) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: category.iconName)
                .foregroundStyle(colorScheme == .light ? Self.lightBodyIconColor : category.themeColor)
                .accessibilityHidden(true)
            value
                .foregroundStyle(.primary)
        }
        .font(.caption)
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.vertical, DS.Spacing.xs)
        .background(category.themeColor.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel ?? Text("\(category.displayName): \(value)"))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func historyRow(_ item: BodyCompositionListItem, rowIndex: Int) -> some View {
        HStack {
            if item.source == .healthKit {
                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(item.date, style: .date)
                    .font(.subheadline.weight(.semibold))
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        metricValues(for: item)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Spacing.xs) {
                            metricValues(for: item)
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            metricValues(for: item)
                        }
                    }
                }
            }
            Spacer()
            if item.source == .manual {
                Image(systemName: "ellipsis")
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
        .padding(DS.Spacing.md)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
        .accessibilityIdentifier(rowIdentifier(for: item, rowIndex: rowIndex))
        .contextMenu {
            if item.source == .manual, let record = findManualRecord(id: item.id) {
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
    }

    private func findManualRecord(id: String) -> BodyCompositionRecord? {
        records.first { $0.id.uuidString == id }
    }

    private func rowIdentifier(for item: BodyCompositionListItem, rowIndex: Int) -> String {
        if item.source == .manual {
            let manualIndex = allItems[..<rowIndex].filter { $0.source == .manual }.count
            return "body-history-row-manual-\(manualIndex)"
        }
        return "body-history-row-healthkit-\(rowIndex)"
    }
}
