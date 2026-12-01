import SwiftUI

struct TreadmillInclineButton: View {
    let percent: Double?
    #if os(watchOS)
    var isCompact = false
    #endif
    let onChange: (Double) -> Void

    @State private var isEditing = false
    @State private var selection = 0
    #if os(watchOS)
    @FocusState private var isGradeFocused: Bool
    #endif

    private let selectionRange = 0...Int(TreadmillIncline.percentRange.upperBound / TreadmillIncline.step)

    var body: some View {
        styledButton
            .accessibilityLabel("Treadmill Incline")
            .accessibilityValue(TreadmillIncline.formattedPercent(percent ?? 0))
            .accessibilityIdentifier("treadmill-incline-button")
            .sheet(isPresented: $isEditing) {
                #if os(watchOS)
                editor
                #else
                editor
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                #endif
            }
            #if os(watchOS)
            // The compact capsule keeps its 44pt button frame and uses the spare space above the distance digits.
            .padding(.bottom, isCompact ? -22 : 0)
            #endif
    }

    @ViewBuilder
    private var styledButton: some View {
        #if os(watchOS)
        if isCompact {
            button.buttonStyle(CompactTreadmillInclineButtonStyle())
        } else {
            button.buttonStyle(.bordered)
        }
        #else
        button.buttonStyle(.bordered)
        #endif
    }

    private var button: some View {
        Button {
            selection = Int((percent ?? 0) / TreadmillIncline.step)
            isEditing = true
        } label: {
            #if os(watchOS)
            if isCompact {
                compactLabel
            } else {
                standardLabel
            }
            #else
            standardLabel
            #endif
        }
    }

    private var standardLabel: some View {
        HStack {
            #if os(watchOS)
            Label("Incline", systemImage: "mountain.2")
            #else
            Label("Treadmill Incline", systemImage: "mountain.2")
                .multilineTextAlignment(.leading)
            #endif
            Spacer(minLength: DS.Spacing.xs)
            percentLabel
        }
        .font(.subheadline)
        .frame(minHeight: 44)
    }

    private var percentLabel: some View {
        Text(TreadmillIncline.formattedPercent(percent ?? 0))
            .fontWeight(.semibold)
            .monospacedDigit()
    }

    #if os(watchOS)
    private var compactLabel: some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: "mountain.2")
                .font(.system(size: 11))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text("Incline")
                    .font(.system(size: 10, weight: .medium))
                percentLabel
                    .font(.system(size: 12))
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .accessibilityHidden(true)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, DS.Spacing.sm)
        .background { Capsule().fill(.tint).opacity(DS.Opacity.strong) }
        .frame(minWidth: 44, minHeight: 44, alignment: .top)
        .contentShape(Rectangle())
    }
    #endif

    private var editor: some View {
        VStack(spacing: DS.Spacing.xs) {
            Text("Treadmill Incline")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            #if os(watchOS)
            gradeStepper
            #else
            Picker("Treadmill Incline", selection: $selection) {
                ForEach(selectionRange, id: \.self) { index in
                    Text(TreadmillIncline.formattedPercent(Double(index) * TreadmillIncline.step)).tag(index)
                }
            }
            .labelsHidden()
            .pickerStyle(.wheel)
            .accessibilityIdentifier("treadmill-incline-picker")
            #endif

            Button("Set Incline") {
                onChange(Double(selection) * TreadmillIncline.step)
                isEditing = false
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("treadmill-incline-apply")
        }
        .padding()
    }

    #if os(watchOS)
    private var gradeStepper: some View {
        HStack(spacing: DS.Spacing.xs) {
            Button { selection -= 1 } label: {
                Image(systemName: "minus").frame(minWidth: 24, minHeight: 28)
            }
            .disabled(selection == selectionRange.lowerBound)
            .accessibilityLabel("Decrease Incline")
            .accessibilityIdentifier("treadmill-incline-decrease")

            Text(TreadmillIncline.formattedPercent(Double(selection) * TreadmillIncline.step))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("treadmill-incline-picker")

            Button { selection += 1 } label: {
                Image(systemName: "plus").frame(minWidth: 24, minHeight: 28)
            }
            .disabled(selection == selectionRange.upperBound)
            .accessibilityLabel("Increase Incline")
            .accessibilityIdentifier("treadmill-incline-increase")
        }
        .buttonStyle(.bordered)
        .focusable(true)
        .focused($isGradeFocused)
        .digitalCrownRotation(
            detent: $selection,
            from: selectionRange.lowerBound, through: selectionRange.upperBound, by: 1,
            sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true
        )
        .onAppear { isGradeFocused = true }
    }
    #endif
}

#if os(watchOS)
private struct CompactTreadmillInclineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
#endif

struct TreadmillInclineHistoryView: View {
    let incline: TreadmillIncline
    let duration: TimeInterval
    var estimatedAscentMeters: Double?
    var showsCalories = true

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Incline History")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let average = incline.averagePercent(duration: duration) {
                row("Average Incline", value: TreadmillIncline.formattedPercent(average))
            }
            row("Max Incline", value: TreadmillIncline.formattedPercent(incline.maximumPercent))
            if let estimatedAscentMeters, (0..<20_000).contains(estimatedAscentMeters) {
                row("Estimated Ascent", value: "\(estimatedAscentMeters.formatted(.number.precision(.fractionLength(0)))) m")
            }
            if showsCalories, let calories = incline.estimatedActiveCalories {
                row("Estimated Active Calories", value: "\(calories.formatted(.number.precision(.fractionLength(0)))) kcal")
            }
            LazyVStack(spacing: DS.Spacing.xs) {
                ForEach(incline.changes.indices, id: \.self) { index in
                    let change = incline.changes[index]
                    let elapsed = Duration.seconds(change.elapsedSeconds).formatted(.time(pattern: .minuteSecond))
                    row(LocalizedStringKey(elapsed), value: TreadmillIncline.formattedPercent(change.percent))
                        .accessibilityIdentifier("treadmill-incline-history-row-\(index)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("treadmill-incline-history")
    }

    private func row(_ title: LocalizedStringKey, value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title)
                Spacer(minLength: DS.Spacing.xs)
                reading(value)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title)
                reading(value)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }

    private func reading(_ value: String) -> some View {
        Text(value)
            .fontWeight(.semibold)
            .monospacedDigit()
            .fixedSize()
    }
}
