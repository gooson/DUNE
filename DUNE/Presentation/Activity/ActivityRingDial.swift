import SwiftUI

/// The approved enamel face is static. Only the unfilled tracks and current positions depend on HealthKit.
struct ActivityRingPalette {
    let enamel: [Color]
    let ink: [Color]
    let face: Color

    init(_ theme: AppTheme, scheme: ColorScheme) {
        let colors: (String, String, String)
        switch theme {
        case .desertWarm: colors = ("f49562 f5c46b ffe8b9", "a33f21 85520a 725536", "322016")
        case .oceanCool: colors = ("769def 42cfcb b4f2ec", "2f549f 00716f 276773", "0c2538")
        case .forestGreen: colors = ("70bf90 b9d37a efd69e", "1d6843 526a19 785515", "11291e")
        case .sakuraCalm: colors = ("ec82a7 fcb69e f6d9e8", "a32a59 9f4828 804468", "391e2c")
        case .arcticDawn: colors = ("afa5ff 6dc1fa a6efd9", "5f4f9d 24669e 186855", "111e39")
        case .solarPop: colors = ("fd8a4b ffda56 85b4ed", "a33f0b 795504 2e5b98", "322030")
        case .contourAtlas: colors = ("e1a859 d0da81 7dc8a5", "925614 63661c 2a684d", "23271b")
        case .waterLilies: colors = ("8bd5ae 99afe9 efa5d5", "226451 425a9b 8e3d79", "192834")
        case .patisserie: colors = ("f695aa ffd79c 93dcc6", "a83858 825118 226654", "372435")
        case .crimsonWake: colors = ("fa7365 e7c189 7ec7da", "ac342b 7b581c 236579", "0d202b")
        case .quietHand: colors = ("e86355 f5a451 f2d5ac", "a5322f 924708 725433", "29130f")
        case .nacre: colors = ("9aded0 c2b7e7 e9ce9d", "106d69 675488 896025", "0c1515")
        case .redBreath: colors = ("f66752 d8b184 f5efe1", "af2c23 7e512c 49413b", "211e1b")
        }
        enamel = colors.0.split(separator: " ").map { Color(hex: String($0)) ?? .primary }
        ink = scheme == .light ? colors.1.split(separator: " ").map { Color(hex: String($0)) ?? .primary } : enamel
        face = Color(hex: colors.2) ?? .black
    }
}

struct ActivityRingDial: View {
    let day: ActivityRingDay?
    var large = false
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = ActivityRingPalette(theme, scheme: scheme)
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let rect = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            guard let day else {
                context.stroke(Path(ellipseIn: rect.insetBy(dx: side * 0.1, dy: side * 0.1)),
                               with: .color(.secondary), style: StrokeStyle(lineWidth: side * 0.04, dash: [side * 0.06]))
                context.fill(Path(CGRect(x: center.x - side * 0.14, y: center.y - 1, width: side * 0.28, height: 2)),
                             with: .color(.secondary))
                return
            }
            if large {
                context.draw(Image("ActivityDial-\(theme.rawValue)"), in: rect)
            } else {
                context.fill(Path(ellipseIn: rect), with: .color(palette.face))
            }
            for (index, reading) in day.readings.enumerated() {
                let radius = side * (large ? [0.429, 0.315, 0.202][index] : [0.43, 0.305, 0.18][index])
                let width = side * (large ? 0.087 : 0.093)
                let progress = min(1, reading?.fraction ?? 0)
                let color = palette.enamel[index]
                let base = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                  width: radius * 2, height: radius * 2))
                if !large || progress < 1 || theme == .nacre {
                    context.stroke(base, with: .color(palette.face), lineWidth: width + (large ? side * 0.013 : 0))
                    context.stroke(base, with: .color(color.opacity(0.22)), lineWidth: width)
                }
                guard let reading else {
                    context.stroke(base, with: .color(.white.opacity(0.66)),
                                   style: StrokeStyle(lineWidth: width * 0.5, dash: [side * 0.04, side * 0.06]))
                    continue
                }
                let fraction = reading.fraction
                guard fraction > 0 else { continue }
                let angle = Angle.degrees(360 * fraction.truncatingRemainder(dividingBy: 1) - 90)
                var arc = Path()
                arc.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: angle, clockwise: false)
                if !large || progress < 1 || theme == .nacre {
                    context.stroke(progress == 1 ? base : arc, with: .color(color),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                if large {
                    if fraction > 1 {
                        context.stroke(arc, with: .color(.white.opacity(0.7)),
                                       style: StrokeStyle(lineWidth: side * 0.0115, lineCap: .round))
                    }
                    let tip = CGPoint(x: center.x + radius * cos(angle.radians), y: center.y + radius * sin(angle.radians))
                    let edge = side * 0.063
                    let marker = CGRect(x: tip.x - edge / 2, y: tip.y - edge / 2, width: edge, height: edge)
                    context.fill(Path(ellipseIn: marker), with: .color(palette.face))
                    context.stroke(Path(ellipseIn: marker), with: .color(.white), lineWidth: side * 0.005)
                    context.fill(Path(ellipseIn: marker.insetBy(dx: edge * 0.2, dy: edge * 0.2)), with: .color(color))
                }
            }
            if day.paused {
                context.draw(Image(systemName: "pause.circle.fill"), in: rect.insetBy(dx: side * 0.34, dy: side * 0.34))
            } else if !large && day.complete {
                let mark = rect.insetBy(dx: side * 0.445, dy: side * 0.445)
                context.fill(Path(ellipseIn: mark), with: .color(palette.enamel[1]))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
