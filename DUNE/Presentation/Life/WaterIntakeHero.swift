import SwiftUI

struct WaterIntakeHero: View {
    let summary: IntakeSummary
    let goal: Int?
    let isToday: Bool
    let addWater: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double? { summary.waterProgress(goal: goal) }

    var body: some View {
        VStack(spacing: DS.Spacing.md) {
            let heroLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
            heroLayout {
                values
                    .frame(maxWidth: .infinity, alignment: .leading)
                WaterGlass(progress: progress, hasWater: summary.water != nil)
                    .accessibilityHidden(true)
                    .animation(reduceMotion ? nil : DS.Animation.standard, value: progress)
            }
            .padding(DS.Spacing.xl)
            .frame(maxWidth: .infinity, minHeight: 156, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: DS.Radius.xxl)
                    .fill(.thinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.Radius.xxl)
                            .fill(Self.wash)
                            .strokeBorder(DS.Color.activityWater.opacity(DS.Opacity.strong))
                    }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("life-intake-water")

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                ForEach(IntakeKind.water.presets, id: \.self) { amount in
                    preset(amount, primary: amount == IntakeKind.water.presets.first)
                }
            }
        }
    }

    private var values: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(isToday ? String(localized: "Water today") : String(localized: "Drinking water"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.Color.waterAction)
            if let water = summary.water {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                    Text(water.formatted())
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text("mL")
                        .font(.headline)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(water.formatted()) mL"))
            } else {
                Text("No water recorded")
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let goal {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Goal: \(goal.formatted()) mL")
                    if let progress {
                        Text(progress, format: .percent.precision(.fractionLength(0)).rounded(rule: .toNearestOrAwayFromZero))
                            .fontWeight(.bold)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(DS.Color.waterAction)
            }
        }
    }

    private func preset(_ amount: Int, primary: Bool) -> some View {
        let ink = colorScheme == .dark ? DS.Color.onBrightAction : Color.white
        return Button {
            addWater(amount)
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "plus")
                Text(verbatim: "\(amount.formatted()) mL")
                    .monospacedDigit()
            }
            .font(.headline)
            .foregroundStyle(primary ? ink : DS.Color.waterAction)
            .padding(.vertical, DS.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(primary ? DS.Color.waterAction : DS.Color.activityWater.opacity(DS.Opacity.overlay),
                        in: RoundedRectangle(cornerRadius: DS.Radius.lg))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isToday
            ? Text("Log \(amount, specifier: "%lld") mL of water now")
            : Text("Choose time for \(amount, specifier: "%lld") mL of water"))
        .accessibilityIdentifier("life-intake-water-\(amount)")
    }

    private static let wash = LinearGradient(
        colors: [DS.Color.activityWater.opacity(0.14), DS.Color.weatherRain.opacity(0.12),
                 DS.Color.activityWater.opacity(0.42)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

private struct WaterGlass: View {
    let progress: Double?
    let hasWater: Bool

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        ZStack {
            outline.fill(DS.Color.waterAction.opacity(DS.Opacity.light))
            if let progress {
                GeometryReader { geometry in
                    let height = geometry.size.height * min(progress, 1)
                    Rectangle()
                        .fill(Self.water)
                        .frame(height: height)
                        .overlay(alignment: .top) {
                            Ellipse().fill(.white.opacity(0.44)).frame(height: min(height, 7))
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .clipShape(outline)
                .padding(3)
            } else if hasWater {
                Image(systemName: "drop.fill")
                    .font(.title)
                    .foregroundStyle(DS.Color.waterAction)
            }
            outline.fill(Self.glaze)
                .strokeBorder(.white.opacity(0.75), lineWidth: 1.5)
            VStack(alignment: .trailing, spacing: DS.Spacing.md) {
                ForEach(0..<5) { index in
                    Capsule().fill(DS.Color.waterAction.opacity(0.58))
                        .frame(width: index.isMultiple(of: 2) ? 14 : 8, height: 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, DS.Spacing.sm)
        }
        .frame(width: 78, height: 108)
        .overlay(alignment: .top) {
            Ellipse()
                .fill(.white.opacity(0.34))
                .stroke(.white.opacity(0.85), lineWidth: 1.5)
                .frame(height: 12)
                .offset(y: -3)
        }
        .rotationEffect(.degrees(-7))
        .shadow(color: DS.Color.waterAction.opacity(0.18), radius: 9, x: 3, y: 7)
    }

    private static let glaze = LinearGradient(
        colors: [.white.opacity(0.12), .white.opacity(0.55), .white.opacity(0.08),
                 .clear, .white.opacity(0.32)],
        startPoint: .leading, endPoint: .trailing
    )
    private static let water = LinearGradient(
        colors: [DS.Color.activityWater, DS.Color.weatherRain, DS.Color.tabWellness],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}
