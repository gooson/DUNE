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
                    StandardCard {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Coverage.Metric.allCases, id: \.self) { metric in
                                if metric != .sleep { Divider().accessibilityHidden(true) }
                                NavigationLink {
                                    WellnessRecordCoverageDetail(metric: metric, coverage: $coverage, unavailable: loadFailed)
                                } label: {
                                    HStack(spacing: DS.Spacing.md) {
                                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                            Text(metric.title).font(.headline)
                                            Text(coverage[metric].summary).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                    }
                                    .padding(.vertical, DS.Spacing.sm)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("wellness-record-coverage-metric-\(metric.rawValue)")
                            }
                        }
                    }
                    if coverage.histories.values.contains(where: \.isUnavailable) {
                        retryButton
                    }
                } else if loadFailed {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Could not load").font(.headline)
                            retryButton
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ProgressView("Loading records")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wellness-record-coverage-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Record Coverage")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if bodyAgeSession.result == nil, let bodyAgeResearch { await bodyAgeSession.refresh(bodyAgeResearch.load) }
            if coverage == nil { await load() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                coverageLoadID = UUID()
                coverage = nil
                isLoading = false
                loadFailed = false
            } else if phase == .active, coverage == nil {
                Task { await load() }
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NearbyWorkoutCache.didChange)) { _ in
            guard let bodyAgeResearch, bodyAgeResearch.requestBirthDateAccess == nil else { return }
            Task {
                await bodyAgeSession.refresh(bodyAgeResearch.load)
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
        HeroCard(tintColor: DS.Color.sleep) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Label("Sleep record coverage", systemImage: "moon.zzz")
                    .font(.headline)
                switch coverage[.sleep] {
                case .unavailable:
                    Text("Could not load")
                        .font(DS.Typography.sectionTitle)
                case .records(let days):
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                            observedDays(days.count)
                            dayLimit
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            observedDays(days.count)
                            dayLimit
                        }
                    }
                    availabilityStrip(coverage.window.days, history: coverage[.sleep])
                }
                Text(verbatim: coverage.window.displayRange)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func availabilityStrip(_ dates: [Date], history: Coverage.History) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(alignment: .top, spacing: DS.Spacing.sm) {
                ForEach(Array(stride(from: 0, to: dates.count, by: 7)), id: \.self) { start in
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        HStack(spacing: DS.Spacing.xxs) {
                            ForEach(dates[start..<min(start + 7, dates.count)], id: \.self) { day in
                                let recorded = history.hasReading(on: day)
                                dayMark(recorded: recorded)
                                    .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                                    .accessibilityValue(recorded ? Text("Has a record") : Text("No record"))
                            }
                        }
                        Text(dates[start], format: .dateTime.month(.defaultDigits).day())
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.lg) { stripLegend }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) { stripLegend }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private func dayMark(recorded: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Spacing.xxs)
        return shape
            .fill(recorded ? DS.Color.sleep : Color.clear)
            .overlay { shape.strokeBorder(recorded ? Color.clear : Color.secondary.opacity(0.5)) }
            .frame(height: DS.Spacing.lg)
            .accessibilityElement()
    }

    @ViewBuilder
    private var stripLegend: some View {
        HStack(spacing: DS.Spacing.xs) {
            dayMark(recorded: true).frame(width: DS.Spacing.sm)
            Text("Has a record")
        }
        HStack(spacing: DS.Spacing.xs) {
            dayMark(recorded: false).frame(width: DS.Spacing.sm)
            Text("No record")
        }
    }

    private var retryButton: some View {
        Button("Try again") { Task { await load() } }
            .disabled(isLoading)
    }

    private func observedDays(_ count: Int) -> some View {
        Text(count, format: .number)
            .font(DS.Typography.heroScore)
            .monospacedDigit()
            .accessibilityIdentifier("wellness-record-coverage-observed-days")
    }

    private var dayLimit: some View {
        Text("of 28 days")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    private func load() async {
        guard scenePhase == .active, !isLoading else { return }
        let id = UUID()
        coverageLoadID = id
        isLoading = true
        do {
            let loaded = try await loadCoverage()
            guard coverageLoadID == id else { return }
            isLoading = false
            guard !Task.isCancelled else { return }
            coverage = loaded
            loadFailed = false
        } catch {
            guard coverageLoadID == id else { return }
            isLoading = false
            guard !Task.isCancelled else { return }
            loadFailed = coverage == nil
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
                } else {
                    Text("Not included in this estimate").foregroundStyle(.secondary)
                    if let available {
                        Text("\(available.count) days available").foregroundStyle(.secondary)
                    }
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
        guard resuming || !isSuspended else { return }
        let id = UUID()
        refreshID = id
        result = nil
        let latest = await load()
        guard refreshID == id else { return }
        if resuming { isSuspended = false }
        guard !Task.isCancelled else { return }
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
    @ScaledMetric(relativeTo: .caption) private var minimumInputWidth = 112.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
            if let result {
                BodyAgeObservationWindow(result: result)
                if placement == .entry && !dynamicTypeSize.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        LazyVGrid(columns: [
                            GridItem(.flexible(minimum: minimumInputWidth), alignment: .topLeading),
                            GridItem(.flexible(minimum: minimumInputWidth), alignment: .topLeading)
                        ], alignment: .leading) {
                            inputs(result)
                        }
                        .frame(minWidth: 2 * minimumInputWidth + DS.Spacing.md)
                        stackedInputs(result)
                    }
                } else {
                    stackedInputs(result)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stackedInputs(_ result: WellnessBodyAgeExperiment) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) { inputs(result) }
    }

    private func inputs(_ result: WellnessBodyAgeExperiment) -> some View {
        ForEach(WellnessBodyAgeExperiment.Metric.allCases, id: \.self) { metric in
            BodyAgeInputRow(result: result, metric: metric, compact: placement == .entry)
        }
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
    let metric: WellnessRecordCoverage.Metric
    @Binding var coverage: WellnessRecordCoverage?
    let unavailable: Bool

    var body: some View {
        Group {
            if let coverage {
                records(history: coverage[metric], window: coverage.window)
            } else if unavailable {
                Text("Could not load")
            } else {
                ProgressView()
            }
        }
        .accessibilityIdentifier("wellness-record-coverage-detail")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Record Details")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func records(history: WellnessRecordCoverage.History, window: WellnessRecordCoverage.Window) -> some View {
        let readings = history.readings
        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(metric.title).font(DS.Typography.sectionTitle)
                    Text(verbatim: window.displayRange).font(.subheadline).foregroundStyle(.secondary)
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        if readings.isEmpty {
                            Text(history.summary)
                        } else {
                            ForEach(readings, id: \.day) { reading in
                                if reading.day != readings.first?.day { Divider().accessibilityHidden(true) }
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(reading.day, format: .dateTime.year().month(.abbreviated).day())
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .accessibilityIdentifier("wellness-record-coverage-record-date")
                                    Text(verbatim: metric.formatted(reading.value))
                                        .font(.headline)
                                    if reading.sources.isEmpty {
                                        Text("Read from Apple Health")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        if metric == .rhr {
                                            Text(reading.measuredAt, format: .dateTime.hour().minute())
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(ListFormatter.localizedString(byJoining: reading.sources))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .accessibilityIdentifier("wellness-record-coverage-record-source")
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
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

    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep: VitalSourceMetric.sleep.formatted(value)
        case .rhr: VitalSourceMetric.rhr.formatted(value)
        case .steps: value.formatted(.number.precision(.fractionLength(0)))
        case .vo2max: String(localized: "\(value.formatted(.number.precision(.fractionLength(1)))) mL/kg/min")
        }
    }
}
