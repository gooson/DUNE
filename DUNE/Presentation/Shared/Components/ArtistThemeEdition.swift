import SwiftUI
import UIKit

/// Each edition has a palette and a default still and silent movie.
@MainActor
struct ArtistThemeEdition {
    let theme: AppTheme
    let posterURL: URL
    let movieURL: URL?
    private let palette: Palette

    @MainActor
    struct Artwork {
        let posterURL: URL
        let movieURL: URL?

        var poster: UIImage? { ArtistThemeEdition.cachedPoster(at: posterURL) }
    }

    static func forTheme(_ theme: AppTheme) -> Self? { editions[theme] }

    private static let editions: [AppTheme: Self] = Dictionary(uniqueKeysWithValues: AppTheme.allCases.compactMap { theme in
        let folder = "ArtistEditions"
        let name = theme.rawValue
        guard let json = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: folder),
              let poster = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: folder),
              let data = try? Data(contentsOf: json),
              let palette = try? JSONDecoder().decode(Palette.self, from: data) else { return nil }
        let movie = Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: folder)
        guard theme == .nacre || movie != nil else { return nil }
        return (theme, Self(theme: theme, posterURL: poster, movieURL: movie, palette: palette))
    })

    private struct Pigment: Decodable {
        let color: Color

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let hex = try container.decode(String.self)
            guard hex.count == 7, hex.first == "#", let rgb = UInt32(hex.dropFirst(), radix: 16) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected #RRGGBB")
            }
            color = Color(.sRGB, red: Double(rgb >> 16) / 255,
                          green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
        }
    }

    private struct Appearance: Decodable {
        let ground, surface, ink, accent, rim: Pigment
    }

    private struct Palette: Decodable {
        let light, dark: Appearance
        let hero, highlight: Pigment
        let raisedEdge: Bool?
    }

    private func appearance(_ scheme: ColorScheme) -> Appearance {
        scheme == .dark ? palette.dark : palette.light
    }

    var hero: Color { theme == .nacre ? Color("NacreHero") : palette.hero.color }
    var highlight: Color { theme == .nacre ? Color("NacreHighlight") : palette.highlight.color }
    var heroInk: Color { theme == .nacre ? Color("NacreInk") : Color(red: 1.0, green: 0.977, blue: 0.945) }
    var hasRaisedEdge: Bool { palette.raisedEdge == true }
    /// The maritime studies have a beginning and a held final cel. Earlier editions remain loops.
    var playsOnce: Bool { theme == .crimsonWake || theme == .quietHand }
    var focalPoint: CGPoint {
        switch theme {
        case .crimsonWake: CGPoint(x: 0.54, y: 0.76)
        case .quietHand: CGPoint(x: 0.53, y: 0.78)
        default: CGPoint(x: 0.5, y: 0.5)
        }
    }

    func artwork(for preset: WavePreset, scheme: ColorScheme) -> Artwork {
        guard usesTabArtwork else { return Artwork(posterURL: posterURL, movieURL: movieURL) }
        let key = Self.tabAssetName(theme: theme, for: preset, scheme: scheme)
        return Self.tabArtwork[key] ?? Artwork(posterURL: posterURL, movieURL: nil)
    }

    private static let tabThemes: Set<AppTheme> = [.redBreath, .nacre]
    var usesTabArtwork: Bool { Self.tabThemes.contains(theme) }

    private static func tabAssetName(theme: AppTheme, for preset: WavePreset, scheme: ColorScheme) -> String {
        let tabSuffix = switch preset {
        case .today: ""
        case .train: "-activity"
        case .wellness: "-wellness"
        case .life: "-life"
        }
        return theme.rawValue + tabSuffix + (scheme == .dark ? "-dark" : "")
    }

    private static let tabArtwork: [String: Artwork] = {
        var artwork: [String: Artwork] = [:]
        for theme in tabThemes {
            for preset in [WavePreset.today, .train, .wellness, .life] {
                for scheme in [ColorScheme.light, .dark] {
                    let name = tabAssetName(theme: theme, for: preset, scheme: scheme)
                    let folder = "ArtistEditions"
                    guard let poster = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: folder) else {
                        continue
                    }
                    let movie = Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: folder)
                    artwork[name] = Artwork(posterURL: poster, movieURL: movie)
                }
            }
        }
        return artwork
    }()

    /// Use the same framing in the settings gallery, preview, and live title backdrop.
    func artworkLayout(in viewport: CGSize, preset: WavePreset = .today, compact: Bool = false) -> (size: CGSize, offset: CGSize) {
        if theme == .nacre {
            let width = min(viewport.width * (compact ? 0.33 : 0.72), viewport.height * 1.5)
            let size = CGSize(width: width, height: width / 1.5)
            return (size, CGSize(width: (viewport.width - width) / 2 - viewport.width * 0.025,
                                 height: (viewport.height - size.height) * 0.3))
        }
        guard playsOnce || theme == .redBreath else { return (viewport, .zero) }
        let aspect: CGFloat = theme == .redBreath ? 2.5 : 1.5
        let focus: CGPoint
        if theme == .redBreath {
            focus = switch preset {
            case .today: CGPoint(x: 0.66, y: 0.5)
            case .train: CGPoint(x: 0.61, y: 0.5)
            case .wellness: CGPoint(x: 0.65, y: 0.5)
            case .life: CGPoint(x: 1, y: 0.5)
            }
        } else {
            focus = focalPoint
        }
        let width = max(viewport.width, viewport.height * aspect)
        let size = CGSize(width: width, height: width / aspect)
        let offset = CGSize(width: (0.5 - focus.x) * (size.width - viewport.width),
                            height: (0.5 - focus.y) * (size.height - viewport.height))
        return (size, offset)
    }
    func ground(for scheme: ColorScheme) -> Color { appearance(scheme).ground.color }
    func surface(for scheme: ColorScheme) -> Color { appearance(scheme).surface.color }
    func ink(for scheme: ColorScheme) -> Color { appearance(scheme).ink.color }
    func accent(for scheme: ColorScheme) -> Color { appearance(scheme).accent.color }
    func rim(for scheme: ColorScheme) -> Color { appearance(scheme).rim.color }

    private static let posters = NSCache<NSURL, UIImage>()
    var poster: UIImage? { Self.cachedPoster(at: posterURL) }

    private static func cachedPoster(at url: URL) -> UIImage? {
        let key = url as NSURL
        if let cached = Self.posters.object(forKey: key) { return cached }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        Self.posters.setObject(image, forKey: key)
        return image
    }
}
