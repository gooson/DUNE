import SwiftUI

extension AppIconStyle {
    var displayName: String {
        switch self {
        case .interleave: String(localized: "Interleave")
        case .ocean: String(localized: "Ocean Glass")
        case .flow: String(localized: "Negative Flow")
        }
    }

    var previewAssetName: String {
        "AppIconPreview-\(rawValue)-desertWarm"
    }

    func launchBrandAssetName(for theme: AppTheme) -> String {
        "LaunchBrand-\(rawValue)-\(theme.iconAssetTheme.rawValue)"
    }

    var alternateIconName: String? {
        if self == .defaultStyle { return nil }
        return "AppIcon-\(rawValue)-desertWarm"
    }
}

extension AppTheme {
    /// Editions with matching launch palettes share the existing brand assets.
    var iconAssetTheme: AppTheme {
        switch self {
        case .redBreath: .crimsonWake
        case .nacre: .waterLilies
        default: self
        }
    }

    var appIconPaletteName: String {
        switch self {
        case .desertWarm: String(localized: "Coral × Sand")
        case .oceanCool: String(localized: "Mint × Periwinkle")
        case .forestGreen: String(localized: "Sage × Cream")
        case .sakuraCalm: String(localized: "Rose × Plum")
        case .arcticDawn: String(localized: "Ice × Denim")
        case .solarPop: String(localized: "Ultramarine × Coral")
        case .contourAtlas: String(localized: "Moss × Jade")
        case .waterLilies, .nacre: String(localized: "Violet × Mint")
        case .patisserie: String(localized: "Rose × Cream")
        case .crimsonWake: String(localized: "Crimson × Brass")
        case .quietHand: String(localized: "Oxblood × Amber")
        case .redBreath: String(localized: "Crimson × Brass")
        }
    }
}
