import SwiftUI

/// The 2027 originals remain intact. Later editions use the persisted recipe to
/// rebuild the plate, material, composition and engraved constellation together.
struct SeasonalMissionArtworkView: View {
    let assetName: String
    let year: Int
    var seed: UInt64 = 0
    var frameVariant: Int = 0
    var paletteVariant: Int = 0
    var surfaceVariant: Int = 0
    var compositionVariant: Int = 0
    var isMuted = false
    var astraAssetName: String?

    init(occurrence: SeasonalMissionOccurrence, isMuted: Bool = false, artworkVersion: Int? = nil) {
        let recipe = SeasonalMissionArtwork(eventID: occurrence.definition.id, year: occurrence.year,
                                           version: artworkVersion ?? occurrence.artwork.version)
        self.assetName = occurrence.definition.assetName
        self.year = occurrence.year
        self.seed = recipe.seed
        self.frameVariant = recipe.frameVariant
        self.paletteVariant = recipe.paletteVariant
        self.surfaceVariant = recipe.surfaceVariant
        self.compositionVariant = recipe.compositionVariant
        self.isMuted = isMuted
        if recipe.version == 2 { astraAssetName = SeasonalMissionArtwork.astraAsset(eventID: occurrence.definition.id, year: occurrence.year) }
    }

    init(
        assetName: String, year: Int, seed: UInt64 = 0,
        frameVariant: Int = 0, paletteVariant: Int = 0,
        surfaceVariant: Int = 0, compositionVariant: Int = 0,
        isMuted: Bool = false
    ) {
        self.assetName = assetName
        self.year = year
        self.seed = seed
        self.frameVariant = frameVariant
        self.paletteVariant = paletteVariant
        self.surfaceVariant = surfaceVariant
        self.compositionVariant = compositionVariant
        self.isMuted = isMuted
    }

