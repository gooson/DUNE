import SwiftUI

struct WorkoutBadgeRevealView: View {
    let awards: [WorkoutBadgeAward]
    let onClose: () -> Void
    let onViewRecords: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection = 0
    @State private var playback = 0
    @State private var showsSummary = false
    @AccessibilityFocusState private var focusedBadgeIndex: Int?

    var body: some View {
        GeometryReader { geometry in
            let contentWidth = max(0, geometry.size.width - DS.Spacing.lg * 2)
            let diameter = min(contentWidth, geometry.size.width * 0.90, geometry.size.height * 0.51, 510)
            ScrollView {
                VStack(spacing: DS.Spacing.md) {
                    header
                    if awards.indices.contains(selection) {
                        let award = awards[selection]
                        Spacer(minLength: DS.Spacing.md)
                        BadgeRevealMedal(award: award, diameter: diameter, playback: playback)
                        badgeSummary(award)
                        Spacer(minLength: DS.Spacing.md)
                    }
                    actions
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.sm)
                .frame(minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { backdrop }
        }
        .preferredColorScheme(.dark)
        .accessibilityAction(.escape, onClose)
    }

    private var header: some View {
        HStack(spacing: DS.Spacing.sm) {
            Color.clear.frame(width: 44, height: 1).accessibilityHidden(true)
            Text("New Badge Unlocked")
                .font(.headline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("notification-badge-reveal-title")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("notification-badge-reveal-close")
        }
        .frame(maxWidth: 540)
    }

    private var backdrop: some View {
        GeometryReader { geometry in
            let artworkHeight = geometry.size.height * 0.66
            ZStack(alignment: .top) {
                BadgeRevealPalette.ground
                if let poster = ArtistThemeEdition.forTheme(theme)?.poster {
                    Image(uiImage: poster)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: artworkHeight, alignment: .top)
                        .clipped()
                        .overlay {
                            LinearGradient(
                                colors: [BadgeRevealPalette.ground.opacity(0.30), .clear, BadgeRevealPalette.ground],
                                startPoint: .top, endPoint: .bottom
                            )
                        }
                } else {
                    DetailWaveBackground()
                        .environment(\.waveAnimationEnabled, false)
                        .opacity(0.40)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func badgeSummary(_ award: WorkoutBadgeAward) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Text(award.activityType.displayName)
                .foregroundStyle(BadgeRevealPalette.gold)
                .font(.subheadline.weight(.semibold))
            Text(award.displayName)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("notification-badge-reveal-name")
                .accessibilityFocused($focusedBadgeIndex, equals: selection)
            if let value = award.displayValue {
                value
                    .font(.title.bold().monospacedDigit())
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("notification-badge-reveal-value")
            }
        }
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(showsSummary || reduceMotion ? 1 : 0)
        .offset(y: showsSummary || reduceMotion ? 0 : DS.Spacing.sm)
        .task(id: playback) {
            if reduceMotion {
                showsSummary = true
            } else {
                withTransaction(Transaction(animation: nil)) { showsSummary = false }
                do {
                    try await Task.sleep(for: .milliseconds(720))
                } catch {
                    return
                }
                withAnimation(.easeOut(duration: 0.44)) { showsSummary = true }
            }
            focusedBadgeIndex = selection
        }
    }

    private var actions: some View {
        VStack(spacing: DS.Spacing.xs) {
            if awards.count > 1 {
                HStack(spacing: DS.Spacing.sm) {
                    pageButton("Previous Badge", symbol: "chevron.backward",
                               identifier: "notification-badge-reveal-previous", step: -1)
                    Text(verbatim: (selection + 1).formatted() + " / " + awards.count.formatted())
                        .font(.subheadline.monospacedDigit())
                    pageButton("Next Badge", symbol: "chevron.forward",
                               identifier: "notification-badge-reveal-next", step: 1)
                }
            }
            Button(action: onViewRecords) {
                Text("View Personal Records")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.horizontal, DS.Spacing.lg)
                    .foregroundStyle(BadgeRevealPalette.ground)
                    .background(BadgeRevealPalette.gold, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("notification-badge-reveal-records")

            if !reduceMotion {
                Button {
                    playback += 1
                } label: {
                    Label("Replay Badge Animation", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("notification-badge-reveal-replay")
            }
        }
        .frame(maxWidth: 410)
    }

    private func pageButton(
        _ label: LocalizedStringKey, symbol: String, identifier: String, step: Int
    ) -> some View {
        Button {
            selection += step
            playback += 1
        } label: {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!awards.indices.contains(selection + step))
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

private extension WorkoutBadgeAward {
    var displayName: String {
        switch kind {
        case .personalRecord(let type, _): type.localizedSubtitle
        case .milestone: String(localized: "Milestone Reached")
        }
    }

    var displayValue: Text? {
        switch kind {
        case .milestone(let milestone):
            return Text(milestone.thresholdLabel)
        case .personalRecord(let type, let value):
            guard let value, value.isFinite, value > 0,
                  let recordKind = ActivityPersonalRecord.Kind(personalRecordType: type) else { return nil }
            let formatted = recordKind.formattedValue(value)
            if let unit = recordKind.unitLabel {
                return Text(verbatim: formatted + " " + unit)
            }
            return Text(verbatim: formatted)
        }
    }
}

enum BadgeRevealPalette {
    static let ground = Color("BadgeRevealGround")
    static let gold = Color("BadgeRevealGold")
    static let enamel = Color("BadgeRevealEnamel")
    static let bronze = Color("BadgeRevealBronze")
    static let goldRamp = LinearGradient(stops: [
        .init(color: bronze, location: 0),
        .init(color: gold, location: 0.19),
        .init(color: .white.opacity(0.9), location: 0.29),
        .init(color: gold, location: 0.40),
        .init(color: bronze, location: 0.59),
        .init(color: gold, location: 0.83),
        .init(color: bronze, location: 1),
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
}

private struct BadgeRevealMedal: View {
    let award: WorkoutBadgeAward
    let diameter: CGFloat
    let playback: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    @State private var lightPassed = false

    var body: some View {
        ZStack {
            Circle()
                .fill(.radialGradient(
                    colors: [BadgeRevealPalette.gold.opacity(0.27), .clear],
                    center: .center, startRadius: diameter * 0.18, endRadius: diameter * 0.71
                ))
                .frame(width: diameter * 1.43, height: diameter * 1.43)
                .opacity(revealed || reduceMotion ? 1 : 0.15)

            if !reduceMotion {
                Circle()
                    .strokeBorder(BadgeRevealPalette.gold.opacity(lightPassed ? 0 : 0.68), lineWidth: 1)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(lightPassed ? 1.55 : 0.52)
                sparkRing
            }

            medal
                .scaleEffect(revealed || reduceMotion ? 1 : 0.16)
                .rotation3DEffect(.degrees(revealed || reduceMotion ? 0 : -78), axis: (x: 0.05, y: 1, z: 0))
                .rotationEffect(.degrees(revealed || reduceMotion ? 0 : -23))
                .offset(x: revealed || reduceMotion ? 0 : -diameter * 0.14,
                        y: revealed || reduceMotion ? 0 : diameter * 0.24)
                .opacity(revealed || reduceMotion ? 1 : 0)
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: PlaybackToken(index: playback, reduced: reduceMotion)) {
            await play()
        }
    }

    private struct PlaybackToken: Equatable {
        let index: Int
        let reduced: Bool
    }

    private var medal: some View {
        ZStack {
            WorkoutBadgeMedalArtwork(artwork: .award(award), isUnlocked: true, diameter: diameter)
            if !reduceMotion { sheen }
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(0.45), radius: 14, y: 12)
    }

    private var sheen: some View {
        LinearGradient(
            colors: [.clear, .white.opacity(0.50), .clear],
            startPoint: .leading, endPoint: .trailing
        )
        .frame(width: diameter * 0.24, height: diameter * 1.4)
        .rotationEffect(.degrees(23))
        .offset(x: diameter * (lightPassed ? 0.83 : -0.83))
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .blendMode(.screen)
    }

    private var sparkRing: some View {
        ZStack {
            ForEach(0..<16) { index in
                let angle = Double(index) * .pi / 8
                let reach = diameter * (lightPassed ? 0.53 + Double(index % 4) * 0.065 : 0.22)
                Circle()
                    .fill(BadgeRevealPalette.gold)
                    .frame(width: index.isMultiple(of: 3) ? 3 : 2)
                    .offset(x: cos(angle) * reach, y: sin(angle) * reach)
            }
        }
        .opacity(lightPassed ? 0 : 0.82)
    }

    private func play() async {
        withTransaction(Transaction(animation: nil)) {
            revealed = reduceMotion
            lightPassed = reduceMotion
        }
        guard !reduceMotion else { return }
        do {
            try await Task.sleep(for: .milliseconds(35))
            withAnimation(.spring(duration: 1.03, bounce: 0.26)) { revealed = true }
            try await Task.sleep(for: .milliseconds(485))
            withAnimation(.easeOut(duration: 0.77)) { lightPassed = true }
        } catch is CancellationError {
            return
        } catch {
            return
        }
    }
}

/// A single artwork implementation for award animations, earned/locked collections, and share images.
struct WorkoutBadgeMedalArtwork: View {
    let artwork: WorkoutMedalArtwork
    let isUnlocked: Bool
    let diameter: CGFloat
    var showsPlaque = true

    var body: some View {
        ZStack(alignment: .bottom) {
            Image(artwork.image)
                .resizable()
                .scaledToFit()
            if showsPlaque {
                plaque.padding(.bottom, diameter * 0.025)
            }
        }
        .frame(width: diameter, height: diameter)
        .saturation(isUnlocked ? 1 : 0.08)
        .opacity(isUnlocked ? 1 : 0.58)
        .shadow(color: .black.opacity(0.25), radius: diameter * 0.035, y: diameter * 0.025)
        .accessibilityHidden(true)
    }

    private var plaque: some View {
        Text(verbatim: artwork.plaque)
            .font(.system(size: diameter * 0.075, weight: .heavy, design: .serif))
            .tracking(diameter * 0.008)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(BadgeRevealPalette.gold)
            .padding(.horizontal, diameter * 0.055)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: diameter * 0.28)
            .frame(height: diameter * 0.135)
            .background {
                MedalPlaqueShape().fill(BadgeRevealPalette.goldRamp)
                MedalPlaqueShape()
                    .fill(LinearGradient(colors: [BadgeRevealPalette.enamel, BadgeRevealPalette.ground],
                                         startPoint: .top, endPoint: .bottom))
                    .padding(diameter * 0.012)
            }
    }
}

private struct MedalPlaqueShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = rect.height * 0.35
        return Path { path in
            path.move(to: CGPoint(x: cut, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: rect.midY))
            path.closeSubpath()
        }
    }
}

#Preview {
    WorkoutBadgeRevealView(awards: [
        .init(activityType: .running, kind: .personalRecord(.fastestPace, value: 282)),
    ], onClose: {}, onViewRecords: {})
    .environment(\.appTheme, .crimsonWake)
}
