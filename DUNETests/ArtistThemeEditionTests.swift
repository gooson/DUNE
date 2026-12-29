import AVFoundation
import SwiftUI
import Synchronization
import Testing
@testable import DUNE

@MainActor
@Suite("Artist theme editions")
struct ArtistThemeEditionTests {
    @Test func maritimeEditionsAreSingleShotAndKeepTheirBannerSubjectsInView() throws {
        for theme in [AppTheme.crimsonWake, .quietHand] {
            let edition = try #require(ArtistThemeEdition.forTheme(theme))
            #expect(edition.playsOnce)
            #expect((0.5...0.8).contains(edition.focalPoint.y))
        }
        #expect(ArtistThemeEdition.forTheme(.oceanCool)?.playsOnce == false)
    }

    @Test func motionRequiresAVisibleActiveSurface() {
        #expect(ArtistThemeBackground.playsMotion(visible: true, phase: .active, reduced: false, lowPower: false))
        #expect(!ArtistThemeBackground.playsMotion(visible: false, phase: .active, reduced: false, lowPower: false))
        #expect(!ArtistThemeBackground.playsMotion(visible: true, phase: .inactive, reduced: false, lowPower: false))
        #expect(!ArtistThemeBackground.playsMotion(visible: true, phase: .background, reduced: false, lowPower: false))
        #expect(!ArtistThemeBackground.playsMotion(visible: true, phase: .active, reduced: true, lowPower: false))
        #expect(!ArtistThemeBackground.playsMotion(visible: true, phase: .active, reduced: false, lowPower: true))
    }

    @Test(arguments: [false, true])
    func maritimeOneShotDoesNotRestartAfterPause(_ reduceMotionPause: Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let theme = AppTheme.quietHand
        let host = UIHostingController(rootView: maritimeBackground(theme: theme, phase: .active, reduced: false))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }

        // The live SwiftUI background must mount the representable before the pause.
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while artistPlayer(in: host.view) == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let firstPlayer = try #require(artistPlayer(in: host.view))
        #expect(firstPlayer.layer is AVPlayerLayer)

        host.rootView = maritimeBackground(
            theme: theme,
            phase: reduceMotionPause ? .active : .inactive,
            reduced: reduceMotionPause
        )
        let pauseDeadline = ContinuousClock.now.advanced(by: .seconds(5))
        while artistPlayer(in: host.view) != nil && ContinuousClock.now < pauseDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(artistPlayer(in: host.view) == nil)
        try await Task.sleep(for: .milliseconds(50))

