import SwiftUI
import UIKit

/// The same fixed canvas is used for the preview and the exported PNG.
struct HeroSharePoster: View {
    let snapshot: HeroShareSnapshot
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsDate: Bool
    let qrCode: UIImage?
    var showsEventTimes = false
    var showsNames = false
    var showsSources = false

    private var edition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }
    private var ground: Color { edition?.ground(for: scheme) ?? DesertPalette.surface }
    private var ink: Color { edition?.ink(for: scheme) ?? DesertPalette.ink }
    private var accent: Color { edition?.accent(for: scheme) ?? theme.accentColor }
    private var chartInk: Color {
        switch snapshot.metric {
        case .recovery, .tonightSleep: theme.metricSleep
        default: accent
        }
    }

    private var isStory: Bool { format == .story }
    private var size: CGSize { format.size }
    private var panelTop: CGFloat { isStory ? 333 : 205 }
    private var panelHeight: CGFloat { isStory ? 225 : 172 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ground
            artwork
            LinearGradient(stops: [.init(color: ground.opacity(0.91), location: 0),
                                   .init(color: ground.opacity(0.76), location: 0.43),
                                   .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .mask {
                    LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                }
                .frame(height: panelTop + 20)

            SharePosterBrand()
                .position(x: 96, y: isStory ? 102 : 37)

            heroValue
                .frame(width: 306, height: isStory ? 188 : 130, alignment: .topLeading)
                .position(x: 180, y: isStory ? 218 : 121)

            evidencePanel
                .frame(width: 306, height: panelHeight)
                .position(x: 180, y: panelTop + panelHeight / 2)

            footer
                .position(x: 180, y: isStory ? 592 : 420)
        }
        .foregroundStyle(ink)
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.colorScheme, scheme)
        .accessibilityElement(children: .combine)
    }

    private var heroValue: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.metric.title)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            if snapshot.metric == .energy { battery }
            else if snapshot.metric == .timeline { clockDial }
            else if snapshot.metric == .recovery {
                HStack(spacing: 12) {
                    primaryValue
                    if let debt = snapshot.recoveryDebtMinutes { debtRing(debt).frame(width: 70, height: 70) }
                }
            } else if snapshot.metric == .tonightSleep {
                HStack(spacing: 12) {
                    primaryValue
                    Image(systemName: "moon.stars.fill").font(.system(size: 47)).foregroundStyle(chartInk)
                }
            } else if snapshot.metric == .workoutLoad {
                HStack(spacing: 12) {
                    Image(systemName: "waveform.path").font(.system(size: 26)).foregroundStyle(chartInk)
                    primaryValue
                }
            } else if snapshot.metric == .bodyAge {
                HStack(spacing: 10) {
                    primaryValue
                    Text("Beta").font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(ink.opacity(0.12), in: Capsule())
                }
            }
            else if [.condition, .readiness, .wellness, .habits].contains(snapshot.metric) {
                HStack(spacing: 14) { scoreRing.frame(width: 105, height: 105); statusText }
            } else {
            primaryValue
            statusText
            if snapshot.metric == .insight, showsEventTimes, let cutoff = snapshot.referenceTime {
                Text("Through \(cutoff.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 10, weight: .medium))
            }
            }
            if [.recovery, .tonightSleep, .workoutLoad, .bodyAge].contains(snapshot.metric) { statusText }
            if snapshot.metric == .insight {
                if showsNames, let name = snapshot.privateName {
                    Text(verbatim: name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
                if showsSources, let source = snapshot.source {
                    Text(verbatim: source).font(.system(size: 10)).lineLimit(1)
                }
            }
        }
    }

    private var primaryValue: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(snapshot.displayValue ?? snapshot.value.formatted())
                    .font(.system(size: snapshot.displayValue == nil ? 67 : 54, weight: .bold, design: .rounded))
                    .tracking(-2.5)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                if let total = snapshot.total {
                    Text(verbatim: "/ " + total.formatted())
                        .font(.system(size: 20, weight: .semibold))
                } else if let unit = snapshot.unit {
                    Text(verbatim: unit)
                        .font(.system(size: 22, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                } else if snapshot.metric == .energy {
                    Text(verbatim: "%")
                        .font(.system(size: 25, weight: .semibold))
                }
            }
    }

    @ViewBuilder private var statusText: some View {
            if let status = snapshot.status {
                Text(verbatim: status)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
            } else if snapshot.metric == .energy {
                Text("Estimate").font(.system(size: 13, weight: .semibold))
            } else if snapshot.isCalibrating {
                Text("Calibrating").font(.system(size: 13, weight: .semibold))
            } else if snapshot.metric == .habits {
                Text("completed").font(.system(size: 13, weight: .semibold))
            }
    }

    private var scoreRing: some View {
        let progress = snapshot.total.map { Double(snapshot.value) / Double(max($0, 1)) } ?? 0
        return ZStack {
            Circle().stroke(ink.opacity(0.14), lineWidth: 9)
            Circle().trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(chartInk, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(snapshot.value.formatted()).font(.system(size: 37, weight: .bold, design: .rounded))
                if let total = snapshot.total { Text(verbatim: "/ \(total)").font(.system(size: 11)) }
            }
        }.padding(6)
    }

    private func debtRing(_ minutes: Double) -> some View {
        ZStack {
            Circle().stroke(ink.opacity(0.15), lineWidth: 6)
            Circle().stroke(chartInk, lineWidth: 4)
            VStack(spacing: 1) {
                Image(systemName: "moon.zzz.fill").font(.system(size: 17)).foregroundStyle(chartInk)
                Text(verbatim: minutes.hoursMinutesFormatted).font(.system(size: 8, weight: .bold))
            }
        }.padding(4)
    }

    private var battery: some View {
        HStack(spacing: 4) {
            Text(snapshot.value.formatted(.percent.scale(1)))
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
            GeometryReader { geometry in
                let fraction = CGFloat(min(max(snapshot.value, 0), 100)) / 100
                RoundedRectangle(cornerRadius: 10).strokeBorder(chartInk, lineWidth: 2)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 7).fill(chartInk.opacity(0.8))
                            .frame(width: max(0, (geometry.size.width - 8) * fraction), height: geometry.size.height - 8)
                            .padding(4)
                    }
                Capsule().fill(chartInk).frame(width: 5, height: 18).offset(x: geometry.size.width + 3, y: 16)
            }.frame(width: 105, height: 50)
        }
    }

    private var clockDial: some View {
        let events: [HeroShareSnapshot.TimelineEvent] = {
            if case .timeline(let events) = snapshot.evidence { return events.filter { !$0.isPlanned } }
            return []
        }()
        return HStack(spacing: 18) {
            ZStack {
                Circle().strokeBorder(ink.opacity(0.4), lineWidth: 1)
                if showsEventTimes {
                    ForEach(0..<96, id: \.self) { tick in
                        Capsule().fill(ink.opacity(tick.isMultiple(of: 4) ? 0.8 : 0.35))
                            .frame(width: 1, height: tick.isMultiple(of: 4) ? 6 : 3)
                            .offset(y: -50).rotationEffect(.degrees(Double(tick) * 3.75))
                    }
                    ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                        if let time = event.time {
                            let start = clockFraction(time)
                            let duration = event.end.map { max(0, $0.timeIntervalSince(time)) } ?? 0
                            let end = min(1, start + duration / 86_400)
                            Circle().trim(from: start, to: max(min(1, start + 0.006), end))
                                .stroke(eventColor(event, index: index), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90)).padding(10)
                        }
                    }
                    if let time = snapshot.referenceTime {
                        Capsule().fill(accent).frame(width: 3, height: 11)
                            .offset(y: -47).rotationEffect(.degrees(clockFraction(time) * 360))
                        Text(time, format: .dateTime.hour().minute())
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                    }
                    ForEach([0, 6, 12, 18], id: \.self) { hour in
                        let angle = Double(hour) * .pi / 12 - .pi / 2
                        Text(verbatim: String(format: "%02d", hour)).font(.system(size: 9, weight: .medium))
                            .offset(x: 34 * cos(angle), y: 34 * sin(angle))
                    }
                } else {
                    ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                        let count = max(events.count, 1)
                        let start = Double(index) / Double(count)
                        let end = Double(index + 1) / Double(count)
                        Circle().trim(from: start + 0.006, to: end - 0.006)
                            .stroke(eventColor(event, index: index), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90)).padding(7)
                    }
                    Text(snapshot.value.formatted()).font(.system(size: 29, weight: .bold, design: .rounded))
                }
            }.frame(width: 112, height: 112)
            VStack(alignment: .leading, spacing: 5) {
                Text(snapshot.value.formatted()).font(.system(size: 32, weight: .bold, design: .rounded))
                Text("Records").font(.system(size: 13, weight: .medium))
                if events.count == snapshot.value {
                    let sleepCount = events.filter { $0.symbol == "bed.double.fill" }.count
                    let workouts = events.filter { $0.symbol == "figure.run" }.count
                    if sleepCount > 0 {
                        Text(verbatim: "\(String(localized: "Sleep"))  \(sleepCount.formatted())")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    if workouts > 0 {
                        Text(verbatim: "\(String(localized: "Workouts"))  \(workouts.formatted())")
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
            }
        }
    }

    private func clockFraction(_ date: Date) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) / 1440
    }

    private func eventColor(_ event: HeroShareSnapshot.TimelineEvent, index: Int) -> Color {
        event.symbol == "bed.double.fill" ? theme.metricSleep : (index.isMultiple(of: 2) ? chartInk : theme.metricActivity)
    }

    @ViewBuilder
    private var artwork: some View {
        if let asset = snapshot.insightLandscapeAsset {
            Image(asset).resizable().scaledToFill()
                .frame(width: size.width, height: isStory ? 300 : 200).clipped()
                .mask { LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom) }
        } else if let image = edition?.artwork(for: snapshot.metric.preset, scheme: scheme).poster {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: isStory ? 385 : 278)
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: isStory ? .clear : .black, location: 0),
                                           .init(color: .black, location: 0.16),
                                           .init(color: .black, location: 0.62),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .offset(y: isStory ? 50 : 0)
        }
    }

    private var evidencePanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(ink.opacity(0.16)).frame(height: 1)
            evidence
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .font(.system(size: 12, weight: .medium))
    }

    @ViewBuilder
    private var evidence: some View {
        switch snapshot.evidence {
        case .trend(let points):
            VStack(alignment: .leading, spacing: 6) {
                if snapshot.metric == .energy { Text("Based on sleep, time awake, and workouts") }
                else { Text("Recent Condition Scores") }
                trend(points)
                    .frame(height: 105)
            }
        case .components(let components):
            VStack(alignment: .leading, spacing: 10) {
                Text("Component Scores").font(.system(size: 13, weight: .semibold))
                ForEach(components, id: \.self) { component in
                    let score = snapshot.componentScores.first { $0.component == component }?.score
                    HStack(spacing: 8) {
                        Text(component.title).frame(width: 82, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
                        if let score {
                            if (0...100).contains(score) { meter(progress: Double(score) / 100) }
                            else { Spacer(minLength: 0) }
                            Text(score.formatted()).frame(width: 25, alignment: .trailing)
                        }
                    }
                }
            }
        case .habits:
            if let total = snapshot.total, total > 10 {
                meter(progress: Double(snapshot.value) / Double(total))
            } else if let total = snapshot.total {
                HStack(spacing: 5) {
                    ForEach(0..<total, id: \.self) { index in
                        Image(systemName: index < snapshot.value ? "checkmark" : "circle")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(index < snapshot.value ? ground : ink.opacity(0.36))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(index < snapshot.value ? chartInk : ink.opacity(0.1),
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        case .facts(let facts):
            if snapshot.metric == .insight {
                insightEvidence(fallback: facts)
            } else {
            VStack(alignment: .leading, spacing: 12) {
                if let count = snapshot.bodyAgeCoverageCount, snapshot.metric == .bodyAge {
                    HStack(spacing: 3) {
                        ForEach(0..<WellnessBodyAgeExperiment.dayCount, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(index < count ? chartInk : ink.opacity(0.13))
                                .frame(height: 22)
                        }
                    }
                }
                ForEach(Array(facts.prefix(isStory ? 4 : 3).enumerated()), id: \.offset) { _, fact in
                    HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let symbol = fact.symbol {
                            Image(systemName: symbol).foregroundStyle(chartInk)
                        }
                        Text(verbatim: fact.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(ink.opacity(0.78))
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        Text(verbatim: fact.value)
                            .font(.system(size: 13, weight: .semibold))
                            .minimumScaleFactor(0.65)
                            .lineLimit(2)
                    }
                    }
                }
            }
            }
        case .timeline(let events):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(events.prefix(6).enumerated()), id: \.offset) { _, event in
                    HStack(spacing: 8) {
                        Image(systemName: event.symbol).foregroundStyle(chartInk).frame(width: 17)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: showsNames ? (event.privateName ?? event.title) : event.title)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            if showsSources, let source = event.source {
                                Text(verbatim: source).font(.system(size: 9)).foregroundStyle(ink.opacity(0.65))
                            }
                        }
                        Spacer(minLength: 0)
                        if let duration = event.durationSeconds {
                            Text(verbatim: (duration / 60).hoursMinutesFormatted)
                        } else if let status = event.status {
                            Text(verbatim: status).lineLimit(1)
                        }
                        if showsEventTimes, let time = event.time {
                            Text(time, format: .dateTime.hour().minute())
                        }
                    }.font(.system(size: 11, weight: .medium))
                }
            }
        case .bars(let minutes):
            VStack(alignment: .leading, spacing: 5) {
                Text("Sleep History (hours)")
                if let debt = snapshot.recoveryDebtMinutes {
                    Text(debt.hoursMinutesFormatted).font(.system(size: 23, weight: .bold, design: .rounded))
                }
                bars(minutes)
            }
        case .range(let lower, let upper, let maximum, let value):
            VStack(alignment: .leading, spacing: 8) {
                rangeMeter(lower: lower, upper: upper, maximum: maximum, value: value)
                HStack {
                    Text(verbatim: "0")
                    Spacer()
                    Text(verbatim: "\(WorkoutLoadDisplay.points(lower))–\(WorkoutLoadDisplay.points(upper))")
                    Spacer()
                    Text(verbatim: WorkoutLoadDisplay.points(maximum))
                }
                .font(.system(size: 10, weight: .medium))
            }
        case .meter(let value):
            VStack(alignment: .leading, spacing: 8) {
                Text("Predicted score")
                meter(progress: Double(value) / 100)
                HStack { Text(verbatim: "0"); Spacer(); Text(verbatim: "100") }
                    .font(.system(size: 10, weight: .medium))
            }
        case .none:
            Spacer(minLength: 0)
        }
    }

    private func meter(progress: Double) -> some View {
        GeometryReader { geometry in
            let fraction = CGFloat(progress.isFinite ? min(max(progress, 0), 1) : 0)
            Capsule().fill(ink.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule().fill(chartInk).frame(width: geometry.size.width * fraction)
                }
        }
        .frame(height: 9)
    }

    private func insightEvidence(fallback: [HeroShareSnapshot.Fact]) -> some View {
        let workouts = snapshot.insightWorkouts
        let rowLimit = isStory ? 6 : (showsSources ? 4 : 5)
        let visible = Array(workouts.prefix(rowLimit))
        let workoutCount = snapshot.insightWorkoutCount ?? workouts.count
        let durations = workouts.compactMap { $0.durationSeconds }.filter { $0.isFinite && $0 > 0 }
        let durationTotal = durations.reduce(0, +)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                ForEach(Array((snapshot.insightFacts.isEmpty ? fallback : snapshot.insightFacts).prefix(3).enumerated()), id: \.offset) { _, fact in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: fact.title).font(.system(size: 10)).lineLimit(1)
                        Text(verbatim: fact.value).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if durationTotal > 0 {
                HStack {
                    Text("Workout Time").font(.system(size: 11, weight: .semibold))
                    Spacer()
                    if visible.count < workoutCount {
                        Text(verbatim: "\(visible.count.formatted()) / \(workoutCount.formatted())")
                            .font(.system(size: 10, weight: .medium))
                    }
                }
                GeometryReader { geometry in
                    HStack(spacing: 2) {
                        ForEach(Array(durations.enumerated()), id: \.offset) { index, duration in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(chartInk.opacity(index.isMultiple(of: 2) ? 0.9 : 0.55))
                                .frame(width: max(1, (geometry.size.width - CGFloat(durations.count - 1) * 2)
                                            * CGFloat(duration / durationTotal)))
                        }
                    }
                }.frame(height: 10)
            }
            ForEach(Array(visible.enumerated()), id: \.offset) { _, workout in
                HStack(spacing: 7) {
                    Image(systemName: workout.symbol).foregroundStyle(chartInk).frame(width: 17)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: showsNames ? (workout.privateName ?? workout.title) : workout.title)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        if showsSources, let source = workout.source {
                            Text(verbatim: source).font(.system(size: 8)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if let duration = workout.durationSeconds {
                        Text(verbatim: (duration / 60).hoursMinutesFormatted)
                    }
                    if showsEventTimes, let time = workout.time {
                        Text(time, format: .dateTime.hour().minute())
                    }
                }.font(.system(size: 10, weight: .medium))
            }
        }
    }

    private func rangeMeter(lower: Double, upper: Double, maximum: Double, value: Double) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let scale = maximum.isFinite && maximum > 0 ? maximum : 1
            let start = CGFloat(min(max(lower / scale, 0), 1)) * width
            let end = CGFloat(min(max(upper / scale, 0), 1)) * width
            let position = CGFloat(min(max(value / scale, 0), 1)) * width
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.15)).frame(height: 8)
                RoundedRectangle(cornerRadius: 3).fill(chartInk.opacity(0.30))
                    .frame(width: max(end - start, 1), height: 24).offset(x: start)
                Capsule().fill(chartInk).frame(width: position, height: 8)
                Circle().fill(chartInk)
                    .overlay { Circle().strokeBorder(ground, lineWidth: 2) }
                    .frame(width: 13, height: 13).offset(x: min(max(position - 6.5, 0), max(width - 13, 0)))
            }
        }
        .frame(height: 24)
    }

    private func bars(_ values: [Int?]) -> some View {
        let maximum = max(values.compactMap { $0 }.max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                RoundedRectangle(cornerRadius: 3)
                    .fill(value == nil ? .clear : chartInk.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .frame(height: CGFloat(max(value ?? 0, 0)) / CGFloat(maximum) * 52)
            }
        }
        .frame(height: 54, alignment: .bottom)
    }

    private func trend(_ points: [HeroShareSnapshot.Point]) -> some View {
        Canvas { context, canvas in
            let inset: CGFloat = 5
            let chart = CGRect(x: inset, y: inset, width: max(0, canvas.width - inset * 2), height: max(0, canvas.height - inset * 2))
            var path = Path()
            var previousSegment: Int?
            for point in points where point.position.isFinite {
                let location = CGPoint(
                    x: chart.minX + chart.width * CGFloat(min(max(point.position, 0), 1)),
                    y: chart.maxY - chart.height * CGFloat(min(max(point.value, 0), 100)) / 100
                )
                if previousSegment == point.segment { path.addLine(to: location) }
                else { path.move(to: location) }
                previousSegment = point.segment
                context.fill(Path(ellipseIn: CGRect(x: location.x - 2.5, y: location.y - 2.5, width: 5, height: 5)), with: .color(chartInk))
            }
            context.stroke(path, with: .color(chartInk), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle().fill(ink.opacity(0.16)).frame(height: 1)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let note = snapshot.footerNote {
                        Text(verbatim: note).font(.system(size: 12, weight: .medium)).lineLimit(2)
                    } else {
                        Text("DUNE on the App Store").font(.system(size: 11, weight: .medium))
                    }
                    if snapshot.isPartial { Text("Partial records").font(.system(size: 10)) }
                    if snapshot.isExample { Text("Example Estimate").font(.system(size: 10)) }
                    if showsDate {
                        Text(snapshot.date, format: .dateTime.year().month(.abbreviated).day())
                            .font(.system(size: 11))
                    }
                }
                .foregroundStyle(ink)
                Spacer(minLength: 0)
                if let qrCode {
                    Image(uiImage: qrCode)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 164.0 / 3, height: 164.0 / 3)
                }
            }
        }
        .frame(width: 306)
    }
}

struct SharePosterBrand: View {
    var body: some View {
        HStack(spacing: 8) {
            Image("HeroShareAppIcon")
                .resizable()
                .frame(width: 19, height: 19)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(verbatim: "DUNE")
                .font(.system(size: 13, weight: .semibold))
                .tracking(1.2)
        }
        .frame(width: 140, alignment: .leading)
    }
}
