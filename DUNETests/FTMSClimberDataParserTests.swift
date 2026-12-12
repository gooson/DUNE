import Foundation
import Testing
@testable import DUNE

@Suite("FTMS climber packets")
struct FTMSClimberDataParserTests {
    @Test("Stair data decodes little-endian floors")
    func stairFloors() {
        #expect(FTMSClimberDataParser.parse(Data([0, 0, 0x2C, 0x01]), kind: .stair) == 300)
    }

    @Test("Step data requires its mandatory step count")
    func stepCount() {
        #expect(FTMSClimberDataParser.parse(Data([0, 0, 3, 0, 12, 0]), kind: .step) == 3)
        #expect(FTMSClimberDataParser.parse(Data([0, 0, 3, 0]), kind: .step) == nil)
    }

    @Test("More Data has no floors")
    func moreData() {
        #expect(FTMSClimberDataParser.parse(Data([1, 0, 42, 0]), kind: .stair) == nil)
    }

    @Test("Truncated flags, floors, and optional fields cannot update floors")
    func truncation() {
        #expect(FTMSClimberDataParser.parse(Data([0]), kind: .stair) == nil)
        #expect(FTMSClimberDataParser.parse(Data([0, 0, 12]), kind: .stair) == nil)
        #expect(FTMSClimberDataParser.parse(Data([0b10, 0, 12, 0, 60]), kind: .stair) == nil)
        #expect(FTMSClimberDataParser.parse(Data([0b1_0000, 0, 12, 0, 5]), kind: .step) == nil)
    }

    @Test("Profile-specific flags account for all fields before accepting floors")
    func allFields() {
        let step = Data([0xFE, 0x01, 7, 0, 40, 0] + Array(repeating: 0, count: 18))
        let stair = Data([0xFE, 0x03, 9, 0] + Array(repeating: 0, count: 20))
        #expect(FTMSClimberDataParser.parse(step, kind: .step) == 7)
        #expect(FTMSClimberDataParser.parse(stair, kind: .stair) == 9)
    }
}

@Suite("FTMS scripted connection")
@MainActor
struct FitnessMachineServiceTests {
    @Test("Selected session keeps its baseline through reconnect and freezes stale reading")
    func reconnectPreservesSession() {
        let service = FitnessMachineService(scriptedFixture: true)
        let sessionID = UUID()
        service.startScanning()
        #expect(service.devices.count == 1)
        service.connect(to: FitnessMachineService.fixtureDeviceID)
        service.simulateFloors(12)
        service.startSession(id: sessionID)
        service.simulateFloors(15)
        #expect(service.lastFloors?.floors == 3)
        #expect(service.lastFloors?.isCurrent == true)
        service.simulateDisconnect()
        #expect(service.lastFloors?.floors == 3)
        #expect(service.lastFloors?.isCurrent == false)
        service.simulateReconnect()
        service.simulateFloors(17)
        #expect(service.lastFloors?.floors == 5)
        #expect(service.lastFloors?.sessionID == sessionID)
    }

    @Test("Counter reset freezes old value and new workout has a new baseline")
    func counterReset() {
        let service = FitnessMachineService(scriptedFixture: true)
        service.startScanning()
        service.connect(to: FitnessMachineService.fixtureDeviceID)
        service.simulateFloors(10)
        service.startSession(id: UUID())
        service.simulateFloors(13)
        service.simulateFloors(1)
        #expect(service.lastFloors?.floors == 3)
        #expect(service.lastFloors?.isCurrent == false)
        service.simulateFloors(14)
        #expect(service.lastFloors?.floors == 3)
        #expect(service.lastFloors?.isCurrent == false)
        service.startSession(id: UUID())
        service.simulateFloors(1)
        service.simulateFloors(2)
        #expect(service.lastFloors?.floors == 1)
    }

    @Test("The first machine reset can start a fresh workout")
    func resetBeforeRecordingFloors() {
        let service = FitnessMachineService(scriptedFixture: true)
        service.startScanning()
        service.connect(to: FitnessMachineService.fixtureDeviceID)
        service.simulateFloors(82)
        service.startSession(id: UUID())
        service.simulateFloors(0)
        service.simulateFloors(4)
        #expect(service.lastFloors?.floors == 4)
        #expect(service.lastFloors?.isCurrent == true)
    }

    @Test("Only recent live floors from the current equipment session can be saved")
    func staleFloorsAreNotSaved() {
        let service = FitnessMachineService(scriptedFixture: true)
        let session = UUID()
        service.startScanning()
        service.connect(to: FitnessMachineService.fixtureDeviceID)
        service.startSession(id: session)
        service.simulateFloors(14)
        #expect(service.lastFloors?.currentFloorCount(for: session, at: .now) == 4)
        #expect(service.lastFloors?.currentFloorCount(for: UUID(), at: .now) == nil)
        #expect(service.lastFloors?.currentFloorCount(for: session, at: Date().addingTimeInterval(11)) == nil)
        service.simulateDisconnect()
        #expect(service.lastFloors?.currentFloorCount(for: session, at: .now) == nil)
    }

    @Test("Stopping workout removes the prior session's measurement")
    func stopClearsReading() {
        let service = FitnessMachineService(scriptedFixture: true)
        service.startScanning()
        service.connect(to: FitnessMachineService.fixtureDeviceID)
        service.startSession(id: UUID())
        service.simulateFloors(4)
        service.stopSession()
        #expect(service.lastFloors == nil)
    }
}
