import Foundation
import Observation
@preconcurrency import CoreBluetooth

struct FitnessMachineDevice: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
}

enum FitnessMachineConnectionState: Equatable, Sendable {
    case idle
    case scanning
    case connecting
    case connected
    case reconnecting
    case disconnected
    case unavailable
    case failed
}

struct FitnessMachineFloorReading: Equatable, Sendable {
    let deviceID: UUID
    let sessionID: UUID
    let floors: Int
    let receivedAt: Date
    let isCurrent: Bool

    func currentFloorCount(for session: UUID, at date: Date) -> Int? {
        let age = date.timeIntervalSince(receivedAt)
        guard sessionID == session, isCurrent, (0...10).contains(age) else { return nil }
        return floors
    }
}

/// User-initiated, read-only FTMS connection. Hold one instance for the workout flow.
/// A fixture can conform to this interface without constructing Core Bluetooth objects.
@MainActor
protocol FitnessMachineConnecting: AnyObject {
    var devices: [FitnessMachineDevice] { get }
    var selectedDevice: FitnessMachineDevice? { get }
    var connectionState: FitnessMachineConnectionState { get }
    var lastFloors: FitnessMachineFloorReading? { get }
    func startScanning()
    func stopScanning()
    func connect(to deviceID: UUID)
    func reconnect()
    func startSession(id: UUID)
    func stopSession()
    func disconnect()
}

@MainActor
@Observable
final class FitnessMachineService: NSObject, FitnessMachineConnecting {
    private(set) var devices: [FitnessMachineDevice] = []
    private(set) var selectedDevice: FitnessMachineDevice?
    private(set) var connectionState: FitnessMachineConnectionState = .idle
    private(set) var lastFloors: FitnessMachineFloorReading?

    @ObservationIgnored private var central: CBCentralManager!
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var selectedPeripheral: CBPeripheral?
    @ObservationIgnored private var activeSessionID: UUID?
    @ObservationIgnored private var baseline: Int?
    @ObservationIgnored private var counterInvalid = false
    @ObservationIgnored private var latestRawFloors: (value: Int, receivedAt: Date)?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var connectionTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var readingTask: Task<Void, Never>?
    @ObservationIgnored private var reconnectAttempts = 0
    @ObservationIgnored private var wantsScan = false
    @ObservationIgnored private var wantsConnection = false
    @ObservationIgnored private var subscribedCharacteristics: Set<CBUUID> = []
    #if DEBUG
    private let scriptedFixture: Bool
    static let fixtureDeviceID = UUID(uuidString: "F7000000-0000-4000-8000-000000000001")!
    #endif

    private static let serviceUUID = CBUUID(string: "1826")
    private static let stepUUID = CBUUID(string: "2ACF")
    private static let stairUUID = CBUUID(string: "2AD0")

