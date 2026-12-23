import SwiftUI
import UIKit

struct CompetitionWeeklyReminderControl: View {
    let model: CompetitionModel
    @Environment(\.openURL) private var openURL

    private var enrolled: Bool {
        model.connection == .connected && model.hasSavedConsent && !model.enabledEvents.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Toggle("Weekly League Reminders", isOn: Binding(
                get: { model.remindersEnabled },
                set: { enabled in Task { await model.setRemindersEnabled(enabled) } }
            ))
            .disabled(!enrolled)
            .accessibilityIdentifier("competition-weekly-reminders-toggle")

            if !enrolled {
                Text("Join a league to turn on weekly reminders.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if model.reminderPermissionDenied {
                Text("Notifications are off for DUNE. Enable them in iPhone Settings to receive league reminders.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Open iPhone Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                }
                .accessibilityIdentifier("competition-weekly-reminders-open-settings")
            } else {
                Text("Get a reminder when a new league week begins and before it ends.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct CompetitionSettingsView: View {
    private let model: CompetitionModel
    private let preselectedEvent: CompetitionEvent?

    init(model: CompetitionModel = .shared, preselectedEvent: CompetitionEvent? = nil) {
        self.model = model
        self.preselectedEvent = preselectedEvent
    }

    var body: some View {
        ScrollView {
            if model.connection == .connected {
                CompetitionConsentView(model: model, joining: false, preselectedEvent: preselectedEvent)
                    .padding(DS.Spacing.lg)
                    .frame(maxWidth: DS.Layout.rootContentMaxWidth)
                    .frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("Game Center Disconnected", systemImage: "person.crop.circle.badge.xmark")
            }
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Sharing Settings")
    }
}

struct CompetitionConsentView: View {
    let model: CompetitionModel
    let joining: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @State private var selection: Set<CompetitionEvent>
    @State private var shareChallenge: Bool
    @State private var acknowledgedPreview: CompetitionScores?
    @State private var saving = false

    private var acknowledged: Bool { acknowledgedPreview != nil }
    private var adding: Bool {
        !selection.isSubset(of: model.enabledEvents) || (shareChallenge && !model.challengeEnabled)
    }
    private var newEvents: Set<CompetitionEvent> {
        selection.subtracting(model.enabledEvents).union(shareChallenge && !model.challengeEnabled ? [.weeklyActivity] : [])
    }
    private var previewReady: Bool {
        guard let scores = model.localScores else { return false }
        return newEvents.allSatisfy(scores.canPreview)
    }
    private var canSave: Bool {
        guard !saving, selection != model.enabledEvents || shareChallenge != model.challengeEnabled else { return false }
        guard adding else { return true }
        guard model.publicationAvailable, !model.isRefreshing,
              let preview = acknowledgedPreview, let scores = model.localScores,
              preview.week == .containing(.now), scores.week == preview.week else { return false }
        return previewReady && newEvents.allSatisfy(preview.canPreview)
            && selection.allSatisfy { preview.score(for: $0) == scores.score(for: $0) }
    }

    init(model: CompetitionModel, joining: Bool, preselectedEvent: CompetitionEvent? = nil) {
        self.model = model
        self.joining = joining
        var initial: Set<CompetitionEvent> = joining ? [] : model.enabledEvents
        if let preselectedEvent { initial.insert(preselectedEvent) }
        _selection = State(initialValue: initial)
        _shareChallenge = State(initialValue: !joining && model.enabledEvents.contains(.weeklyActivity) && model.challengeEnabled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            HeroCard(tintColor: theme.accentColor) {
                HStack(spacing: DS.Spacing.md) {
                    CompetitionMedal(event: .weeklyActivity, size: 64)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Game Center").font(.headline)
                        if let nickname = model.nickname {
                            Text(nickname).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if model.canSubmit, model.publicationAvailable {
                if !joining {
                    StandardCard {
                        CompetitionWeeklyReminderControl(model: model)
                    }
                }
                Text("Events and This Week’s Scores").font(DS.Typography.sectionTitle)
                StandardCard(padding: 0) {
                    VStack(spacing: 0) {
                        eventButton(.weeklyActivity, identifier: "competition-opt-weekly")
                        Divider().padding(.horizontal, DS.Spacing.lg)
                        eventButton(.fiveK, identifier: "competition-opt-five-k")
                        Divider().padding(.horizontal, DS.Spacing.lg)
                        eventButton(.ironTotal, identifier: "competition-opt-iron-total")
                        if selection.contains(.weeklyActivity) {
                            Divider().padding(.horizontal, DS.Spacing.lg)
                            challengeOption
                        }
                    }
                }
                if let scores = model.localScores {
                    CompetitionPeriod(week: scores.week)
                }
                CompetitionStatusView(model: model)
                if (model.localScores == nil || (adding && !previewReady)) && !model.isRefreshing {
                    Button("Refresh") { Task { await model.refresh() } }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("competition-preview-refresh")
                }
                disclosure
                if adding {
                    acknowledgment
                }
                Button {
                    save()
                } label: {
                    Text(saveTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accentColor)
                .disabled(!canSave)
                .accessibilityIdentifier("competition-save")
            } else if model.canSubmit {
                CompetitionPublicationNotice()
            } else {
                Text("View rankings here. Choose events and publish scores on iPhone.")
            }
            Button {
                model.disconnect()
                dismiss()
            } label: {
                Text(joining ? String(localized: "Not Now") : String(localized: "Disconnect Game Center"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(saving)
            .accessibilityIdentifier(joining ? "competition-later" : "competition-disconnect")
        }
        .onChange(of: model.nickname) { _, _ in
            acknowledgedPreview = nil
            selection = []
            shareChallenge = false
        }
        .onChange(of: model.localScores) { old, new in
            if old?.week != new?.week || selection.contains(where: { old?.score(for: $0) != new?.score(for: $0) }) {
                acknowledgedPreview = nil
            }
        }
        .task {
            guard !joining, model.canSubmit, model.publicationAvailable else { return }
            await model.refresh()
            await CompetitionDisplay.onWeekChange { await model.refresh() }
        }
    }

    private var saveTitle: String {
        if selection.isEmpty && !joining { return String(localized: "Stop Sharing All Scores") }
        return joining ? String(localized: "Agree and Join") : String(localized: "Save Sharing Settings")
    }

    private func save() {
        guard canSave else { return }
        saving = true
        let submitted = selection
        let challenge = shareChallenge && submitted.contains(.weeklyActivity)
        let preview = acknowledgedPreview
        Task {
            await model.updateConsent(events: submitted, preview: preview, challengeEnabled: challenge)
            if model.status == .previewChanged { acknowledgedPreview = nil }
            saving = false
            if !joining, model.enabledEvents == submitted, model.challengeEnabled == challenge { dismiss() }
        }
    }

    private func eventButton(_ event: CompetitionEvent, identifier: String) -> some View {
        let selected = selection.contains(event)
        return Button {
            if selected { selection.remove(event) } else { selection.insert(event) }
            if !selection.contains(.weeklyActivity) { shareChallenge = false }
            acknowledgedPreview = nil
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: event.leagueIcon)
                    .frame(width: 24).foregroundStyle(theme.accentColor)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(event.leagueTitle).font(.headline)
                    if let value = model.localScores?.score(for: event) {
                        Text(event.leagueValue(value)).font(.subheadline.monospacedDigit())
                    } else if event == .ironTotal && model.localScores?.strength == nil && !model.isRefreshing {
                        Text("Saved sets unavailable").font(.subheadline).foregroundStyle(.secondary)
                    } else if model.isRefreshing {
                        Text("Updating scores…").font(.subheadline).foregroundStyle(.secondary)
                    } else if model.localScores?.canPreview(event) == false {
                        Text("Workout records unavailable").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("No score yet").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if event == .ironTotal {
                        Text("Self-reported sets").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                checkmark(selected)
            }
            .frame(minHeight: 44)
            .padding(DS.Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var challengeOption: some View {
        Button {
            shareChallenge.toggle()
            acknowledgedPreview = nil
        } label: {
            HStack(alignment: .top, spacing: DS.Spacing.md) {
                Image(systemName: "bolt.fill")
                    .frame(width: 24).foregroundStyle(theme.accentColor)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Share Weekly Activity Scores for 1-on-1 Challenges").font(.headline)
                    Text("Your best challenge score stays for the week, even after a downward correction. Turning this off does not erase submitted scores.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                checkmark(shareChallenge)
            }
            .padding(DS.Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
        .accessibilityAddTraits(shareChallenge ? .isSelected : [])
        .accessibilityIdentifier("competition-opt-challenge")
    }

    private var disclosure: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Who Can See My Scores?").font(.headline)
                Text("Your nickname and scores may be visible to all Game Center players, even when you view only friends.")
                Text("This includes eligible workouts already completed this week. Only scores or times for the events you select are sent to Game Center.")
                if selection.contains(.ironTotal) {
                    Text("Iron Total shares only the combined weight from self-reported DUNE sets.")
                }
                Text("Regular rounds start every Monday at midnight (KST). Daily points reset at midnight (KST).")
                Text("Your workout details, location, heart rate, HRV and sleep stay private.")
                Text("Turning off sharing on this iPhone stops new submissions from this iPhone. Previously published scores may remain visible.")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("competition-disclosure")
    }

    private var acknowledgment: some View {
        Button {
            acknowledgedPreview = acknowledged ? nil : model.localScores
        } label: {
            HStack(alignment: .top, spacing: DS.Spacing.md) {
                checkmark(acknowledged)
                Text("I agree to publish my selected scores to Game Center each week.")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving || model.isRefreshing || !previewReady)
        .accessibilityAddTraits(acknowledged ? .isSelected : [])
        .accessibilityIdentifier("competition-agree")
    }

    private func checkmark(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(selected ? theme.accentColor : Color.secondary)
            .accessibilityHidden(true)
    }
}
