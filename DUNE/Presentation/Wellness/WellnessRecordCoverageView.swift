import SwiftUI

struct WellnessRecordCoverageView: View {
    private typealias Coverage = WellnessRecordCoverage

    let loadCoverage: @Sendable () async throws -> WellnessRecordCoverage
    let bodyAgeSession: WellnessBodyAgeSession
    let bodyAgeResearch: WellnessBodyAgeResearchAccess?

    @Environment(\.scenePhase) private var scenePhase
    @State private var coverage: Coverage?
    @State private var coverageLoadID = UUID()
    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var isDelayed = false
    @State private var metric = Coverage.Metric.sleep
    @State private var selectedDay: Date?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var enteredAge = ""
    @State private var isRequestingBirthDate = false
    @State private var birthDateRequestFailed = false
    @State private var showsAgeMethod = false
    @State private var isBodyAgeEvidenceExpanded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if let bodyAgeResearch {
                    bodyAgeDetail(bodyAgeResearch)
                }
                if let coverage {
                    summary(coverage)
                    if isLoading { loadingRecords }
                    if loadFailed { Text("Could not load").font(.subheadline) }
                    if loadFailed || coverage[metric].isUnavailable { retryButton }
                } else if loadFailed {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Could not load").font(.headline)
                            retryButton
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    loadingRecords.frame(maxWidth: .infinity).padding()
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wellness-record-coverage-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle(bodyAgeResearch == nil ? "28-Day Record Coverage" : "Record Coverage")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: coverageLoadID) {
            guard isLoading else { return }
            let loadID = coverageLoadID
            do {
                try await Task.sleep(for: .seconds(3))
                if loadID == coverageLoadID, isLoading, !Task.isCancelled { isDelayed = true }
            } catch {
                return
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if let bodyAgeResearch { await bodyAgeSession.resume(bodyAgeResearch) }
            if coverage == nil { await load() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if bodyAgeResearch != nil { bodyAgeSession.suspend() }
                invalidateCoverage()
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NearbyWorkoutCache.didChange)) { _ in
            Task {
                if let bodyAgeResearch, bodyAgeResearch.requestBirthDateAccess == nil {
                    await bodyAgeSession.refresh(bodyAgeResearch.load)
                }
                await load()
            }
        }
        .refreshable {
            if let bodyAgeResearch { await bodyAgeSession.refresh(bodyAgeResearch.load) }
            await load()
        }
    }