    #if DEBUG
    init(scriptedFixture: Bool = false) {
        self.scriptedFixture = scriptedFixture
        super.init()
        if !scriptedFixture { central = CBCentralManager(delegate: self, queue: .main) }
    }
    #else
    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }
    #endif

    func startScanning() {
        if connectionState == .connected { return }
        #if DEBUG
        if scriptedFixture {
            devices = [FitnessMachineDevice(id: Self.fixtureDeviceID, name: "FTMS Test Climber")]
            connectionState = .scanning
            return
        }
        #endif
        wantsScan = true
        devices = []
        peripherals = [:]
        guard central.state == .poweredOn else {
            connectionState = .unavailable
            return
        }
        central.stopScan()
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: nil)
        connectionState = .scanning
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            self?.stopScanning()
        }
    }

    func stopScanning() {
        #if DEBUG
        if scriptedFixture {
            if connectionState == .scanning { connectionState = .idle }
            return
        }
        #endif
        wantsScan = false
        scanTask?.cancel()
        scanTask = nil
        central.stopScan()
        if connectionState == .scanning { connectionState = .idle }
    }

    func connect(to deviceID: UUID) {
        #if DEBUG
        if scriptedFixture {
            guard let device = devices.first(where: { $0.id == deviceID }) else { return }
            selectedDevice = device
            connectionState = .connected
            simulateFloors(10)
            return
        }
        #endif
        guard let peripheral = peripherals[deviceID],
              let device = devices.first(where: { $0.id == deviceID }) else { return }
        if selectedPeripheral?.identifier == deviceID,
           connectionState == .connecting || connectionState == .connected { return }
        stopScanning()
        if let previous = selectedPeripheral, previous.identifier != deviceID {
            central.cancelPeripheralConnection(previous)
            clearSession()
        }
        selectedDevice = device
        selectedPeripheral = peripheral
        wantsConnection = true
        reconnectAttempts = 0
        beginConnection(peripheral, reconnecting: false)
    }

    func reconnect() {
        #if DEBUG
        if scriptedFixture {
            guard selectedDevice != nil else { return }
            connectionState = .connected
            return
        }
        #endif
        guard let peripheral = selectedPeripheral, central.state == .poweredOn else {
            connectionState = .unavailable
            return
        }
        wantsConnection = true
        reconnectAttempts = 0
        beginConnection(peripheral, reconnecting: true)
    }

    func startSession(id: UUID) {
        let hadCounterReset = counterInvalid
        activeSessionID = id
        counterInvalid = false
        // The counter belongs to the machine's training session. A fresh value at workout
        // start is a safe baseline; otherwise the first subsequent notification is baseline.
        if !hadCounterReset, let raw = latestRawFloors,
           connectionState == .connected,
           Date().timeIntervalSince(raw.receivedAt) <= 10 {
            baseline = raw.value
        } else {
            baseline = nil
        }
        lastFloors = nil
    }

    func stopSession() { clearSession() }

    func disconnect() {
        #if DEBUG
        if scriptedFixture {
            markLastReadingStale()
            connectionState = .disconnected
            return
        }
        #endif
        stopScanning()
        wantsConnection = false
        retryTask?.cancel()
        connectionTask?.cancel()
        readingTask?.cancel()
        subscribedCharacteristics = []
        if let peripheral = selectedPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        markLastReadingStale()
        connectionState = .disconnected
    }

    private func clearSession() {
        readingTask?.cancel()
        activeSessionID = nil
        baseline = nil
        counterInvalid = false
        latestRawFloors = nil
        lastFloors = nil
    }

    private func beginConnection(_ peripheral: CBPeripheral, reconnecting: Bool) {
        retryTask?.cancel()
        retryTask = nil
        connectionTask?.cancel()
        subscribedCharacteristics = []
        markLastReadingStale()
        connectionState = reconnecting ? .reconnecting : .connecting
        peripheral.delegate = self
        central.connect(peripheral, options: nil)
        connectionTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled, let self,
                  self.connectionState == .connecting || self.connectionState == .reconnecting else { return }
            self.central.cancelPeripheralConnection(peripheral)
            self.handleConnectionLoss()
        }
    }

    private func handleConnectionLoss() {
        guard retryTask == nil else { return }
        connectionTask?.cancel()
        readingTask?.cancel()
        subscribedCharacteristics = []
        markLastReadingStale()
        guard wantsConnection, central.state == .poweredOn,
              let peripheral = selectedPeripheral else {
            connectionState = .disconnected
            return
        }
        if peripheral.state == .connected || peripheral.state == .connecting {
            central.cancelPeripheralConnection(peripheral)
        }
        guard reconnectAttempts < 3 else {
            connectionState = .failed
            return
        }
        reconnectAttempts += 1
        connectionState = .reconnecting
        let delay = Double(1 << reconnectAttempts)
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, self.wantsConnection else { return }
            self.retryTask = nil
            guard peripheral.state == .disconnected else {
                self.handleConnectionLoss()
                return
            }
            self.beginConnection(peripheral, reconnecting: true)
        }
    }

    private func markLastReadingStale() {
        guard let reading = lastFloors, reading.isCurrent else { return }
        lastFloors = FitnessMachineFloorReading(deviceID: reading.deviceID,
            sessionID: reading.sessionID, floors: reading.floors,
            receivedAt: reading.receivedAt, isCurrent: false)
    }

    private func receive(_ value: Data, kind: FTMSClimberDataParser.Kind) {
        guard let raw = FTMSClimberDataParser.parse(value, kind: kind),
              let deviceID = selectedDevice?.id else { return }
        let now = Date()
        latestRawFloors = (raw, now)
        guard let sessionID = activeSessionID else { return }
        guard !counterInvalid else { return }
        // Starting the machine may reset a recently advertised pre-workout count.
        // Rebase before any floors have been recorded, then freeze on later resets.
        if baseline == nil || (raw < (baseline ?? raw) && (lastFloors?.floors ?? 0) == 0) {
            baseline = raw
        }
        guard let baseline, raw >= baseline else {
            // The machine counter reset or changed training sessions. Freeze the old value.
            counterInvalid = true
            markLastReadingStale()
            return
        }
        let floors = raw - baseline
        if let previous = lastFloors, previous.sessionID == sessionID,
           floors < previous.floors {
            counterInvalid = true
            markLastReadingStale()
            return
        }
        lastFloors = FitnessMachineFloorReading(deviceID: deviceID,
            sessionID: sessionID, floors: floors, receivedAt: now, isCurrent: true)
        readingTask?.cancel()
        readingTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.markLastReadingStale()
        }
    }

    #if DEBUG
    /// Scripted values are machine totals, matching the on-wire Floors field.
    func simulateFloors(_ machineTotal: Int) {
        guard scriptedFixture, connectionState == .connected,
              (0...Int(UInt16.max)).contains(machineTotal) else { return }
        let value = UInt16(machineTotal)
        receive(Data([0, 0, UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)]), kind: .stair)
    }

    func simulateDisconnect() {
        guard scriptedFixture, selectedDevice != nil else { return }
        markLastReadingStale()
        connectionState = .disconnected
    }

    func simulateReconnect() {
        guard scriptedFixture, selectedDevice != nil else { return }
        connectionState = .reconnecting
        connectionState = .connected
    }
    #endif
}

