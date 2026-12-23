import Foundation

/// Serializes the pending-request capacity calculation and writes for reminder
/// producers that can reserve multiple slots. MainActor reentrancy alone does
/// not protect a budget read followed by asynchronous system submissions.
@MainActor
final class NotificationScheduleCapacityGate {
    static let shared = NotificationScheduleCapacityGate()
    private var occupied = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        guard occupied else {
            occupied = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            occupied = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