    private func bodyAgeDetail(_ research: WellnessBodyAgeResearchAccess) -> some View {
        HeroCard(tintColor: DS.Color.body) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                let bodyAge = bodyAgeSession.result
                WellnessBodyAgeSummary(result: bodyAge, placement: .detail)

                if let bodyAge {
                    if bodyAge.estimate == nil, !bodyAge.hasFailedReads,
                       bodyAge.days.allSatisfy({ $0.restingBPM == nil && $0.sleepMinutes == nil }) {
                        Text("A recent resting heart rate or sleep record is needed.")
                            .font(.subheadline)
                    }
                    if let peak = bodyAge.peakVO2 {
                        Text("Peak VO₂ max (for reference only)")
                            .font(.caption)
                        Text(verbatim: Coverage.Metric.vo2max.formatted(peak))
                    }
                    if bodyAge.chronologicalAge == nil, research.requestBirthDateAccess != nil {
                        Text("Check your birth date and DUNE’s access in Apple Health.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Read Birth Date") {
                            Task { await requestBirthDate(research) }
                        }
                        .disabled(isRequestingBirthDate)
                        if birthDateRequestFailed {
                            Text("Could not load")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if bodyAge.chronologicalAge == nil || bodyAgeSession.manualAge != nil {
                        Text("Enter your age for this session if your synced records have no age.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        HStack {
                            TextField("Chronological Age", text: $enteredAge)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("wellness-body-age-manual-input")
                            Button("Apply Age") {
                                if let age = Int(enteredAge) { bodyAgeSession.applyAge(age) }
                            }
                            .disabled(!WellnessBodyAgeExperiment.ageRange.contains(Int(enteredAge) ?? 0))
                            .accessibilityIdentifier("wellness-body-age-apply")
                        }
                    }
                    Button {
                        showsAgeMethod = true
                    } label: {
                        Label("Calculation and Sources", systemImage: "book")
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DS.Color.body)
                    .accessibilityIdentifier("wellness-body-age-method")
                    if !bodyAge.days.isEmpty {
                        bodyAgeEvidence(bodyAge)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showsAgeMethod) {
            BodyAgeMethodView(session: bodyAgeSession)
        }
    }

    private func bodyAgeEvidence(_ result: WellnessBodyAgeExperiment) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Button {
                isBodyAgeEvidenceExpanded.toggle()
            } label: {
                HStack {
                    Text(result.estimate == nil ? "Review Health Records" : "Records Used for Estimate")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: DS.Spacing.sm)
                    Image(systemName: isBodyAgeEvidenceExpanded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(DS.Color.body)
            .accessibilityValue(Text(isBodyAgeEvidenceExpanded ? "Expanded" : "Collapsed"))
            .accessibilityIdentifier("wellness-body-age-evidence")

            if isBodyAgeEvidenceExpanded {
                bodyAgeEvidenceRows(result)
            }
        }
    }

    private func bodyAgeEvidenceRows(_ result: WellnessBodyAgeExperiment) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Daily steps do not change your age. Running cadence helps estimate intensity when heart rate is missing.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("Vigorous minutes count twice. Runs and stair workouts fill gaps in heart rate. Strength time counts separately. Weekly totals use two weeks of records.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(Array(result.days.reversed().enumerated()), id: \.element.id) { index, day in
                if index > 0 { Divider() }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(day.date, format: .dateTime.month().day())
                        .font(.subheadline.weight(.semibold))
                    if let bpm = day.restingBPM {
                        Text(verbatim: Coverage.Metric.rhr.formatted(bpm))
                    }
                    if let minutes = day.sleepMinutes {
                        Text(verbatim: Coverage.Metric.sleep.formatted(minutes))
                    }
                    if let zones = day.zoneMinutes { Text("\(Int(zones)) weighted minutes") }
                    if let strength = day.strengthMinutes { Text("Strength · \(Int(strength)) min") }
                    if day.zoneMinutes != nil {
                        if let measured = day.activity?.measuredZoneMinutes {
                            Text("Heart rate · \(measured) weighted min")
                        }
                        if let fallback = day.activity?.fallbackMinutes, fallback > 0 {
                            Text("\(fallback) min estimated without heart rate")
                        }
                    }
                    if day.restingBPM == nil && day.sleepMinutes == nil && day.zoneMinutes == nil && day.strengthMinutes == nil {
                        Text(result.hasFailedReads ? "Could not check all records" : "No eligible records")
                    } else if result.estimate != nil {
                        Text("Used for Estimate").fontWeight(.semibold)
                    }
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("wellness-body-age-evidence-row-\(index)")
            }
        }
    }

    private func requestBirthDate(_ research: WellnessBodyAgeResearchAccess) async {
        guard !isRequestingBirthDate else { return }
        isRequestingBirthDate = true
        defer { isRequestingBirthDate = false }
        do {
            try await research.requestBirthDateAccess?()
            await bodyAgeSession.refresh(research.loadAfterPermissionChange ?? research.load)
            birthDateRequestFailed = false
        } catch {
            birthDateRequestFailed = true
        }
    }

    private func summary(_ coverage: Coverage) -> some View {
        let day = selectedDay ?? coverage.window.lastDay
        let history = coverage[metric]
        return StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                metricPicker(coverage)
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                    Text(metric.title).font(.headline)
                    Spacer(minLength: 0)
                    if !history.isUnavailable {
                        Text("\(history.readings.count) of 28 days")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(metric.tint)
                            .accessibilityIdentifier("wellness-record-coverage-observed-days")
                    }
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Label {
                        Text("Requested period: \(coverage.window.displayRange)")
                    } icon: {
                        Image(systemName: "calendar").accessibilityHidden(true)
                    }
                    if let boundary = coverage.limitedStarts[metric] {
                        Text("History available from \(boundary.formatted(date: .abbreviated, time: .shortened))")
                            .accessibilityIdentifier("wellness-record-coverage-boundary")
                    } else {
                        Text("History start unconfirmed")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
                if !history.isUnavailable {
                    calendar(coverage)
                    legend(coverage)
                    Divider().accessibilityHidden(true)
                    selectedDayCard(day, in: coverage)
                    if let checkedAt = coverage.checkedAt {
                        Text("Last checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                } else {
                    Text("Could not load").font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func metricPicker(_ coverage: Coverage) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 230 : 130), spacing: DS.Spacing.sm)], spacing: DS.Spacing.sm) {
            ForEach(Coverage.Metric.allCases, id: \.self) { candidate in
                Button {
                    metric = candidate
                } label: {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(candidate.title).font(.subheadline.weight(.semibold))
                        Text(coverage[candidate].summary)
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                    .padding(DS.Spacing.sm)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(candidate == metric ? candidate.tint.opacity(0.12) : .clear,
                                in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(candidate == metric ? .isSelected : [])
                .accessibilityIdentifier("wellness-record-coverage-metric-\(candidate.rawValue)")
            }
        }
    }

    @ViewBuilder
    private func calendar(_ coverage: Coverage) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            let currentDay = selectedDay ?? coverage.window.lastDay
            Menu {
                ForEach(coverage.window.days.indices.reversed(), id: \.self) { index in
                    let day = coverage.window.days[index]
                    let status = coverage.dayStatus(for: metric, on: day)
                    Button {
                        selectedDay = day
                    } label: {
                        Label {
                            Text(day, format: .dateTime.month().day())
                        } icon: {
                            Image(systemName: status.icon)
                        }
                    }
                    .accessibilityValue(Text(status.title))
                    .accessibilityAddTraits((selectedDay ?? coverage.window.lastDay) == day ? .isSelected : [])
                    .accessibilityIdentifier("wellness-record-coverage-day-\(index)")
                }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(currentDay, format: .dateTime.month().day())
                        Text(coverage.dayStatus(for: metric, on: currentDay).title).font(.subheadline)
                    }
                } icon: {
                    Image(systemName: "calendar")
                }
                .frame(minHeight: 44)
                .accessibilityHint(Text("Choose a day"))
            }
        } else {
            ViewThatFits(in: .horizontal) {
                dayGrid(coverage, columns: 7).frame(minWidth: 308)
                dayGrid(coverage, columns: 4)
            }
        }
    }

    private func dayGrid(_ coverage: Coverage, columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: DS.Spacing.xxs) {
            ForEach(coverage.window.days.indices, id: \.self) { index in
                let day = coverage.window.days[index]
                let status = coverage.dayStatus(for: metric, on: day)
                let selected = (selectedDay ?? coverage.window.lastDay) == day
                Button {
                    selectedDay = day
                } label: {
                    VStack(spacing: DS.Spacing.xxs) {
                        Text(day, format: index == 0 || coverage.window.calendar.component(.day, from: day) == 1
                             ? .dateTime.month(.defaultDigits).day() : .dateTime.day())
                            .font(.caption.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Image(systemName: status.icon)
                            .font(.caption2)
                            .foregroundStyle(status.hasRecord ? metric.tint : DS.Color.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(selected ? metric.tint.opacity(0.16) : .clear,
                                in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                .accessibilityValue(Text(status.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("wellness-record-coverage-day-\(index)")
            }
        }
    }

    private func legend(_ coverage: Coverage) -> some View {
        let visible = Set(coverage.window.days.map { coverage.dayStatus(for: metric, on: $0) })
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: DS.Spacing.sm) {
            ForEach(Coverage.DayStatus.allCases.filter { visible.contains($0) }, id: \.self) { status in
                Label(status.title, systemImage: status.icon)
                    .foregroundStyle(status.hasRecord ? metric.tint : DS.Color.textSecondary)
            }
        }
        .font(.caption)
        .accessibilityHidden(true)
    }

    private func selectedDayCard(_ day: Date, in coverage: Coverage) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(day, format: .dateTime.year().month(.abbreviated).day())
                .font(.subheadline).foregroundStyle(DS.Color.textSecondary)
            if let reading = coverage[metric].reading(on: day) {
                Text(verbatim: metric.formatted(reading.value)).font(.headline)
                if coverage.dayStatus(for: metric, on: day) == .recordedInPartialDay {
                    Text("Part of this day is readable").font(.caption)
                }
                coverageDetailLink("View This Record", day: day, identifier: "wellness-record-coverage-selected-detail")
            } else {
                Text(coverage.dayStatus(for: metric, on: day).title)
                    .font(.headline)
            }
            coverageDetailLink("View Record List", day: nil, identifier: "wellness-record-coverage-record-list")
        }
    }

    private func coverageDetailLink(_ title: LocalizedStringKey, day: Date?, identifier: String) -> some View {
        NavigationLink {
            WellnessRecordCoverageDetail(metric: metric, requestedDay: day, selectedDay: $selectedDay, coverage: $coverage,
                                         loadFailed: $loadFailed, retry: { Task { await load() } }, invalidate: invalidateCoverage)
        } label: {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(metric.tint)
        .accessibilityIdentifier(identifier)
    }

    private var retryButton: some View {
        Button("Try again") { Task { await load() } }
            .disabled(isLoading)
    }

    private var loadingRecords: some View {
        let title: LocalizedStringKey = isDelayed ? "Checking records is taking longer" : "Loading records"
        return ProgressView(title)
    }

    private func invalidateCoverage() {
        coverageLoadID = UUID()
        coverage = nil
        isLoading = false
        loadFailed = false
    }

    private func load() async {
        guard scenePhase == .active, !Task.isCancelled, !isLoading else { return }
        let id = UUID()
        coverageLoadID = id
        isDelayed = false
        isLoading = true
        do {
            let loaded = try await loadCoverage()
            guard coverageLoadID == id else { return }
            isLoading = false
            guard !Task.isCancelled else { return }
            coverage = loaded
            if selectedDay.map(loaded.window.days.contains) != true { selectedDay = loaded.window.lastDay }
            loadFailed = false
        } catch {
            guard coverageLoadID == id else { return }
            isLoading = false
            guard !Task.isCancelled else { return }
            coverage = nil
            loadFailed = true
        }
    }
}

private extension WellnessBodyAgeExperiment.Metric {
    var title: LocalizedStringKey {
        switch self {
        case .restingHeartRate: "Resting heart rate"
        case .sleep: "Sleep"
        case .zones: "Estimated weekly zone minutes"
        case .strength: "Weekly strength training"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .restingHeartRate:
            "The adjustment starts above an average of 60 bpm and rises faster above 80 bpm."
        case .sleep:
            "Average sleep of 6 to 9 hours adds nothing. Each hour below that range adds about 1.8 years and each hour above adds about 2.9."
        case .zones:
            "Moderate minutes count once and vigorous minutes twice. The adjustment starts above 115 weighted minutes a week and stops at 500."
        case .strength:
            "A study compared 90–119 minutes a week with no strength training. DUNE scales the adjustment up to about −1.4 years at 90 minutes. Heavier weights add no extra credit."
        }
    }
}

private struct BodyAgeMethodView: View {
    let session: WellnessBodyAgeSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("How DUNE estimates body age")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            if let result = session.result {
                                BodyAgeObservationWindow(result: result)
                                Text("Record Coverage shows 28 completed days.")
                                    .foregroundStyle(.secondary)
                                if result.historyCheckFailed {
                                    Text("Could not check history availability").foregroundStyle(.secondary)
                                }
                            } else {
                                Text("Loading records").foregroundStyle(.secondary)
                            }
                            Text("DUNE adds the adjustments to your chronological age, rounds once and sets a minimum of 18. The values shown here are rounded separately.")
                            Text("The studies describe groups of people. DUNE’s conversion to years is experimental and cannot predict your lifespan.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.md) {
                            Text("Daily averages use recorded days. Training totals include only observed minutes over two weeks.")
                                .foregroundStyle(.secondary)
                            ForEach(WellnessBodyAgeExperiment.Metric.allCases, id: \.self) { metric in
                                Divider()
                                if let result = session.result {
                                    BodyAgeInputRow(result: result, metric: metric, compact: false)
                                } else {
                                    Text(metric.title).font(.headline)
                                }
                                Text(metric.explanation)
                                    .accessibilityIdentifier("wellness-body-age-rule-\(metric)")
                                if metric == .zones {
                                    Text("DUNE uses \(0.4.formatted(.percent)) and \(0.6.formatted(.percent)) of heart rate reserve. Without a heart rate reading, a stair or running minute counts once, or twice for runs at 130–300 steps per minute.")
                                    Text("DUNE counts strength sessions separately. Daily step totals and peak VO₂ max do not change the estimate.")
                                }
                            }
                        }
                    }
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Comparing periods").font(.headline).accessibilityAddTraits(.isHeader)
                            Text("A different mix of records can change the estimate. DUNE needs comparable inputs from both periods to show a change.")
                            Text("Only the current calculation is available here.").foregroundStyle(.secondary)
                        }
                    }
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Research and methods").font(.headline).accessibilityAddTraits(.isHeader)
                            source("Heart rate, sleep and activity · npj Digital Medicine", "https://doi.org/10.1038/s41746-026-03433-4", "health")
                            source("Strength training · PubMed", "https://pubmed.ncbi.nlm.nih.gov/42230125/", "strength")
                            source("Heart rate zones · Fitbit", "https://support.google.com/googlehealth/answer/14237938", "zones")
                            source("Walking cadence · CADENCE-Adults", "https://pubmed.ncbi.nlm.nih.gov/33168018/", "cadence")
                            Text("The cadence study measured walking. Using its threshold for running is a DUNE assumption.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.subheadline)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("wellness-body-age-method-scroll")
            .background { DetailWaveBackground() }
            .navigationTitle("Calculation and Sources")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("wellness-body-age-method-done")
                }
            }
        }
    }

    @ViewBuilder
    private func source(_ title: LocalizedStringKey, _ address: String, _ identifier: String) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                HStack {
                    Text(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DS.Spacing.sm)
                    Image(systemName: "arrow.up.right").accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("wellness-body-age-source-\(identifier)")
        }
    }
}