extension FitnessMachineService: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            if central.state == .poweredOn {
                if wantsScan { startScanning() }
                else if wantsConnection, let selectedPeripheral { beginConnection(selectedPeripheral, reconnecting: true) }
            } else {
                scanTask?.cancel()
                connectionTask?.cancel()
                retryTask?.cancel()
                readingTask?.cancel()
                markLastReadingStale()
                connectionState = .unavailable
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        MainActor.assumeIsolated {
            guard wantsScan, !devices.contains(where: { $0.id == peripheral.identifier }) else { return }
            let name = peripheral.name ?? advertisedName ?? "FTMS"
            peripherals[peripheral.identifier] = peripheral
            devices.append(FitnessMachineDevice(id: peripheral.identifier, name: name))
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            guard wantsConnection, selectedPeripheral?.identifier == peripheral.identifier else {
                central.cancelPeripheralConnection(peripheral)
                return
            }
            peripheral.delegate = self
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                                    error: (any Error)?) {
        MainActor.assumeIsolated {
            guard selectedPeripheral?.identifier == peripheral.identifier else { return }
            handleConnectionLoss()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: (any Error)?) {
        MainActor.assumeIsolated {
            guard selectedPeripheral?.identifier == peripheral.identifier else { return }
            if wantsConnection { handleConnectionLoss() }
        }
    }
}

extension FitnessMachineService: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        MainActor.assumeIsolated {
            guard selectedPeripheral?.identifier == peripheral.identifier else { return }
            guard error == nil,
                  let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
                handleConnectionLoss()
                return
            }
            peripheral.discoverCharacteristics([Self.stepUUID, Self.stairUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                error: (any Error)?) {
        MainActor.assumeIsolated {
            guard selectedPeripheral?.identifier == peripheral.identifier else { return }
            guard error == nil,
                  let characteristics = service.characteristics?.filter({
                      ($0.uuid == Self.stepUUID || $0.uuid == Self.stairUUID) && $0.properties.contains(.notify)
                  }), !characteristics.isEmpty else {
                handleConnectionLoss()
                return
            }
            // A device exposing both types may use distinct counters. Never mix them.
            let chosen = characteristics.first(where: { $0.uuid == Self.stairUUID }) ?? characteristics[0]
            peripheral.setNotifyValue(true, for: chosen)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                                error: (any Error)?) {
        MainActor.assumeIsolated {
            guard selectedPeripheral?.identifier == peripheral.identifier else { return }
            guard error == nil, characteristic.isNotifying else { handleConnectionLoss(); return }
            subscribedCharacteristics.insert(characteristic.uuid)
            connectionTask?.cancel()
            reconnectAttempts = 0
            connectionState = .connected
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                error: (any Error)?) {
        MainActor.assumeIsolated {
            guard wantsConnection, connectionState == .connected,
                  selectedPeripheral?.identifier == peripheral.identifier,
                  subscribedCharacteristics.contains(characteristic.uuid),
                  error == nil, let value = characteristic.value else { return }
            if characteristic.uuid == Self.stepUUID { receive(value, kind: .step) }
            if characteristic.uuid == Self.stairUUID { receive(value, kind: .stair) }
        }
    }
}
