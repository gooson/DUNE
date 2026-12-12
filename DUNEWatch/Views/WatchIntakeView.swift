import SwiftUI

/// A short, local-first intake flow. The store owns persistence and delivery state.
struct WatchIntakeView: View {
    private enum Page {
        case quick
        case custom
        case confirmation
    }

    @State private var store = WatchIntakeStore.shared
    @State private var page: Page = .quick
    @State private var selectedKind: IntakeKind = .water
    @State private var amount = 250
    @State private var consumedAt = Date()
    @State private var usesPastTime = false
    @State private var savedRecord: IntakeRecord?
    @State private var undone = false
    @State private var errorMessage: String?
    @State private var today = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                switch page {
                case .quick:
                    quickContent
                case .custom:
                    customContent
                case .confirmation:
                    confirmationContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
        .navigationTitle(page == .custom ? "Custom Intake" : "Intake")
        .onAppear {
            today = Date()
            store.refresh()
        }
    }

    private var quickContent: some View {
        VStack(alignment: .leading, spacing: 5) {
            totals

            HStack(spacing: 5) {
                preset(.water, amount: 250, title: "250 mL", id: "watch-intake-water-250")
                preset(.water, amount: 500, title: "500 mL", id: "watch-intake-water-500")
            }
            HStack(spacing: 5) {
                preset(.caffeine, amount: 50, title: "50 mg", id: "watch-intake-caffeine-50")
                preset(.caffeine, amount: 100, title: "100 mg", id: "watch-intake-caffeine-100")
            }

            Button {
                selectedKind = .water
                amount = 250
                consumedAt = Date()
                usesPastTime = false
                errorMessage = nil
                page = .custom
            } label: {
                Label("Custom Amount & Time", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("watch-intake-custom")
            summaryDetails

            if store.failedCount > 0 {
                Text("iPhone transfer failed")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                retryButton
            } else if store.pendingCount > 0 {
                Text("Waiting for iPhone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var totals: some View {
        let summary = store.summary(on: today)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text("Today").foregroundStyle(.secondary)
                Spacer(minLength: 1)
                totalValues(summary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").foregroundStyle(.secondary)
                totalValues(summary)
            }
        }
        .font(.caption2.weight(.semibold))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch-intake-summary")
    }

    private func totalValues(_ summary: IntakeSummary) -> some View {
        HStack(spacing: 6) {
            Label(summary.water.map { "\($0.formatted()) mL" } ?? "—", systemImage: "drop.fill")
                .foregroundStyle(.cyan)
            Label(summary.caffeine.map { "\($0.formatted()) mg" } ?? "—", systemImage: "cup.and.saucer.fill")
                .foregroundStyle(.white)
        }
    }

    private var summaryDetails: some View {
        let summary = store.summary(on: today)
        let goals = store.goals(on: today)
        return VStack(alignment: .leading, spacing: 3) {
            if let water = summary.water, let goal = goals.water, goal > 0 {
                ProgressView(value: min(Double(water) / Double(goal), 1))
                    .tint(.cyan)
                    .accessibilityLabel("Water goal progress")
                Text("\(water.formatted()) of \(goal.formatted()) mL")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let last = summary.lastCaffeineAt {
                Text("Last caffeine: \(last.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if !store.hasSnapshot(on: today) {
                Text("iPhone totals not received yet")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func preset(_ kind: IntakeKind, amount: Int, title: LocalizedStringKey, id: String) -> some View {
        Button {
            save(kind: kind, amount: amount, at: Date())
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind == .water ? "Water" : "Caffeine")
                    .font(.caption2)
                Text(title)
                    .font(.headline)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .foregroundStyle(kind == .water ? Color.cyan : Color.white)
            .background((kind == .water ? Color.cyan : Color.brown).opacity(0.23), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
        .accessibilityLabel(kind == .water
            ? String(localized: "Record water now") + ", " + String(amount) + " mL"
            : String(localized: "Record caffeine now") + ", " + String(amount) + " mg")
        .buttonStyle(.plain)
    }

    private var customContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Type", selection: $selectedKind) {
                Text("Water").tag(IntakeKind.water)
                Text("Caffeine").tag(IntakeKind.caffeine)
            }
            .onChange(of: selectedKind) { _, newKind in
                amount = newKind == .water ? 250 : 50
                errorMessage = nil
            }

            TextField(selectedKind == .water ? "Amount (mL)" : "Amount (mg)", value: $amount, format: .number)
                .accessibilityIdentifier("watch-intake-amount")

            Toggle("Earlier time", isOn: $usesPastTime)
                .onChange(of: usesPastTime) { _, enabled in
                    if !enabled { consumedAt = Date() }
                }

            if usesPastTime {
                DatePicker(
                    "Date and time",
                    selection: $consumedAt,
                    in: (Calendar.current.date(byAdding: .day, value: -30, to: today) ?? today)...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .accessibilityIdentifier("watch-intake-time")
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("watch-intake-error")
            }

            Button("Save Intake") {
                save(kind: selectedKind, amount: amount, at: usesPastTime ? consumedAt : Date())
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("watch-intake-save")

            Button("Quick Options") {
                errorMessage = nil
                page = .quick
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var confirmationContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let record = savedRecord {
                Label(undone ? "Intake removed" : "Saved on Watch",
                      systemImage: undone ? "arrow.uturn.backward" : "checkmark.circle.fill")
                    .font(.headline)
                    .accessibilityIdentifier("watch-intake-confirmation")
                HStack(spacing: 5) {
                    Text(record.kind == .water ? "Water" : "Caffeine")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(record.amount.formatted()) \(record.kind.unit)")
                        .font(.headline)
                }
                Text(record.consumedAt.formatted(date: Calendar.current.isDateInToday(record.consumedAt) ? .omitted : .abbreviated,
                                                 time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                deliveryLabel(for: record)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if !undone {
                    Button("Undo Intake") {
                        do {
                            try store.undo(id: record.id)
                            undone = true
                            errorMessage = nil
                        } catch {
                            errorMessage = String(localized: "Could not undo intake")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("watch-intake-undo")
                }

                if store.failedCount > 0 { retryButton }

                Button("Quick Options") {
                    errorMessage = nil
                    page = .quick
                }
                .frame(maxWidth: .infinity, minHeight: 44)

                totals
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("watch-intake-error")
            }
        }
    }

    @ViewBuilder
    private func deliveryLabel(for record: IntakeRecord) -> some View {
        switch store.status(for: record.id) {
        case .waiting:
            Text(undone ? "Undo queued for iPhone" : "Waiting for iPhone")
        case .delivered:
            Text(undone ? "Undo synced to iPhone" : "On iPhone")
        case .failed:
            Text("iPhone transfer failed")
        case .review:
            Text("Needs review on iPhone")
        }
    }

    private var retryButton: some View {
        Button("Retry Transfer") { store.retry() }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("watch-intake-retry")
    }

    private func save(kind: IntakeKind, amount: Int, at date: Date) {
        guard page != .confirmation else { return }
        guard IntakeRecord.amountRange.contains(amount) else {
            errorMessage = String(localized: "Check the intake amount")
            return
        }
        guard date <= Date(), date >= (Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()) else {
            errorMessage = String(localized: "Choose a time in the last 30 days")
            return
        }
        do {
            savedRecord = try store.save(kind: kind, amount: amount, consumedAt: date)
            undone = false
            errorMessage = nil
            today = Date()
            page = .confirmation
        } catch {
            errorMessage = String(localized: "Could not save intake")
        }
    }
}
