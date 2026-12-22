import Charts
import SwiftUI
import UIKit

struct LifeIntakeMiniChart: View {
    let values: [Double?]
    let color: Color

    var body: some View {
        let maximum = max(1, values.compactMap { $0 }.max() ?? 1)
        GeometryReader { geometry in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(values.indices, id: \.self) { index in
                    if let value = values[index] {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color.opacity(index == values.count - 1 ? 1 : 0.48))
                            .frame(height: max(2, geometry.size.height * value / maximum))
                            .frame(maxWidth: .infinity)
                    } else {
                        Circle()
                            .strokeBorder(color.opacity(0.65), lineWidth: 1)
                            .frame(width: 4, height: 4)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 42)
        .accessibilityHidden(true)
    }
}

/// Common surface for the named duration habit and both intake metrics.
struct LifeJournalMetricCard<Summary: View, Action: View>: View {
    let color: Color
    let icon: String
    let values: [Double?]
    let open: () -> Void
    var add: (() -> Void)?
    let identifier: String
    let addIdentifier: String
    let addLabel: Text
    @ViewBuilder let summary: () -> Summary
    @ViewBuilder let action: () -> Action

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        StandardCard(padding: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                    : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
                layout {
                    Button(action: open) {
                        Group {
                            if dynamicTypeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                    summary()
                                    LifeIntakeMiniChart(values: values, color: color)
                                }
                            } else {
                                compactSummary
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(identifier)

                    if let add {
                        Button(action: add) {
                            Image(systemName: "plus")
                                .font(.headline)
                                .foregroundStyle(color)
                                .frame(width: 44, height: 44)
                                .background(color.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(addLabel)
                        .accessibilityIdentifier(addIdentifier)
                    }
                }
                Divider()
                action()
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: DS.Radius.lg)
                .strokeBorder(color.opacity(0.24))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var compactSummary: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Spacing.md) {
                metricIcon
                summary()
                    .frame(maxWidth: .infinity, alignment: .leading)
                LifeIntakeMiniChart(values: values, color: color)
                    .frame(width: 70)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack {
                    metricIcon
                    summary()
                }
                LifeIntakeMiniChart(values: values, color: color)
            }
        }
    }

