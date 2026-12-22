import SwiftUI

/// The live insight remains separate from the saved morning briefing and daily reflection.
struct TodayBriefingCheckInCard: View {
    var day: Date? = nil
    let canReadHealth: Bool

    @Environment(\.calendar) private var calendar
    @State private var archive = BriefingArchiveStore.shared
    @State private var checkIn = CheckInStore.shared

    var body: some View {
        DashboardSupportCard {
            VStack(spacing: DS.Spacing.sm) {
                NavigationLink {
                    BriefingArchiveView(initialDay: day, canReadHealth: canReadHealth)
                } label: {
                    navigationRow(icon: "archivebox", title: day == nil ? "Past Briefings" : "Saved Briefing") {
                        archiveSummary
                    }
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier(day == nil ? "today-briefing-archive" : "today-history-briefing-archive")

                if day == nil {
                    Divider()
                    NavigationLink {
                        CheckInScheduleView(canReadHealth: canReadHealth)
                    } label: {
                        navigationRow(icon: "clock", title: "Check-in") {
                            Text(verbatim: checkIn.statusSummary(on: DashboardClock.now()))
                        }
                    }
                    .buttonStyle(CardNavigationButtonStyle())
                    .accessibilityIdentifier("today-checkin")
                }
            }
        }
    }

    @ViewBuilder
    private var archiveSummary: some View {
        if archive.readFailed {
            Text("Unable to load data.")
        } else if let snapshot = selectedSnapshot {
            Text(snapshot.createdAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                .environment(\.timeZone, snapshot.timeZone)
        } else {
            Text("No saved briefing")
        }
    }

    private var selectedSnapshot: BriefingSnapshot? {
        if let day { return archive.snapshot(on: day, calendar: calendar) }
        return archive.latest
    }

    private func navigationRow<Summary: View>(icon: String, title: LocalizedStringKey,
                                                @ViewBuilder summary: () -> Summary) -> some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: DS.Spacing.xs)
                    summary().font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title).font(.subheadline.weight(.semibold))
                    summary().font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
