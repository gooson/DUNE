import SwiftUI

/// Data model for generating a shareable workout summary card
struct WorkoutShareData: Sendable {
    let exerciseName: String
    let date: Date
    let sets: [SetInfo]
    let duration: TimeInterval
    let estimatedCalories: Double?
    let personalBest: String?
    let exerciseIcon: String

    struct SetInfo: Sendable {
        let setNumber: Int
        let weight: Double?
        let reps: Int?
        let duration: TimeInterval?
        let distance: Double?
        let setType: SetType
    }
}

/// Shareable workout summary card rendered as a SwiftUI View.
/// Used with ShareLink via ImageRenderer to produce a sharable image.
struct WorkoutShareCard: View {
    let data: WorkoutShareData
    let weightUnit: WeightUnit
    var showsDate = true
    var socialStyle: SocialShareCardStyle? = nil
    var minimumHeight: CGFloat = 0

    private var primaryInk: Color { socialStyle?.ink ?? .white }
    private var secondaryInk: Color { socialStyle?.ink.opacity(0.70) ?? .white.opacity(0.7) }
    private var quietInk: Color { socialStyle?.ink.opacity(0.58) ?? .white.opacity(0.5) }
    private var accentInk: Color { socialStyle?.accent ?? ShareCardPalette.accent }

