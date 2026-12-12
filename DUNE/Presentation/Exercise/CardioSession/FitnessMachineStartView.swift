import SwiftUI
import UIKit

/// Starts the existing phone cardio workout or attaches equipment to a Watch workout.
struct FitnessMachineStartView: View {
    private enum Destination: Hashable {
        case phoneWithoutEquipment, phoneWithEquipment, watch
    }

    let exercise: ExerciseDefinition
    let stairProgram: StairIntervalProgram?
    let onRecordSaved: ((UUID) -> Void)?
    let onComplete: () -> Void

    @State private var equipment = Self.makeEquipment()
    @State private var destination: Destination?
    @State private var watch = WatchSessionManager.shared

    var body: some View {
        List {
            Section("Nearby Equipment") {
                if equipment.devices.isEmpty {
                    Text(stateTitle)
                        .foregroundStyle(.secondary)
                }
                ForEach(equipment.devices) { device in
                    Button {
                        equipment.connect(to: device.id)
                    } label: {
                        LabeledContent(device.name) {
                            if equipment.selectedDevice?.id == device.id {
                                Text(stateTitle)
                            }
                        }
                    }
                    .accessibilityLabel(Text(device.name))
                    .accessibilityValue(equipment.selectedDevice?.id == device.id
                                        ? Text(stateTitle) : Text(verbatim: ""))
                    .accessibilityIdentifier("fitness-machine-device")
                }
                if equipment.connectionState != .connected {
                    Button("Scan for Equipment") { equipment.startScanning() }
                        .accessibilityIdentifier("fitness-machine-scan")
                }
            }
            Section {
                if equipment.connectionState == .connected {
                    Button(UIDevice.current.userInterfaceIdiom == .pad
                           ? LocalizedStringKey("Start Workout") : "Start on iPhone") {
                        destination = .phoneWithEquipment
                    }
                        .accessibilityIdentifier("fitness-machine-start-phone")
                    if watch.isPaired && watch.isWatchAppInstalled {
                        Button("Use Apple Watch") { destination = .watch }
                            .accessibilityIdentifier("fitness-machine-start-watch")
                    }
                }
                Button("Start Without Equipment") { destination = .phoneWithoutEquipment }
                    .accessibilityIdentifier("fitness-machine-start-without")
            }
        }
        .navigationTitle("Bluetooth Equipment")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("fitness-machine-start-screen")
        .onAppear {
            if destination == nil && equipment.connectionState == .idle {
                equipment.startScanning()
            }
        }
        .onDisappear {
            equipment.stopScanning()
            if destination == nil { equipment.disconnect() }
        }
        .navigationDestination(item: $destination) { target in
            if target == .watch {
                FitnessMachineWatchWorkoutView(machine: equipment)
            } else {
                WorkoutHealthAccessGate(workoutName: exercise.localizedName) {
                    CardioSessionView(
                        exercise: exercise, activityType: .stairClimbing, isOutdoor: false,
                        stairProgram: stairProgram,
                        fitnessMachine: target == .phoneWithEquipment ? equipment : nil,
                        onRecordSaved: onRecordSaved, onComplete: onComplete
                    )
                }
                .onAppear {
                    if target == .phoneWithoutEquipment { equipment.disconnect() }
                }
                .onDisappear { equipment.disconnect() }
            }
        }
    }

    private var stateTitle: LocalizedStringKey {
        switch equipment.connectionState {
        case .idle: "No Equipment Found"
        case .scanning: "Looking for Equipment…"
        case .connecting, .reconnecting: "Connecting to Equipment…"
        case .connected: "Equipment Connected"
        case .disconnected: "Equipment Disconnected"
        case .unavailable: "Bluetooth Unavailable"
        case .failed: "Could Not Connect"
        }
    }

    private static func makeEquipment() -> FitnessMachineService {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--fitness-machine-fixture") {
            return FitnessMachineService(scriptedFixture: true)
        }
        #endif
        return FitnessMachineService()
    }
}

struct FitnessMachineLiveCard: View {
    let machine: FitnessMachineService

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if let reading = machine.lastFloors {
                LabeledContent("Equipment Floors", value: reading.floors.formattedWithSeparator)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("fitness-machine-live-floors")
                if !reading.isCurrent {
                    Label("Last Received Value", systemImage: "clock")
                        .foregroundStyle(DS.Color.caution)
                        .accessibilityIdentifier("fitness-machine-live-stale")
                }
            } else {
                Text("Waiting for Equipment Floors")
                    .foregroundStyle(.secondary)
            }

            if machine.connectionState == .disconnected || machine.connectionState == .failed
                || machine.connectionState == .unavailable {
                Label("Equipment Disconnected", systemImage: "wave.3.right.slash")
                    .foregroundStyle(DS.Color.caution)
                Button("Reconnect Equipment") { machine.reconnect() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("fitness-machine-reconnect")
            } else if machine.connectionState == .reconnecting {
                Text("Connecting to Equipment…")
                    .foregroundStyle(.secondary)
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--fitness-machine-fixture") {
                Button {
                    machine.simulateFloors(10)
                    machine.simulateFloors(62)
                } label: { Text(verbatim: "Emit fixture floors") }
                .accessibilityIdentifier("fitness-machine-fixture-emit")
                Button { machine.simulateDisconnect() } label: { Text(verbatim: "Disconnect fixture machine") }
                    .accessibilityIdentifier("fitness-machine-fixture-disconnect")
            }
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fitness-machine-live-card")
    }
}
