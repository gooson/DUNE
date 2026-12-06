import SwiftUI

extension PersistentStoreOpening {
    @MainActor @ViewBuilder
    func content<Content: View>(
        retry: @escaping () -> Void,
        @ViewBuilder ready: (Value) -> Content
    ) -> some View {
        switch self {
        case let .ready(value):
            ready(value)
        case let .unavailable(diagnostic):
            ScrollView {
                VStack(spacing: 12) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .accessibilityHidden(true)
                    Text("Your records could not be opened.")
                        .font(.headline)
                    Text("Try again to reopen your existing records.")
                    Text(verbatim: diagnostic)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Retry", action: retry)
                        .accessibilityIdentifier("persistent-store-retry")
                }
                .multilineTextAlignment(.center)
                .padding()
            }
            .accessibilityIdentifier("persistent-store-unavailable")
        }
    }
}

extension View {
    /// Saving another workout successfully must never clear an older incomplete backup.
    func workoutBackupWarnings() -> some View {
        modifier(WorkoutBackupWarningModifier())
    }
}

private struct WorkoutBackupWarningModifier: ViewModifier {
    @State private var expanded = false
    @AppStorage(WorkoutBackupWarning.key) private var hasWarning = false

#if os(watchOS)
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if hasWarning {
                Button { expanded = true } label: {
                    Label("Apple Health backup incomplete", systemImage: "exclamationmark.icloud")
                        .font(.footnote)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .background(.regularMaterial)
                .accessibilityIdentifier("workout-backup-incomplete")
            }
        }
        .sheet(isPresented: $expanded) {
            ScrollView {
                VStack(spacing: 10) {
                    Text("Apple Health backup incomplete")
                        .font(.headline)
                    Text("Some workout details are only on this device. Keep the original device and check the workout in DUNE.")
                        .font(.caption)
                    Button("Close") { expanded = false }
                        .accessibilityIdentifier("workout-backup-close")
                }
                .multilineTextAlignment(.center)
                .padding()
            }
        }
    }
#else
    func body(content: Content) -> some View {
        // Reserve layout space before the tab and navigation stacks measure their toolbars.
        VStack(spacing: 0) {
            if hasWarning {
                VStack(alignment: .leading, spacing: 4) {
                    Button("Apple Health backup incomplete") { expanded.toggle() }
                        .accessibilityIdentifier("workout-backup-incomplete")
                    if expanded {
                        Text("Some workout details are only on this device. Keep the original device and check the workout in DUNE.")
                            .font(.caption)
                            .accessibilityIdentifier("workout-backup-warning-detail")
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial)
            }
            content
        }
    }
#endif
}