    var body: some View {
        Group {
            if let astraAssetName {
                Image(astraAssetName).resizable().scaledToFit()
            } else if year == 2027 {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
            } else {
                annualEdition
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .saturation(isMuted ? 0.12 : 1)
        .opacity(isMuted ? 0.46 : 1)
        .accessibilityHidden(true)
    }

    private var annualEdition: some View {
        let palette = SeasonalMissionMetalPalette.all[Int(paletteVariant.magnitude % UInt(SeasonalMissionMetalPalette.all.count))]
        let plate = SeasonalMissionPlate(variant: frameVariant)
        return GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                plate.fill(palette.metal)
                    .shadow(color: .black.opacity(0.25), radius: side * 0.025, y: side * 0.025)
                plate.scale(0.93).fill(palette.dark)
                plate.scale(0.9).stroke(palette.highlight, lineWidth: max(1, side * 0.006))
                plate.scale(0.85).fill(palette.enamel)
                SeasonalMissionEngraving(seed: seed, surface: surfaceVariant)
                    .stroke(palette.highlight.opacity(0.35), lineWidth: max(0.5, side * 0.003))
                    .clipShape(plate.scale(0.82))
                composition(side: side, palette: palette)
                VStack {
                    Spacer()
                    Text(verbatim: "DUNE · \(year)")
                        .font(.system(size: side * 0.035, weight: .semibold, design: .rounded))
                        .tracking(side * 0.007)
                        .foregroundStyle(palette.highlight)
                        .padding(.bottom, side * 0.135)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func composition(side: CGFloat, palette: SeasonalMissionMetalPalette) -> some View {
        let variant = compositionVariant.magnitude % 5
        let offset: CGFloat = variant == 1 ? -0.06 : variant == 2 ? 0.04 : variant == 4 ? 0.02 : 0
        ZStack {
            if variant == 4 {
                HStack {
                    Image(systemName: "sparkle")
                    Spacer()
                    Image(systemName: "sparkle")
                }
                .font(.system(size: side * 0.09))
                .foregroundStyle(palette.highlight)
                .frame(width: side * 0.66)
            }
            if variant == 0 || variant == 2 {
                Ellipse()
                    .stroke(palette.highlight.opacity(0.8), lineWidth: side * 0.018)
                    .frame(width: side * 0.64, height: side * 0.34)
                    .rotationEffect(.degrees(variant == 0 ? -24 : 24))
            } else {
                SeasonalMissionPlate(variant: frameVariant + 2)
                    .stroke(palette.highlight.opacity(0.7), lineWidth: side * 0.012)
                    .frame(width: side * 0.63, height: side * 0.7)
            }
            // Extract only the event's central sculpture. The old plate and its
            // engraved year are outside this crop, never reused as a new edition.
            Image(assetName)
                .resizable()
                .scaledToFit()
                .scaleEffect(2.3)
                .frame(width: side * 0.37, height: side * 0.37)
                .clipShape(Circle())
                .overlay(Circle().stroke(palette.highlight, lineWidth: side * 0.008))
                .offset(y: side * offset)
            VStack(spacing: side * 0.04) {
                Image(systemName: variant == 3 ? "sparkle" : "sun.max.fill")
                    .font(.system(size: side * 0.065))
                    .foregroundStyle(palette.highlight)
                Spacer()
                SeasonalMissionPlate(variant: frameVariant + 1)
                    .fill(palette.metal)
                    .frame(width: side * 0.11, height: side * 0.1)
            }
            .frame(height: side * 0.64)
        }
    }
}

private struct SeasonalMissionMetalPalette {
    let highlight: Color
    let dark: Color
    let metal: LinearGradient
    let enamel: LinearGradient

    private init(light: Color, middle: Color, dark: Color) {
        highlight = light
        self.dark = dark
        metal = LinearGradient(colors: [light, middle, light, dark, middle], startPoint: .topLeading, endPoint: .bottomTrailing)
        enamel = LinearGradient(colors: [middle.opacity(0.8), dark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let all: [Self] = [
        .init(light: Color("WorkoutMedalHighlight"), middle: Color("WorkoutMedalGold"), dark: Color("WorkoutMedalShadow")),
        .init(light: .white, middle: DS.Color.steps, dark: .indigo),
        .init(light: .white, middle: DS.Color.sleep, dark: .black),
        .init(light: Color("WorkoutMedalHighlight"), middle: DS.Color.heartRate, dark: Color("WorkoutMedalShadow")),
        .init(light: .white, middle: DS.Color.activity, dark: .black),
        .init(light: Color("WorkoutMedalHighlight"), middle: DS.Color.rhr, dark: .indigo),
        .init(light: .white, middle: DS.Color.fitness, dark: Color("WorkoutMedalShadow"))
    ]
}

private struct SeasonalMissionPlate: Shape {
    private let points: [CGPoint]

    init(variant: Int) {
        let kind = Int(variant.magnitude % 6)
        let sides = [6, 8, 5, 10, 12, 16][kind]
        points = (0..<sides).map { index in
            let angle = Double(index) / Double(sides) * .pi * 2 - .pi / 2
            let radius = kind == 4 && index.isMultiple(of: 2) ? 0.39 : 0.45
            return CGPoint(x: 0.5 + cos(angle) * radius, y: 0.5 + sin(angle) * radius)
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: rect.minX + first.x * rect.width, y: rect.minY + first.y * rect.height))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height))
        }
        path.closeSubpath()
        return path
    }
}

private struct SeasonalMissionEngraving: Shape {
    private let lines: [(CGPoint, CGPoint)]

    init(seed: UInt64, surface: Int) {
        let phase = Double(seed % 19) / 100
        let kind = surface.magnitude % 4
        lines = (0..<(kind == 3 ? 36 : 18)).map { index in
            let position = Double(index % 18) / 18 + phase
            if kind == 2 || (kind == 3 && index >= 18) {
                return (CGPoint(x: position, y: 0), CGPoint(x: position - 0.14, y: 1))
            }
            return (CGPoint(x: 0, y: position), CGPoint(x: 1, y: position - (kind == 0 ? 0.28 : 0)))
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (start, end) in lines {
            path.move(to: CGPoint(x: rect.minX + start.x * rect.width, y: rect.minY + start.y * rect.height))
            path.addLine(to: CGPoint(x: rect.minX + end.x * rect.width, y: rect.minY + end.y * rect.height))
        }
        return path
    }
}
