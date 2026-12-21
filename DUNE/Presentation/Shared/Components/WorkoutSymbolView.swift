import SwiftUI

/// A template image with an optional older-OS asset for a newer SF Symbol.
struct WorkoutSymbol: Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case system(String)
        case asset(String)

        var assetName: String? {
            guard case .asset(let name) = self else { return nil }
            return "WorkoutSymbols/\(name)"
        }
    }

    let primary: Source
    let fallback: Source?

    static func system(_ name: String, fallback: String? = nil) -> Self {
        Self(primary: .system(name), fallback: fallback.map(Source.asset))
    }

    static func custom(_ name: String) -> Self {
        Self(primary: .asset(name), fallback: nil)
    }

    /// Injectable availability decision also verifies the previous OS path in unit tests.
    func resolved(supportsNewSymbols: Bool? = nil) -> Source {
        (supportsNewSymbols ?? Self.supportsNewSymbols) ? primary : fallback ?? primary
    }

    private static var supportsNewSymbols: Bool {
        if #available(iOS 27.3, watchOS 27.3, visionOS 27.3, *) {
            return true
        }
        return false
    }
}

/// Renders system and custom symbols in the same icon slot, inheriting the caller's tint.
struct WorkoutSymbolView: View {
    let symbol: WorkoutSymbol
    let size: CGFloat
    var systemScale: CGFloat = 0.75

    var body: some View {
        Group {
            switch symbol.resolved() {
            case .system(let name):
                Image(systemName: name)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size * systemScale)
            case .asset(let name):
                Image("WorkoutSymbols/\(name)")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack {
        WorkoutSymbolView(symbol: .custom("flat"), size: 32)
        WorkoutSymbolView(symbol: .custom("chest-press"), size: 32)
        WorkoutSymbolView(symbol: .system("figure.run"), size: 32)
    }
}