private struct BodyAgeFactorRow: View {
    let factor: WellnessBodyAgeExperiment.Factor

    var body: some View {
        let signed = factor.years.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
        HStack {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(factor.id.title).font(.subheadline.weight(.medium))
                Text("\(measurement) · \(factor.count) days").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(signed) years").monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wellness-body-age-factor-\(factor.id)")
    }

    private var measurement: String {
        switch factor.id {
        case .restingHeartRate: WellnessRecordCoverage.Metric.rhr.formatted(factor.value)
        case .sleep: WellnessRecordCoverage.Metric.sleep.formatted(factor.value)
        case .strength: String(localized: "\(Int(factor.value.rounded())) min")
        case .zones: String(localized: "\(Int(factor.value.rounded())) weighted minutes")
        }
    }
}

private struct BodyAgeObservationWindow: View {
    let result: WellnessBodyAgeExperiment

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("14 completed days")
            if let window = result.window, let lastDay = Calendar.current.date(byAdding: .day, value: -1, to: window.end) {
                let format = Date.FormatStyle.dateTime.month(.abbreviated).day()
                Text("\(window.start.formatted(format)) – \(lastDay.formatted(format))")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wellness-body-age-observation-window")
    }
}

private struct BodyAgeInputRow: View {
    let result: WellnessBodyAgeExperiment
    let metric: WellnessBodyAgeExperiment.Metric
    let compact: Bool