        host.rootView = maritimeBackground(theme: theme, phase: .active, reduced: false)
        let resumeDeadline = ContinuousClock.now.advanced(by: .milliseconds(300))
        while artistPlayer(in: host.view) == nil && ContinuousClock.now < resumeDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(artistPlayer(in: host.view) == nil,
                "The one-shot must stay consumed after \(reduceMotionPause ? "Reduce Motion" : "scene inactivity")")
    }

    private func maritimeBackground(theme: AppTheme, phase: ScenePhase, reduced: Bool) -> some View {
        TabWaveBackground()
            .environment(\.appTheme, theme)
            .environment(\.scenePhase, phase)
            .environment(\.waveAnimationEnabled, !reduced)
    }

    private func artistPlayer(in view: UIView) -> ArtistPlayerView? {
        if let player = view as? ArtistPlayerView { return player }
        for child in view.subviews {
            if let player = artistPlayer(in: child) { return player }
        }
        return nil
    }

    @Test(arguments: [AppTheme.arcticDawn, .crimsonWake, .quietHand, .redBreath])
    func artworkPlaysSilentlyAndRespectsItsEndBehavior(_ theme: AppTheme) async throws {
        let edition = try #require(ArtistThemeEdition.forTheme(theme))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let view = ArtistPlayerView(frame: host.view.bounds)
        let layer = try #require(view.layer as? AVPlayerLayer)
        let attachments = Mutex(0)
        let observation = layer.observe(\.player, options: .new) { layer, _ in
            if layer.player != nil { attachments.withLock { $0 += 1 } }
        }
        defer { observation.invalidate() }

        view.configure(url: try #require(edition.movieURL), playsOnce: edition.playsOnce)
        host.view.addSubview(view)
        view.removeFromSuperview()
        host.view.addSubview(view)
        defer { view.removeFromSuperview() }

        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while ContinuousClock.now < deadline {
            if layer.isReadyForDisplay, let player = layer.player, player.currentTime().seconds > 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let player = try #require(layer.player)
        #expect(player.disconnectedFromSystemAudio)
        #expect(layer.isReadyForDisplay)
        #expect(player.currentTime().seconds > 0)
        #expect(attachments.withLock { $0 } == 1)
        if edition.playsOnce {
            let duration = try await AVURLAsset(url: try #require(edition.movieURL)).load(.duration)
            while ContinuousClock.now < deadline && player.timeControlStatus != .paused {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(player.timeControlStatus == .paused)
            #expect(abs(player.currentTime().seconds - duration.seconds) < 0.08)
        } else if theme == .redBreath {
            let initialItem = try #require(player.currentItem)
            while ContinuousClock.now < deadline
                && (player.currentItem === initialItem || player.currentTime().seconds <= 0) {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(player.currentItem != nil && player.currentItem !== initialItem)
            #expect(player.currentTime().seconds > 0)
        }
    }

    @Test("Positive score changes and primary actions remain readable on their opaque fills")
    func opaqueSurfaceContrast() {
        for scheme in [ColorScheme.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme

            for theme in AppTheme.allCases {
                let buttonInk = theme.prominentButtonForegroundColor(for: scheme).resolve(in: environment)
                let buttonFill = theme.accentColor.resolve(in: environment)
                #expect(contrast(buttonInk, on: buttonFill) >= 4.5,
                        "\(theme.rawValue) \(scheme): primary action label")

                if ArtistThemeEdition.forTheme(theme) != nil {
                    let palette = ScoreHeroPalette(theme: theme, colorScheme: scheme)
                    let positive = palette.heroPositive.resolve(in: environment)
                    let hero = palette.surface.resolve(in: environment)
                    #expect(contrast(positive, on: hero) >= 4.5,
                            "\(theme.rawValue) \(scheme): positive score change")
                }
            }
        }
    }

    @Test func eachInstalledEditionHasAReadableStillAndSilentLoop() async throws {
        let folder = try #require(Bundle.main.url(forResource: "ArtistEditions", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let keys = Set(files.filter {
            ["json", "jpg", "mp4"].contains($0.pathExtension) && !$0.lastPathComponent.hasPrefix("redBreath-") && !$0.lastPathComponent.hasPrefix("nacre-")
        }
            .map { $0.deletingPathExtension().lastPathComponent })
        for name in keys.sorted() {
            let theme = try #require(AppTheme(rawValue: name))
            let edition = try #require(ArtistThemeEdition.forTheme(theme), "Incomplete edition: \(name)")
            let poster = try #require(edition.poster)
            #expect(poster.size.width > poster.size.height)
            let movie = AVURLAsset(url: try #require(edition.movieURL))
            let videos = try await movie.loadTracks(withMediaType: .video)
            let audio = try await movie.loadTracks(withMediaType: .audio)
            let duration = try await movie.load(.duration)
            #expect(videos.count == 1)
            #expect(audio.isEmpty)
            #expect(duration.seconds >= (edition.playsOnce ? 1.15 : 3))
            if edition.playsOnce { #expect(duration.seconds <= 1.3) }
        }
    }

    @Test func nacreUsesEightDistinctSilentLoops() async throws {
        let edition = try #require(ArtistThemeEdition.forTheme(.nacre))
        #expect(!edition.playsOnce)
        var urls = Set<URL>()
        for preset in [WavePreset.today, .train, .wellness, .life] {
            for scheme in [ColorScheme.light, .dark] {
                let art = edition.artwork(for: preset, scheme: scheme)
                let movie = try #require(art.movieURL)
                #expect(movie.deletingPathExtension() == art.posterURL.deletingPathExtension())
                let asset = AVURLAsset(url: movie)
                let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
                #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
                #expect(try await track.load(.naturalSize) == CGSize(width: 768, height: 512))
                #expect(abs(try await asset.load(.duration).seconds - 3.6) < 0.01)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                let start = try await generator.image(at: .zero).image
                let peak = try await generator.image(at: CMTime(seconds: 0.63, preferredTimescale: 30)).image
                #expect(start.dataProvider?.data != peak.dataProvider?.data)
                let poster = try #require(art.poster)
                #expect(poster.size == CGSize(width: 768, height: 512))
                urls.insert(art.posterURL)
            }
        }
        #expect(urls.count == 8)
    }

    @Test func redBreathResolvesASeparateSilentLoopForEveryTabAndAppearance() async throws {
        let edition = try #require(ArtistThemeEdition.forTheme(.redBreath))
        #expect(!edition.playsOnce)
        let tabs: [(WavePreset, String)] = [
            (.today, "redBreath"), (.train, "redBreath-activity"),
            (.wellness, "redBreath-wellness"), (.life, "redBreath-life")
        ]
        for (tab, name) in tabs {
            for scheme in [ColorScheme.light, .dark] {
                let expected = name + (scheme == .dark ? "-dark" : "")
                let artwork = edition.artwork(for: tab, scheme: scheme)
                let movieURL = try #require(artwork.movieURL)
                let poster = try #require(artwork.poster)
                #expect(artwork.posterURL.lastPathComponent == expected + ".jpg")
                #expect(movieURL.lastPathComponent == expected + ".mp4")
                #expect(abs(poster.size.width / poster.size.height - 2.5) < 0.01)
                let asset = AVURLAsset(url: movieURL)
                #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
                #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
                #expect(try await asset.load(.duration).seconds >= 2.6)
            }
        }
    }

    private func contrast(_ foreground: Color.Resolved, on background: Color.Resolved) -> Float {
        func luminance(_ color: Color.Resolved) -> Float {
            0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        }

        let ink = luminance(foreground)
        let fill = luminance(background)
        return (max(ink, fill) + 0.05) / (min(ink, fill) + 0.05)
    }
}
