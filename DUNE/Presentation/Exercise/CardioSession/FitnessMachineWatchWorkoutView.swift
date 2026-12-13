import SwiftUI

/// Displays the native Watch workout while the iPhone reads the selected fitness machine.
struct FitnessMachineWatchWorkoutView: View {
    let machine: FitnessMachineService
    @State private var snapshot: WatchWorkoutSnapshot?
    @State private var finished = false
    @State private var activeStart: Date?
    @State private var sessionID = UUID()

    private let connection = WatchSessionManager.shared
    private let mirror = WatchWorkoutMirrorManager.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if let snapshot {
                    LabeledContent("Elapsed Time") {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(Duration.seconds(snapshot.elapsed(at: context.date)), format: .time(pattern: .hourMinuteSecond))
                                .monospacedDigit()
                        }
                    }
                    if let heartRate = snapshot.heartRate {
                        LabeledContent("Heart Rate", value: heartRate.formatted(.number.precision(.fractionLength(0))))
                    }
                } else if finished {
                    Text("Watch Workout Ended")
                        .font(.headline)
                } else {
                    Text("Start a stair climber workout in DUNE on Apple Watch.")
                        .font(.headline)
                        .accessibilityIdentifier("fitness-machine-watch-waiting")
                }
                if !finished {
                    FitnessMachineLiveCard(machine: machine)
                }
            }
            .padding(DS.Spacing.lg)
        }
        .navigationTitle("Apple Watch")
        .task { await relayWorkout() }
        .onDisappear { detachEquipment() }
    }

    private func relayWorkout() async {
        var lastState: WatchFitnessMachineWorkout.ConnectionState?
        var lastFloorStatus: WatchFitnessMachineWorkout.FloorStatus?
        var lastFloors: Double?
        var lastContextUpdate = Date.distantPast
        while !Task.isCancelled {
            if let current = mirror.stairWorkoutSnapshot,
               let watchStart = connection.watchWorkoutStartedAt,
               WatchFitnessMachineWorkout.isSameSession(watchStart, current.startedAt) {
                if let activeStart, !WatchFitnessMachineWorkout.isSameSession(watchStart, activeStart) {
                    break
                }
                if activeStart == nil {
                    activeStart = watchStart
                    machine.startSession(id: sessionID)
                }
                snapshot = current
                if connection.consumeFitnessMachineReconnect(for: watchStart) {
                    machine.reconnect()
                }
                let deviceState: WatchFitnessMachineWorkout.ConnectionState = switch machine.connectionState {
                case .connecting, .reconnecting, .scanning: .connecting
                case .connected: .connected
                case .unavailable: .unavailable
                case .idle, .disconnected, .failed: .disconnected
                }
                let reading = machine.lastFloors.flatMap { $0.sessionID == sessionID ? $0 : nil }
                let floors = reading.map { Double($0.floors) }
                let floorStatus: WatchFitnessMachineWorkout.FloorStatus = switch reading?.isCurrent {
                case true?: .current
                case false?: .last
                case nil: .awaiting
                }
                let now = Date()
                let updateContext = deviceState != lastState || floorStatus != lastFloorStatus
                    || floors != lastFloors || now.timeIntervalSince(lastContextUpdate) >= 8
                connection.sendFitnessMachineWorkout(
                    .init(startedAt: watchStart, updatedAt: now, state: deviceState,
                          floorStatus: floorStatus, floors: floors, floorsReceivedAt: reading?.receivedAt),
                    updateContext: updateContext
                )
                if updateContext {
                    lastState = deviceState
                    lastFloorStatus = floorStatus
                    lastFloors = floors
                    lastContextUpdate = now
                }
            } else if let activeStart,
                      !connection.isWatchWorkoutActive || connection.watchWorkoutStartedAt.map({
                          WatchFitnessMachineWorkout.isSameSession($0, activeStart)
                      }) != true {
                break
            }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
        if activeStart != nil {
            snapshot = nil
            finished = true
            detachEquipment()
        }
    }

    private func detachEquipment() {
        if let activeStart {
            let reading = machine.lastFloors.flatMap { $0.sessionID == sessionID ? $0 : nil }
            connection.sendFitnessMachineWorkout(
                .init(startedAt: activeStart, updatedAt: .now, state: .disconnected,
                      floorStatus: reading == nil ? .awaiting : .last, floors: reading.map { Double($0.floors) }),
                updateContext: true
            )
        }
        activeStart = nil
        machine.stopSession()
        machine.disconnect()
    }
}
