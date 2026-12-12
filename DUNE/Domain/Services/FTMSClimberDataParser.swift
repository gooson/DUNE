import Foundation

/// The two FTMS climber notifications have different layouts after Floors.
enum FTMSClimberDataParser {
    enum Kind: Equatable, Sendable {
        case step
        case stair
    }

    /// Returns the server's session-total floors only when the entire declared record is present.
    /// A More Data notification omits Floors by specification and cannot update the reading.
    static func parse(_ data: Data, kind: Kind) -> Int? {
        let bytes = Array(data)
        guard bytes.count >= 2 else { return nil }
        let flags = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        guard flags & 1 == 0 else { return nil }

        var offset = 2
        func consume(_ count: Int) -> Bool {
            guard bytes.count - offset >= count else { return false }
            offset += count
            return true
        }

        guard consume(2) else { return nil }
        let floors = Int(bytes[2]) | (Int(bytes[3]) << 8)

        if kind == .step {
            guard consume(2) else { return nil } // Mandatory Step Count.
        }
        for bit in 1...3 where flags & (1 << bit) != 0 {
            guard consume(2) else { return nil }
        }
        if kind == .stair, flags & (1 << 4) != 0 {
            guard consume(2) else { return nil } // Stride Count.
        }
        let energyBit = kind == .step ? 4 : 5
        if flags & (1 << energyBit) != 0 {
            guard consume(5) else { return nil }
        }
        let heartBit = kind == .step ? 5 : 6
        let metBit = kind == .step ? 6 : 7
        if flags & (1 << heartBit) != 0, !consume(1) { return nil }
        if flags & (1 << metBit) != 0, !consume(1) { return nil }
        let elapsedBit = kind == .step ? 7 : 8
        let remainingBit = kind == .step ? 8 : 9
        if flags & (1 << elapsedBit) != 0, !consume(2) { return nil }
        if flags & (1 << remainingBit) != 0, !consume(2) { return nil }
        return floors
    }
}
