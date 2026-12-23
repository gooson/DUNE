import SwiftUI
import UIKit

/// Both layouts use the same frozen time domain, marks and selected theme.
struct PeriodSharePoster: View {
    let snapshot: PeriodShareSnapshot
    let layout: PeriodShareLayout
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsSources: Bool
    let qrCode: UIImage?

    private var edition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }
    private var ground: Color { edition?.ground(for: scheme) ?? DesertPalette.surface }
    private var ink: Color { edition?.ink(for: scheme) ?? DesertPalette.ink }
    private var accent: Color { edition?.accent(for: scheme) ?? theme.accentColor }
    private var story: Bool { format == .story }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ground
            if let image = edition?.artwork(for: snapshot.preset, scheme: scheme).poster {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: 260, height: story ? 212 : 157)
                    .clipped()
                    .mask {
                        LinearGradient(colors: [.clear, .black.opacity(0.65), .black],
                                       startPoint: .leading, endPoint: .trailing)
                    }
                    .mask {
                        LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                    }
                    .padding(.top, story ? 48 : 0)
            }
            VStack(alignment: .leading, spacing: 0) {
                header
                legend
                PeriodShareChart(snapshot: snapshot, colors: colors, ink: ink, ground: ground)
                    .padding(.vertical, 8)
                if layout == .complete { summary }
                footer
            }
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 22)
            .padding(.top, story ? 64 : 16)
            .padding(.bottom, story ? 44 : 0)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            SharePosterBrand()
                .padding(.bottom, story ? 22 : 10)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: snapshot.title).font(.system(size: 18, weight: .bold))
                if !snapshot.primaryLabel.isEmpty && snapshot.primaryLabel != snapshot.title {
                    Text(verbatim: snapshot.primaryLabel).font(.system(size: 12, weight: .semibold))
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: snapshot.primaryValue)
                    .font(.system(size: story ? 54 : 48, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.46)
                if !snapshot.unit.isEmpty {
                    Text(verbatim: snapshot.unit)
                        .font(.system(size: 16, weight: .semibold))
                        .layoutPriority(1)
                }
            }
            Text(verbatim: snapshot.rangeLabel).font(.system(size: 13, weight: .medium))
        }
        .frame(maxWidth: 265, alignment: .leading)
        .padding(.bottom, story ? 26 : 13)
    }

    private var colors: [Color] {
        snapshot.series.enumerated().map { index, series in
            if series.isOverlay { return index > 1 ? ink : accent }
            if snapshot.seriesAreSources || series.kind == .stackedBar {
                let palette = [accent, theme.metricSleep, theme.metricActivity, theme.metricHeartRate, theme.metricBody, ink]
                return palette[index % palette.count]
            }
            switch series.category {
            case .steps: return theme.metricSteps
            case .hrv: return theme.metricHRV
            case .rhr: return theme.metricRHR
            case .heartRate: return theme.metricHeartRate
            case .sleep, .breathingDisturbances: return theme.metricSleep
            case .exercise: return theme.metricActivity
            case .weight, .bmi, .bodyFat, .leanBodyMass: return theme.metricBody
            default: return [accent, theme.metricSleep, theme.metricActivity][index % 3]
            }
        }
    }

    private var legend: some View {
        let palette = colors
        let indices = snapshot.series.indices.filter { index in
            let series = snapshot.series[index]
            return (!snapshot.seriesAreSources || (showsSources && snapshot.series.count > 1))
                && (series.isOverlay || (series.label != snapshot.title && series.label != snapshot.basis))
        }
        return Group {
            if indices.count > 3 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: snapshot.basis).foregroundStyle(ink.opacity(0.8))
                    ForEach(Array(stride(from: 0, to: indices.count, by: 3)), id: \.self) { start in
                        HStack(spacing: 6) {
                            ForEach(indices[start..<min(start + 3, indices.count)], id: \.self) { index in
                                legendItem(index, color: palette[index])
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Text(verbatim: snapshot.basis).foregroundStyle(ink.opacity(0.8))
                    Spacer(minLength: 0)
                    ForEach(indices, id: \.self) { index in
                        legendItem(index, color: palette[index])
                    }
                }
            }
        }
        .font(.system(size: 11, weight: .semibold))
    }

    private func legendItem(_ index: Int, color: Color) -> some View {
        HStack(spacing: 3) {
            Capsule().fill(color).frame(width: 10, height: 3)
            Text(verbatim: snapshot.series[index].label)
        }
    }

    private var rule: some View { Rectangle().fill(ink.opacity(0.18)).frame(height: 1) }

    @ViewBuilder
    private var summary: some View {
        if !snapshot.facts.isEmpty || snapshot.comparison != nil {
            rule
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(stride(from: 0, to: snapshot.facts.count, by: 3)), id: \.self) { start in
                    HStack(spacing: 9) {
                        ForEach(start..<min(start + 3, snapshot.facts.count), id: \.self) { index in
                            if index > start { Rectangle().fill(ink.opacity(0.18)).frame(width: 1, height: 30) }
                            let fact = snapshot.facts[index]
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: fact.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(ink.opacity(0.8))
                                Text(verbatim: fact.value)
                                    .font(.system(size: 20, weight: .semibold))
                                    .monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                if let comparison = snapshot.comparison {
                    Text(verbatim: comparison)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(accent.opacity(0.13), in: Capsule())
                }
            }
            .padding(.vertical, story ? 16 : 9)
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            rule
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: showsSources ? (snapshot.source ?? snapshot.title) : snapshot.title)
                        .font(.system(size: 12, weight: .medium))
                    if let notice = snapshot.notice {
                        Text(verbatim: notice)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if let qrCode {
                    Image(uiImage: qrCode).interpolation(.none).resizable()
                        .frame(width: 164.0 / 3, height: 164.0 / 3)
                }
            }
            .frame(height: 68)
        }
    }
}