    var body: some View {
        let factor = result.usedFactor(metric)
        let available = result.factors.first { $0.id == metric }
        let read = result.reads[metric]
        let boundary = applicableBoundary(read?.limitedStart)
        let workoutBoundary = applicableBoundary(read?.workoutLimitedStart)
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            if let factor, !compact {
                BodyAgeFactorRow(factor: factor)
            } else {
                Text(metric.title).font(.footnote.weight(.medium))
                if let factor {
                    Text("\(factor.count) days used").foregroundStyle(.secondary)
                } else if let available {
                    Text("\(available.count) days available").foregroundStyle(.secondary)
                } else {
                    Text("Not included in this estimate").foregroundStyle(.secondary)
                }
            }
            if read?.failed == true {
                Text("Could not check all records").foregroundStyle(.secondary)
            } else if available == nil, boundary == nil, workoutBoundary == nil, !compact {
                Text("No eligible records").foregroundStyle(.secondary)
            }
            if let boundary {
                let label: LocalizedStringKey = metric == .zones
                    ? "Heart rate history from \(boundary)"
                    : "History available from \(boundary)"
                Text(label)
                    .foregroundStyle(.secondary)
            }
            if let workoutBoundary {
                Text("Workout history from \(workoutBoundary)").foregroundStyle(.secondary)
            }
            if metric == .zones, available != nil, !compact {
                if let measured = result.measuredZoneMinutes {
                    Text("Heart rate · \(measured) weighted min").foregroundStyle(.secondary)
                }
                if result.fallbackMinutes > 0 {
                    Text("\(result.fallbackMinutes) min estimated without heart rate").foregroundStyle(.secondary)
                }
                if result.measuredZoneMinutes == nil, result.fallbackMinutes == 0 {
                    Text("Heart rate breakdown unavailable").foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wellness-body-age-input-\(metric)")
    }

    private func applicableBoundary(_ date: Date?) -> String? {
        guard let date, let window = result.window, date > window.start else { return nil }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

@MainActor @Observable
final class WellnessBodyAgeSession {
    private(set) var result: WellnessBodyAgeExperiment?
    private var refreshID = UUID()
    private var isSuspended = false
    private(set) var manualAge: Int?

    func applyAge(_ age: Int) {
        guard WellnessBodyAgeExperiment.ageRange.contains(age), let result,
              result.chronologicalAge == nil || manualAge != nil else { return }
        manualAge = age
        self.result = result.applyingAge(age)
    }

    func suspend() {
        isSuspended = true
        refreshID = UUID()
        result = nil
    }

    func resume(_ access: WellnessBodyAgeResearchAccess) async {
        if isSuspended {
            await refresh(access.loadAfterPermissionChange ?? access.load, resuming: true)
        } else if result == nil {
            await refresh(access.load)
        }
    }

    func refresh(_ load: @Sendable () async -> WellnessBodyAgeExperiment, resuming: Bool = false) async {
        guard !Task.isCancelled, resuming || !isSuspended else { return }
        let id = UUID()
        refreshID = id
        result = nil
        let latest = await load()
        guard !Task.isCancelled, refreshID == id else { return }
        if resuming { isSuspended = false }
        if latest.chronologicalAge != nil { manualAge = nil }
        result = latest
        if let manualAge { applyAge(manualAge) }
    }
}

struct WellnessBodyAgeSummary: View {
    enum Placement: String {
        case entry, detail
    }

    let result: WellnessBodyAgeExperiment?
    let placement: Placement

    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 42.0

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                Text("Body Age")
                    .font(.headline)
                Text(verbatim: "Beta")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xxs)
                    .background(DS.Color.body.opacity(0.22), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier("beta"))
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: DS.Spacing.md) {
                    estimate
                    chronologicalAge
                }
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    estimate
                    chronologicalAge
                }
            }
            if placement == .detail, let result {
                BodyAgeObservationWindow(result: result)
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    ForEach(WellnessBodyAgeExperiment.Metric.allCases, id: \.self) { metric in
                        BodyAgeInputRow(result: result, metric: metric, compact: false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var estimate: some View {
        if let years = result?.estimate {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("\(years) years")
                    .font(.system(size: numberSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(DS.Color.body)
                let label: LocalizedStringKey = result?.isPartial == true ? "Partial DUNE Estimate" : "DUNE Estimate"
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier("estimate"))
        } else {
            Text(pendingTitle)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier("pending"))
        }
    }

    private var chronologicalAge: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("Chronological Age")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let years = result?.chronologicalAge {
                Text("\(years) years")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } else {
                Text("Unavailable")
                    .font(.subheadline)
            }
        }
        .padding(.leading, DS.Spacing.sm)
        .overlay(alignment: .leading) { Divider().accessibilityHidden(true) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier("chronological"))
    }

    private var pendingTitle: LocalizedStringKey {
        guard let result else { return "Loading records" }
        if result.hasFailedReads && result.factors.allSatisfy({ $0.id != .restingHeartRate && $0.id != .sleep }) {
            return "Could not check all records"
        }
        guard let age = result.chronologicalAge else { return "Enter age in details" }
        if !WellnessBodyAgeExperiment.ageRange.contains(age) { return "Outside the research age range" }
        return "Collecting more records"
    }

    private func identifier(_ element: String) -> String {
        "wellness-body-age-\(placement.rawValue)-\(element)"
    }
}

private struct WellnessRecordCoverageDetail: View {
    typealias Coverage = WellnessRecordCoverage

