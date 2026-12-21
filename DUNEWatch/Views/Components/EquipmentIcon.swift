import SwiftUI

/// Equipment-only display, with an optional exercise ID for exercise rows.
struct EquipmentIconView: View {
    private let symbol: WorkoutSymbol
    private let size: CGFloat
    @Environment(\.appTheme) private var theme

    init(equipment: String?, size: CGFloat, exerciseID: String? = nil) {
        self.size = size
        self.symbol = exerciseID.map { WorkoutSymbolCatalog.exercise(id: $0, equipment: equipment) }
            ?? WorkoutSymbolCatalog.equipment(equipment)
    }

    var body: some View {
        WorkoutSymbolView(symbol: symbol, size: size)
            .foregroundStyle(theme.sandColor)
    }
}
