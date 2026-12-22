import SwiftUI

struct BriefingArchiveView: View {
    var initialDay: Date? = nil
    let canReadHealth: Bool
    var showsCheckInLink = true

    @Environment(\.calendar) private var calendar
    @State private var store = BriefingArchiveStore.shared

    var body: some View {
        if let initialDay, !store.readFailed {
            destination(for: initialDay, snapshot: store.snapshot(on: initialDay, calendar: calendar))
        } else {
            archive
        }
    }

    private var archive: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.md) {
                if store.readFailed {
                    Text("Unable to load data.")
                    Button("Retry") { store.reload() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("briefing-archive-retry")
                } else {
                    if store.writeFailed {
                        Text("This briefing couldn’t be saved.").foregroundStyle(DS.Color.caution)
                    }
                    if store.latest == nil {
                        empty
                    } else {
                        history
                    }
                }
                if showsCheckInLink {
                    BriefingCheckInLink(canReadHealth: canReadHealth)
                }
            }
            .archiveContent()
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Past Briefings")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("briefing-archive-screen")
    }

    private var empty: some View {
        let today = DashboardClock.now()
        return Group {
            StandardCard {
                VStack(spacing: DS.Spacing.md) {
                    Image(systemName: "archivebox")
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("No saved briefings yet").font(.headline)
                    Text("The first morning briefing you open each day is saved on this device.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("briefing-archive-empty")
            }
            currentLink(today)
        }
    }

    @ViewBuilder
    private var history: some View {
        let today = calendar.startOfDay(for: DashboardClock.now())
        let entries = store.entries
        let oldest = entries.last.map { localDay($0) } ?? today
        let newest = max(today, entries.first.map { localDay($0) } ?? today)
        let days = max(0, calendar.dateComponents([.day], from: oldest, to: newest).day ?? 0)
        ForEach(0...days, id: \.self) { offset in
            if let date = calendar.date(byAdding: .day, value: -offset, to: newest) {
                if offset == 0 || isLastDayOfMonth(date) {
                    month(date)
                }
                entry(date)
            }
        }
    }

    private func localDay(_ snapshot: BriefingSnapshot) -> Date {
        let parts = snapshot.calendar.dateComponents([.year, .month, .day], from: snapshot.createdAt)
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        return local.date(from: parts) ?? snapshot.day
    }

    private func isLastDayOfMonth(_ day: Date) -> Bool {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return false }
        return !calendar.isDate(day, equalTo: next, toGranularity: .month)
    }

    private func month(_ day: Date) -> some View {
        Text(day, format: .dateTime.year().month(.wide))
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func destination(for day: Date, snapshot: BriefingSnapshot?) -> some View {
        if let snapshot {
            BriefingArchiveDetail(snapshot: snapshot, canReadHealth: canReadHealth, showsCheckInLink: showsCheckInLink,
                                  showsArchiveLink: initialDay != nil)
        } else {
            BriefingMeasurementsView(day: day, calendar: calendar, canReadHealth: canReadHealth,
                                     isMissing: true, showsArchiveLink: initialDay != nil)
        }
    }

    private func entry(_ day: Date) -> some View {
        let snapshot = store.snapshot(on: day, calendar: calendar)
        let key = BriefingSnapshot.dayKey(day, calendar: calendar)
        return NavigationLink {
            destination(for: day, snapshot: snapshot)
        } label: {
            InlineCard {
                HStack(spacing: DS.Spacing.md) {
                    VStack(spacing: DS.Spacing.xxs) {
                        Text(day, format: .dateTime.day()).font(.title2.bold().monospacedDigit())
                        Text(day, format: .dateTime.weekday(.abbreviated)).font(.caption)
                    }
                    .frame(minWidth: 44)
                    .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        if let snapshot {
                            Text(snapshot.sections.recoveryTitle).font(.headline)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: DS.Spacing.md) { savedMetrics(snapshot.evidence) }
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) { savedMetrics(snapshot.evidence) }
                            }
                            .font(.subheadline)
                            Text("Created at \(snapshot.creationTime)").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("No saved briefing").font(.headline)
                            Text("Current measurements").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("briefing-archive-entry-\(key)")
    }

    private func savedMetrics(_ evidence: BriefingEvidence) -> some View {
        ForEach([VitalSourceMetric.sleep, .rhr], id: \.self) { metric in
            Label {
                savedValue(evidence[metric], metric: metric)
            } icon: {
                Image(systemName: metric.symbolName).foregroundStyle(metric.tint)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(metric.title)
            .accessibilityValue(savedValue(evidence[metric], metric: metric))
        }
    }

    private func savedValue(_ reading: BriefingEvidence.Reading, metric: VitalSourceMetric) -> Text {
        switch reading {
        case let .recorded(value, _): Text(metric.formatted(value))
        case .missing: Text("No record")
        case .unavailable: Text("Unavailable")
        }
    }

    private func currentLink(_ day: Date) -> some View {
        NavigationLink {
            BriefingMeasurementsView(day: day, calendar: calendar, canReadHealth: canReadHealth, isMissing: true)
        } label: {
            ArchiveLinkLabel(title: "Current measurements", icon: "waveform.path.ecg")
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("briefing-archive-current-link")
    }
}

private struct BriefingArchiveDetail: View {
    let snapshot: BriefingSnapshot
    let canReadHealth: Bool
    let showsCheckInLink: Bool
    let showsArchiveLink: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(snapshot.day, format: .dateTime.year().month(.wide).day().weekday())
                    .environment(\.timeZone, snapshot.timeZone)
                    .font(.title2.bold())
                Text("Created at \(snapshot.creationTime)")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("briefing-archive-created")
                BriefingCards(
                    sections: snapshot.sections,
                    conditionColor: ConditionScore.Status(rawValue: snapshot.condition)?.color ?? DS.Color.vitals
                )
                NavigationLink {
                    BriefingMeasurementsView(
                        day: snapshot.day, calendar: snapshot.calendar, canReadHealth: canReadHealth,
                        snapshot: snapshot, showsCheckInLink: showsCheckInLink, showsArchiveLink: showsArchiveLink
                    )
                } label: {
                    ArchiveLinkLabel(title: "Measurements at creation", icon: "waveform.path.ecg")
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("briefing-archive-evidence")
                if showsCheckInLink {
                    BriefingCheckInLink(canReadHealth: canReadHealth)
                }
            }
            .archiveContent()
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Morning Briefing")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("briefing-archive-detail")
    }
}

private struct BriefingCheckInLink: View {
    let canReadHealth: Bool

    var body: some View {
        NavigationLink {
            CheckInScheduleView(canReadHealth: canReadHealth, showsArchiveLink: false)
        } label: {
            ArchiveLinkLabel(title: "Check-in schedule", icon: "bell")
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier("briefing-archive-checkin")
    }
}

private struct ArchiveLinkLabel: View {
    let title: LocalizedStringKey
    let icon: String

    var body: some View {
        InlineCard {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
            }
            .foregroundStyle(.tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}

private extension View {
    func archiveContent() -> some View {
        frame(maxWidth: DS.Layout.rootContentMaxWidth, alignment: .leading)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
    }
}

private extension BriefingSnapshot {
    var creationTime: String {
        createdAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
    }
}

private struct BriefingMeasurementsView: View {
    let day: Date
    let calendar: Calendar
    let canReadHealth: Bool
    var snapshot: BriefingSnapshot? = nil
    var isMissing = false
    var showsCheckInLink = false
    var showsArchiveLink = false

    @State private var archive = BriefingArchiveStore.shared
    private var savedEvidence: BriefingEvidence? {
        guard let snapshot else { return nil }
        guard let latest = archive.snapshot(on: day, calendar: calendar),
              latest.createdAt == snapshot.createdAt else { return snapshot.evidence }
        return snapshot.evidence.addingSources(from: latest.evidence, asOf: snapshot.createdAt)
    }

    @State private var evidence: BriefingEvidence?
    @State private var checkedAt: Date?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(day, format: .dateTime.year().month(.wide).day().weekday())
                    .environment(\.timeZone, calendar.timeZone)
                    .font(.title2.bold())
                if let snapshot {
                    Text("Created at \(snapshot.creationTime)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("briefing-archive-comparison-created")
                }
                if let checkedAt, let evidence {
                    Text("Checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach([VitalSourceMetric.sleep, .rhr, .hrv], id: \.self) { metric in
                        measurement(metric, current: evidence[metric])
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if isMissing {
                    Text("No saved briefing")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("briefing-archive-missing")
                }
                if showsArchiveLink && snapshot == nil {
                    NavigationLink {
                        BriefingArchiveView(canReadHealth: canReadHealth)
                    } label: {
                        ArchiveLinkLabel(title: "Past Briefings", icon: "archivebox")
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("briefing-archive-list-link")
                }
                if snapshot != nil {
                    Text("The saved briefing stays the same when health records change.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    NavigationLink {
                        BriefingMeasurementsView(day: day, calendar: calendar, canReadHealth: canReadHealth,
                                                 showsArchiveLink: showsArchiveLink)
                    } label: {
                        ArchiveLinkLabel(title: "Current measurements", icon: "waveform.path.ecg")
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("briefing-archive-current-link")
                }
                if showsCheckInLink {
                    BriefingCheckInLink(canReadHealth: canReadHealth)
                }
            }
            .archiveContent()
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(snapshot == nil ? "Current Measurements" : "Compare Measurements")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier(snapshot == nil ? "briefing-archive-current" : "briefing-archive-compare")
        .task(id: day) {
            let now = DashboardClock.now()
            let loaded = await BriefingEvidenceLoader.load(on: day, now: now, calendar: calendar, canReadHealth: canReadHealth)
            guard !Task.isCancelled else { return }
            evidence = loaded
            checkedAt = now
        }
    }

    private func measurement(_ metric: VitalSourceMetric, current: BriefingEvidence.Reading) -> some View {
        let saved = savedEvidence
        let original = saved?[metric]
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.md))
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                layout {
                    Label(metric.title, systemImage: metric.symbolName)
                        .font(.headline)
                        .foregroundStyle(metric.tint)
                        .accessibilityAddTraits(.isHeader)
                    if let change = saved?.change(for: metric, current: current) {
                        Text(change.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                            .accessibilityIdentifier("briefing-archive-status-\(metric.rawValue)-\(change.rawValue)")
                    }
                }
                layout {
                    if let original {
                        reading(original, metric: metric, original: true)
                    }
                    reading(current, metric: metric, original: false)
                }
            }
        }
    }

    private func reading(
        _ reading: BriefingEvidence.Reading, metric: VitalSourceMetric, original: Bool
    ) -> some View {
        let column = original ? "original" : "current"
        let id = "briefing-archive-\(column)-\(metric.rawValue)"
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if snapshot != nil {
                Text(original ? LocalizedStringKey("At creation") : "Current record")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            switch reading {
            case let .recorded(value, source):
                Text(metric.formatted(value))
                    .font(.title3.bold().monospacedDigit())
                    .accessibilityIdentifier(id)
                if original && snapshot?.evidence.basis(for: metric) == .dailyAverage {
                    Text("Daily Average").font(.caption).foregroundStyle(.secondary)
                } else if original && snapshot?.evidence.basis(for: metric) == .unknownDay {
                    Text("Record date unavailable").font(.caption).foregroundStyle(.secondary)
                } else if let source {
                    Text(source.measuredAt, format: .dateTime.hour().minute())
                        .environment(\.timeZone, calendar.timeZone)
                        .font(.subheadline)
                    Text(source.names.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if original && archive.isSaving(on: day, calendar: calendar) {
                    ProgressView("Reading measurements")
                        .controlSize(.small)
                        .font(.caption)
                        .accessibilityIdentifier("briefing-archive-checking-source")
                } else {
                    Text("Source unavailable").font(.caption).foregroundStyle(.secondary)
                }
            case .missing:
                Text("No record").font(.headline).accessibilityIdentifier(id)
            case .unavailable:
                Text("Health data unavailable").font(.headline).accessibilityIdentifier(id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension BriefingEvidence.Reading.Change {
    var title: LocalizedStringKey {
        switch self {
        case .changed: "Record changed"
        case .added: "Now available"
        case .unchanged: "Same value"
        case .missing: "No record"
        case .unavailable: "Comparison unavailable"
        }
    }
}
