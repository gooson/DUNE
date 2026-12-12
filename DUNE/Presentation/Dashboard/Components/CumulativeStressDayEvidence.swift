import SwiftUI

struct CumulativeStressDayEvidence: View {
    let day: CumulativeStressDay
    let hour: CumulativeStressDay.Hour
    let range: String
    let score: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(verbatim: range)
                    .font(.title3.bold().monospacedDigit())
                    .accessibilityIdentifier("stress-day-evidence-title")
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Saved Score").font(.headline)
                        Text(verbatim: score).font(.title2.bold().monospacedDigit())
                        if hour.score != nil {
                            row("Saved Hour", value: Text(verbatim: range))
                            row("Score Source", value: Text("DUNE Score History"))
                            row("Exact Evaluation Time", value: Text("Not Available"))
                            Divider()
                            Text("The rolling score reflects HRV variability, sleep regularity, and training load.")
                            Text("Individual samples used for this score are unavailable.")
                        }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Reference Records in This Hour").font(.headline)
                        if let hrv = day.latestHRV(in: hour) {
                            row("HRV", value: Text("\(hrv.value.formattedWithSeparator()) ms"))
                                .accessibilityIdentifier("stress-day-evidence-hrv")
                            row("Measured At", value: Text(hrv.start, format: .dateTime.hour().minute()))
                                .accessibilityIdentifier("stress-day-evidence-measured")
                            row("Source App", value: sourceText(hrv.source))
                                .accessibilityIdentifier("stress-day-evidence-source")
                            row("Measurement Device", value: sourceText(hrv.device))
                                .accessibilityIdentifier("stress-day-evidence-device")
                            row("Received At", value: hrv.receivedAt.map {
                                Text($0, format: .dateTime.month(.abbreviated).day().hour().minute())
                            } ?? Text("Not Available"))
                            .accessibilityIdentifier("stress-day-evidence-received")
                        } else {
                            row("HRV", value: Text(hrvStatus))
                                .accessibilityIdentifier("stress-day-evidence-hrv")
                        }
                        Divider()
                        let workouts = day.workouts(overlapping: hour.interval)
                        if workouts.isEmpty {
                            row("Workout", value: Text(stressDayWorkoutStatus(day.workouts)))
                        } else {
                            ForEach(workouts) { workout in
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(verbatim: workout.name).font(.subheadline.weight(.semibold))
                                    row("Workout Started", value: Text(workout.interval.start, format: .dateTime.month(.abbreviated).day().hour().minute()))
                                    row("Workout Ended", value: Text(workout.interval.end, format: .dateTime.month(.abbreviated).day().hour().minute()))
                                    row("Source App", value: sourceText(workout.source))
                                }
                            }
                        }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Record Evidence")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hrvStatus: LocalizedStringKey {
        switch day.hrv {
        case .loaded: "No visible HRV in this hour."
        case .unavailable: "HRV Records Unavailable"
        case .failed: "HRV Records Could Not Load"
        }
    }

    private func sourceText(_ source: String?) -> Text {
        guard let source, !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return Text("Not Available")
        }
        return Text(verbatim: source)
    }

    private func row(_ title: LocalizedStringKey, value: Text) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).foregroundStyle(DS.Color.textSecondary).fixedSize()
                Spacer(minLength: DS.Spacing.lg)
                value.fixedSize()
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title).foregroundStyle(DS.Color.textSecondary)
                value
            }
        }
        .accessibilityElement(children: .combine)
    }
}