    let metric: Coverage.Metric
    let requestedDay: Date?
    @Binding var selectedDay: Date?
    @Binding var coverage: Coverage?
    @Binding var loadFailed: Bool
    let retry: () -> Void
    let invalidate: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if let coverage {
                    heading(coverage)
                    if let requestedDay, let reading = coverage[metric].reading(on: requestedDay) {
                        StandardCard {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                recordSummary(reading, selected: true)
                                sourceLink(for: reading.day) {
                                    Label("Measurement sources", systemImage: "info.circle")
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                }
                                .accessibilityIdentifier("wellness-record-coverage-sources-link")
                            }
                        }
                    } else if let selectedDay, coverage[metric].reading(on: selectedDay) == nil,
                              !coverage[metric].isUnavailable {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text(selectedDay, format: .dateTime.month().day())
                            Text(coverage.dayStatus(for: metric, on: selectedDay).title)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                        .font(.subheadline)
                    }
                    if coverage[metric].isUnavailable {
                        WellnessCoverageLoadFailure(retry: retry)
                    } else {
                        recordList(coverage[metric])
                    }
                } else if loadFailed {
                    WellnessCoverageLoadFailure(retry: retry)
                } else {
                    ProgressView("Loading records")
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wellness-record-coverage-detail")
        .background { DetailWaveBackground() }
        .modifier(WellnessCoverageDestinationLifecycle(needsLoad: coverage == nil && !loadFailed,
                                                       reload: retry, invalidate: invalidate))
        .englishNavigationTitle("Record Details")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func heading(_ coverage: Coverage) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(metric.title).font(DS.Typography.sectionTitle)
            Text(verbatim: coverage.window.displayRange)
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
        }
    }

    private func recordList(_ history: Coverage.History) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                let readings = history.readings
                if readings.isEmpty {
                    Text(history.summary)
                }
                ForEach(readings, id: \.day) { reading in
                    if reading.day != readings.first?.day { Divider().accessibilityHidden(true) }
                    sourceLink(for: reading.day) {
                        HStack {
                            recordSummary(reading, selected: false)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selectedDay == reading.day ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func recordSummary(_ reading: Coverage.Reading, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if selected { Text(metric.dateBasis).font(.caption).foregroundStyle(DS.Color.textSecondary) }
            Text(reading.day, format: .dateTime.year().month(.abbreviated).day())
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
                .accessibilityIdentifier("wellness-record-coverage-record-date")
            Text(verbatim: metric.formatted(reading.value)).font(.headline)
            metric.sourceLabel(for: reading)
                .font(.subheadline)
                .foregroundStyle(DS.Color.textSecondary)
                .accessibilityIdentifier("wellness-record-coverage-record-source")
        }
    }

    private func sourceLink<Label: View>(for day: Date, @ViewBuilder label: () -> Label) -> some View {
        NavigationLink {
            WellnessRecordCoverageSources(metric: metric, day: day, coverage: $coverage, loadFailed: $loadFailed,
                                          retry: retry, invalidate: invalidate)
                .onAppear { selectedDay = day }
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }
}

private struct WellnessRecordCoverageSources: View {
    let metric: WellnessRecordCoverage.Metric
    let day: Date
    @Binding var coverage: WellnessRecordCoverage?
    @Binding var loadFailed: Bool
    let retry: () -> Void
    let invalidate: () -> Void

    var body: some View {
        Group {
            if let coverage, let reading = coverage[metric].reading(on: day) {
                if let evidence = reading.vitalDay, let vital = metric.vitalMetric {
                    WellnessVitalSourceDetailsView(metric: vital, day: evidence, checkedAt: coverage.checkedAt,
                                                   dateBasis: metric.dateBasis)
                } else {
                    sourceDetails(reading, checkedAt: coverage.checkedAt)
                }
            } else if loadFailed || coverage?[metric].isUnavailable == true {
                WellnessCoverageLoadFailure(retry: retry)
            } else if coverage == nil {
                ProgressView("Loading records")
            } else {
                ContentUnavailableView("No readings yet", systemImage: "calendar")
            }
        }
        .accessibilityIdentifier("wellness-record-coverage-sources")
        .background { DetailWaveBackground() }
        .modifier(WellnessCoverageDestinationLifecycle(needsLoad: coverage == nil && !loadFailed,
                                                       reload: retry, invalidate: invalidate))
        .englishNavigationTitle("Measurement Sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sourceDetails(_ reading: WellnessRecordCoverage.Reading, checkedAt: Date?) -> some View {
        ScrollView {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(metric.title).font(.headline)
                    Text(verbatim: metric.formatted(reading.value)).font(DS.Typography.sectionTitle)
                    Text(metric.dateBasis).font(.caption).foregroundStyle(DS.Color.textSecondary)
                    Text(reading.day, format: .dateTime.year().month(.abbreviated).day())
                    if metric == .steps {
                        Text("Midnight to midnight").font(.subheadline)
                    } else if metric == .vo2max {
                        Text("Measured at \(reading.measuredAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                    metric.sourceLabel(for: reading)
                    if let checkedAt {
                        Text("Last checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(DS.Color.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct WellnessCoverageDestinationLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let needsLoad: Bool
    let reload: () -> Void
    let invalidate: () -> Void

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                if scenePhase == .active, needsLoad { reload() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { invalidate() }
            }
    }
}

private struct WellnessCoverageLoadFailure: View {
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Could not load", systemImage: "calendar")
        } actions: {
            Button("Try again", action: retry)
        }
    }
}

private extension WellnessRecordCoverage.DayStatus {
    var hasRecord: Bool { self == .recorded || self == .recordedInPartialDay }

    var title: LocalizedStringKey {
        switch self {
        case .recorded: "Has a record"
        case .recordedInPartialDay: "Record in the readable part of the day"
        case .empty: "No record"
        case .outsideHistory: "Outside readable history"
        case .partialDay: "Part of this day is readable"
        case .unavailable: "Could not load"
        }
    }

    var icon: String {
        switch self {
        case .recorded: "square.fill"
        case .empty: "square"
        case .outsideHistory: "xmark"
        case .recordedInPartialDay, .partialDay: "square.lefthalf.filled"
        case .unavailable: "exclamationmark"
        }
    }
}

private extension WellnessRecordCoverage.Window {
    var displayRange: String {
        "\(start.formatted(date: .abbreviated, time: .omitted)) – \(lastDay.formatted(date: .abbreviated, time: .omitted))"
    }
}

private extension WellnessRecordCoverage.History {
    var summary: LocalizedStringKey {
        switch self {
        case .unavailable: "Could not load"
        case .records(let days) where days.isEmpty: "No readings in this period"
        case .records(let days): "\(days.count) of 28 days"
        }
    }
}

private extension WellnessRecordCoverage.Metric {
    var title: LocalizedStringKey {
        switch self {
        case .sleep: "Sleep"
        case .rhr: "Resting heart rate"
        case .steps: "Steps"
        case .vo2max: "VO₂ max"
        }
    }

    var tint: Color {
        switch self {
        case .sleep: DS.Color.sleep
        case .rhr: DS.Color.rhr
        case .steps: DS.Color.steps
        case .vo2max: DS.Color.fitness
        }
    }

    var dateBasis: LocalizedStringKey {
        switch self {
        case .sleep: "Wake date"
        case .steps: "Daily total date"
        case .rhr, .vo2max: "Measurement date"
        }
    }

    var vitalMetric: VitalSourceMetric? {
        switch self {
        case .sleep: .sleep
        case .rhr: .rhr
        case .steps, .vo2max: nil
        }
    }

    func sourceLabel(for reading: WellnessRecordCoverage.Reading) -> Text {
        if self == .steps { return Text("Apple Health Daily Total") }
        if reading.sources.isEmpty { return Text("Source unavailable") }
        return Text(verbatim: ListFormatter.localizedString(byJoining: reading.sources))
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep: VitalSourceMetric.sleep.formatted(value)
        case .rhr: VitalSourceMetric.rhr.formatted(value)
        case .steps: value.formatted(.number.precision(.fractionLength(0)))
        case .vo2max: String(localized: "\(value.formatted(.number.precision(.fractionLength(1)))) mL/kg/min")
        }
    }
}

// Body age is a beta estimate. The exported summary never includes chronological age or birth date.
extension HeroShareSnapshot {
    static func bodyAge(_ result: WellnessBodyAgeExperiment, day: Date) -> Self? {
        guard let estimate = result.estimate else { return nil }
        let observedDays = result.days.filter {
            $0.restingBPM != nil || $0.sleepMinutes != nil || $0.zoneMinutes != nil || $0.strengthMinutes != nil
        }.count
        var snapshot = Self(metric: .bodyAge, value: estimate, total: nil, date: day,
                    evidence: .facts([
                        Fact(title: String(localized: "14 completed days"),
                             value: "\(observedDays.formatted()) / \(WellnessBodyAgeExperiment.dayCount.formatted())"),
                        Fact(title: String(localized: "Contributing Factors"), value: result.factors.count.formatted()),
                    ]),
                    unit: String(localized: "years"),
                    status: result.isPartial ? String(localized: "Partial DUNE Estimate") : String(localized: "DUNE Estimate"),
                    footerNote: String(localized: "Beta"), isPartial: result.isPartial)
        snapshot.bodyAgeCoverageCount = min(observedDays, WellnessBodyAgeExperiment.dayCount)
        return snapshot
    }
}