    private var metricIcon: some View {
        Image(systemName: icon)
            .font(.system(.title, design: .rounded, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 44, height: 56)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .accessibilityHidden(true)
    }
}

struct LifeIntakeTrendChart: View {
    let kind: IntakeKind
    let history: [IntakeDailyHistory]
    @Binding var selectedDate: Date

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var color: Color { kind == .water ? DS.Color.waterAction : DS.Color.desertBronze }
    private var selectedIndex: Int? {
        history.firstIndex { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    private var maximum: Double {
        let largest = history.flatMap { [value($0), goal($0)].compactMap { $0 } }.max() ?? 0
        let increment = kind == .water ? 500.0 : 50.0
        return max(increment * 2, ceil(Double(largest) / (increment * 2)) * increment * 2)
    }

    private var axisIndices: [Int] {
        if dynamicTypeSize.isAccessibilitySize, history.count > 3 {
            return [0, history.count / 2, history.count - 1]
        }
        guard history.count > 7 else { return Array(history.indices) }
        return [0, history.count / 4, history.count / 2, history.count * 3 / 4, history.count - 1]
    }

    private func select(at location: CGPoint, proxy: ChartProxy, plotFrame: CGRect) {
        guard plotFrame.contains(location), !history.isEmpty,
              let position = proxy.value(atX: location.x - plotFrame.minX, as: Double.self),
              position.isFinite else { return }
        let index = min(history.count - 1, max(0, Int(position.rounded())))
        selectedDate = history[index].date
    }

    var body: some View {
        Chart {
            if let selectedIndex {
                RectangleMark(
                    xStart: .value("Day", Double(selectedIndex) - 0.46),
                    xEnd: .value("Day", Double(selectedIndex) + 0.46),
                    yStart: .value("Amount", 0.0),
                    yEnd: .value("Amount", maximum)
                )
                .foregroundStyle(color.opacity(0.1))
            }
            ForEach(history.indices, id: \.self) { index in
                let day = history[index]
                if let value = value(day) {
                    if kind == .water {
                        if index > 0, let previous = self.value(history[index - 1]) {
                            LineMark(
                                x: .value("Day", Double(index - 1)),
                                y: .value("Amount", Double(previous)),
                                series: .value("Segment", index)
                            )
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            LineMark(
                                x: .value("Day", Double(index)),
                                y: .value("Amount", Double(value)),
                                series: .value("Segment", index)
                            )
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        }
                        PointMark(x: .value("Day", Double(index)), y: .value("Amount", Double(value)))
                            .foregroundStyle(color)
                            .symbolSize(index == selectedIndex ? 65 : 14)
                    } else {
                        RectangleMark(
                            xStart: .value("Day", Double(index) - 0.32),
                            xEnd: .value("Day", Double(index) + 0.32),
                            yStart: .value("Amount", 0.0),
                            yEnd: .value("Amount", Double(value))
                        )
                            .foregroundStyle(LinearGradient(
                                colors: [color, color.opacity(0.48)],
                                startPoint: .top, endPoint: .bottom
                            ))
                            .cornerRadius(4)
                    }
                } else {
                    PointMark(x: .value("Day", Double(index)), y: .value("Amount", 0.0))
                        .symbol {
                            Circle()
                                .strokeBorder(Color.secondary, lineWidth: 1)
                                .frame(width: 5, height: 5)
                        }
                }
                if let goal = goal(day) {
                    RuleMark(xStart: .value("Day", Double(index) - 0.5),
                             xEnd: .value("Day", Double(index) + 0.5),
                             y: .value("Goal", Double(goal)))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
        .chartXScale(domain: -0.5...max(0.5, Double(history.count) - 0.5))
        .chartYScale(domain: 0...maximum)
        .chartXAxis {
            AxisMarks(values: axisIndices.map(Double.init)) { entry in
                if let position = entry.as(Double.self), history.indices.contains(Int(position)) {
                    AxisValueLabel(centered: false, anchor: .top) {
                        Text(history[Int(position)].date, format: .dateTime.month(.defaultDigits).day())
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, maximum / 2, maximum]) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let plotFrame = geometry[anchor]
                    IntakeChartSelectionSurface { location in
                        select(at: location, proxy: proxy, plotFrame: plotFrame)
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .frame(height: 190)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Intake trend")
        .accessibilityValue(Text(selectedDate, format: .dateTime.year().month().day()))
        .accessibilityAdjustableAction { direction in
            guard let index = selectedIndex else { return }
            switch direction {
            case .increment:
                if history.indices.contains(index + 1) { selectedDate = history[index + 1].date }
            case .decrement:
                if history.indices.contains(index - 1) { selectedDate = history[index - 1].date }
            @unknown default: break
            }
        }
        .accessibilityIdentifier("life-intake-trend-chart")
    }

    func value(_ day: IntakeDailyHistory) -> Int? {
        kind == .water ? day.summary.water : day.summary.caffeine
    }

    func goal(_ day: IntakeDailyHistory) -> Int? {
        kind == .water ? day.goals.water : day.goals.caffeine
    }
}

/// A directional pan lets the containing detail scroll vertically without selecting another day.
private struct IntakeChartSelectionSurface: UIViewRepresentable {
    let onSelect: (CGPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSelect = onSelect
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSelect: (CGPoint) -> Void

        init(onSelect: @escaping (CGPoint) -> Void) { self.onSelect = onSelect }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, let view = recognizer.view else { return }
            onSelect(recognizer.location(in: view))
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard recognizer.state == .began || recognizer.state == .changed,
                  let view = recognizer.view else { return }
            onSelect(recognizer.location(in: view))
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let view = pan.view else { return true }
            let velocity = pan.velocity(in: view)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