    private var formattedDate: String {
        data.date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    private var formattedDuration: String {
        let mins = Int(data.duration) / 60
        let secs = Int(data.duration) % 60
        if mins > 0 {
            return "\(mins)m \(secs)s"
        }
        return "\(secs)s"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            header
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, socialStyle == nil ? 16 : 34)
                .background { socialHeroArt }

            // Divider
            Rectangle()
                .fill(socialStyle?.ink.opacity(0.18) ?? .white.opacity(0.15))
                .frame(height: 1)

            if socialStyle != nil {
                footerStats.padding(.horizontal, 20).padding(.vertical, 16)
            }
            // Sets summary
            setsSection
                .padding(.horizontal, 20)
                .padding(.vertical, 16)

            // Divider
            Rectangle()
                .fill(socialStyle?.ink.opacity(0.18) ?? .white.opacity(0.15))
                .frame(height: 1)

            // Footer stats
            if socialStyle == nil {
                footerStats.padding(.horizontal, 20).padding(.vertical, 16)
            } else {
                Spacer(minLength: 0)
            }

            // Branding
            branding
                .padding(.bottom, 16)
        }
        .frame(width: 360)
        .frame(minHeight: minimumHeight)
        .background {
            if let socialStyle { socialStyle.background } else { ShareCardPalette.backgroundGradient }
        }
        .clipShape(RoundedRectangle(cornerRadius: socialStyle == nil ? 20 : 0))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(socialStyle == nil ? .white.opacity(0.1) : .clear, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var socialHeroArt: some View {
        if let socialStyle,
           let poster = ArtistThemeEdition.forTheme(socialStyle.theme)?.artwork(for: .train, scheme: socialStyle.scheme).poster {
            Image(uiImage: poster)
                .resizable()
                .scaledToFill()
                .frame(width: 360, height: 130)
                .clipped()
                .overlay {
                    LinearGradient(colors: [socialStyle.backgroundColor.opacity(0.90),
                                            socialStyle.backgroundColor.opacity(0.45)],
                                   startPoint: .leading, endPoint: .trailing)
                }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let socialStyle { socialStyle.brand }
        HStack(spacing: 12) {
            Image(systemName: data.exerciseIcon)
                .font(.title2)
                .foregroundStyle(accentInk)

            VStack(alignment: .leading, spacing: 4) {
                Text(data.exerciseName)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(primaryInk)
                if showsDate {
                    Text(formattedDate)
                        .font(.caption)
                        .foregroundStyle(secondaryInk)
                }
            }

            Spacer()

            if let pb = data.personalBest {
                VStack(spacing: 2) {
                    Image(systemName: "trophy.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text(pb)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                    Text("PR")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.orange.opacity(0.7))
                }
            }
        }
        }
    }

    // MARK: - Sets

    private var setsSection: some View {
        VStack(spacing: 8) {
            // Column header
            HStack {
                Text("SET")
                    .frame(width: 30, alignment: .leading)
                Text("TYPE")
                    .frame(width: 50, alignment: .leading)
                Spacer()
                Text("DETAILS")
                    .frame(alignment: .trailing)
            }
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(quietInk)

            ForEach(Array(data.sets.prefix(8).enumerated()), id: \.offset) { index, set in
                setRow(set, index: index)
            }

            if data.sets.count > 8 {
                Text("+\((data.sets.count - 8).formattedWithSeparator) more sets")
                    .font(.caption2)
                    .foregroundStyle(quietInk)
            }
        }
    }

    private func setRow(_ set: WorkoutShareData.SetInfo, index: Int) -> some View {
        HStack {
            Text("\(set.setNumber)")
                .frame(width: 30, alignment: .leading)
                .foregroundStyle(secondaryInk)

            Text(set.setType.shortLabel)
                .font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(setTypeColor(set.setType).opacity(0.2), in: Capsule())
                .foregroundStyle(socialStyle?.ink ?? setTypeColor(set.setType))
                .frame(width: 50, alignment: .leading)

            Spacer()

            Text(setDetail(set))
                .foregroundStyle(primaryInk)
        }
        .font(.system(size: 13, weight: .medium, design: .monospaced))
    }

    private func setDetail(_ set: WorkoutShareData.SetInfo) -> String {
        var parts: [String] = []
        if let w = set.weight, w > 0 {
            let display = weightUnit.fromKg(w)
            parts.append("\(display.formatted(.number.precision(.fractionLength(0...1))))\(weightUnit.displayName)")
        }
        if let r = set.reps, r > 0 {
            parts.append("\(r.formattedWithSeparator) reps")
        }
        if let d = set.duration, d > 0 {
            let mins = Int(d) / 60
            let secs = Int(d) % 60
            parts.append(mins > 0 ? "\(mins)m\(secs)s" : "\(secs)s")
        }
        if let dist = set.distance, dist > 0 {
            parts.append("\(dist.formatted(.number.precision(.fractionLength(0...2))))km")
        }
        return parts.joined(separator: " x ")
    }

    private func setTypeColor(_ type: SetType) -> Color {
        switch type {
        case .warmup: .yellow
        case .working: accentInk
        case .drop: .cyan
        case .failure: .red
        }
    }

    // MARK: - Footer

    private var footerStats: some View {
        HStack(spacing: 0) {
            statItem(
                icon: "number",
                value: data.sets.count.formattedWithSeparator,
                label: "Sets"
            )

            Spacer()

            statItem(
                icon: "clock",
                value: formattedDuration,
                label: "Duration"
            )

            Spacer()

            if let cal = data.estimatedCalories, cal > 0 {
                statItem(
                    icon: "flame.fill",
                    value: Int(cal).formattedWithSeparator,
                    label: "kcal"
                )
            } else {
                statItem(
                    icon: "repeat",
                    value: totalReps.formattedWithSeparator,
                    label: "Reps"
                )
            }
        }
    }

    private var totalReps: Int {
        data.sets.compactMap(\.reps).reduce(0, +)
    }

    private func statItem(icon: String, value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(quietInk)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(primaryInk)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(quietInk)
        }
    }

    // MARK: - Branding

    private var branding: some View {
        HStack(spacing: 4) {
            Image(systemName: "heart.fill")
                .font(.system(size: 8))
                .foregroundStyle(accentInk)
            Text("DUNE")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(quietInk)
        }
    }
}

/// Share card-specific colors — standalone dark background for rendered image export.
private enum ShareCardPalette {
    static let accent = DS.Color.positive
    static let backgroundGradient = LinearGradient(
        colors: [
            Color("ShareCardGradientStart"),
            Color("ShareCardGradientEnd")
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// SetType.shortLabel is defined in ExerciseCategory+View.swift

/// Poster-only palette. Legacy standalone share cards keep their original fixed dark appearance.
@MainActor
struct SocialShareCardStyle {
    let theme: AppTheme
    let scheme: ColorScheme

    private var edition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }
    var ink: Color { edition?.ink(for: scheme) ?? (scheme == .dark ? .white : .black) }
    var accent: Color { edition?.accent(for: scheme) ?? theme.accentColor }
    private var surface: Color {
        edition?.surface(for: scheme) ?? (scheme == .dark ? Color(red: 0.11, green: 0.12, blue: 0.14)
                                                       : Color(red: 0.96, green: 0.95, blue: 0.92))
    }
    var backgroundColor: Color { surface }
    var brand: some View {
        HStack(spacing: 8) {
            Image("HeroShareAppIcon").resizable().frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(verbatim: "DUNE").font(.system(size: 14, weight: .bold)).tracking(2)
        }
        .foregroundStyle(ink)
    }

    @ViewBuilder
    func artwork(_ preset: WavePreset, height: CGFloat) -> some View {
        if let poster = edition?.artwork(for: preset, scheme: scheme).poster {
            Image(uiImage: poster).resizable().scaledToFill()
                .frame(width: 360, height: height).clipped()
                .overlay {
                    LinearGradient(colors: [surface.opacity(0.88), surface.opacity(0.18)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .mask { LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom) }
        }
    }
    var background: some View {
        ZStack(alignment: .topTrailing) {
            surface
            Circle()
                .fill(accent.opacity(scheme == .dark ? 0.16 : 0.10))
                .frame(width: 205, height: 205)
                .offset(x: 75, y: -95)
            LinearGradient(colors: [.clear, accent.opacity(0.07)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipped()
    }
}
