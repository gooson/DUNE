import AVFoundation
import SwiftUI
import UIKit

private struct ArtistTabPlaybackVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// A retained tab or a pushed route may still have a mounted root backdrop.
    var artistTabPlaybackVisible: Bool {
        get { self[ArtistTabPlaybackVisibleKey.self] }
        set { self[ArtistTabPlaybackVisibleKey.self] = newValue }
    }
}

struct ArtistThemeBackground: View {
    enum Placement { case tab, detail, sheet }

    let edition: ArtistThemeEdition
    let placement: Placement

    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.waveReducedMotion) private var reducedMotion
    @Environment(\.wavePreset) private var tabPreset
    @Environment(\.artistTabPlaybackVisible) private var tabPlaybackVisible
    @State private var visible = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var oneShotConsumed = false

    static func playsMotion(visible: Bool, phase: ScenePhase, reduced: Bool, lowPower: Bool) -> Bool {
        visible && phase == .active && !reduced && !lowPower
    }

    var body: some View {
        let ground = edition.ground(for: scheme)
        let stencil = edition.theme == .redBreath
        let preset: WavePreset = placement == .tab ? tabPreset : .today
        let artwork = edition.artwork(for: preset, scheme: scheme)
        let placementAllowsMotion = stencil ? placement == .tab && tabPlaybackVisible : placement != .sheet
        GeometryReader { proxy in
            let maximum: CGFloat = switch placement {
            case .tab: 228
            case .detail: 197
            case .sheet: 132
            }
            let height = min(proxy.size.height, maximum, max(118, proxy.size.width * 0.47))
            let art = edition.artworkLayout(in: CGSize(width: proxy.size.width, height: height), preset: preset)
            ZStack(alignment: .top) {
                ground
                ZStack {
                    if let image = artwork.poster {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: art.size.width, height: art.size.height).clipped()
                            .offset(art.offset)
                    }
                    // A sheet can share the window with a still-visible animated tab.
                    if placementAllowsMotion, (!edition.playsOnce || !oneShotConsumed),
                       Self.playsMotion(visible: visible, phase: scenePhase, reduced: reducedMotion, lowPower: lowPower),
                       let movieURL = artwork.movieURL {
                        ArtistMotionPlayer(url: movieURL, playsOnce: edition.playsOnce)
                            .frame(width: art.size.width, height: art.size.height)
                            .offset(art.offset)
                    }
                }
                .frame(width: proxy.size.width, height: height)
                .clipped()
                .opacity(scheme == .dark ? 0.70 : 0.96)
                .overlay {
                    // Keep the artwork continuous behind the title and the content.
                    LinearGradient(stops: [
                        .init(color: ground.opacity(0.32), location: 0),
                        .init(color: ground.opacity(0.12), location: 0.4),
                        .init(color: ground.opacity(0.32), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .clear, location: placement == .tab ? 0.69 : 0.80),
                        .init(color: ground, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .overlay {
                    if stencil {
                        LinearGradient(stops: [
                            .init(color: ground.opacity(0.90), location: 0.04),
                            .init(color: ground.opacity(0.63), location: 0.43),
                            .init(color: .clear, location: 0.81)
                        ], startPoint: .leading, endPoint: .trailing)
                    } else if edition.playsOnce && scheme == .light && placement != .sheet {
                        // The large navigation title crosses the darkest part of both paintings.
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.41),
                            .init(color: ground.opacity(0.54), location: 0.71),
                            .init(color: ground.opacity(0.54), location: 0.84),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                        .mask {
                            LinearGradient(stops: [
                                .init(color: .black, location: 0.32),
                                .init(color: .black.opacity(0.85), location: 0.58),
                                .init(color: .clear, location: 0.88)
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                }
                .clipped()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            if edition.playsOnce { oneShotConsumed = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if edition.playsOnce && phase != .active && visible { oneShotConsumed = true }
        }
        .onChange(of: reducedMotion) { _, reduced in
            if edition.playsOnce && reduced && visible { oneShotConsumed = true }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            if edition.playsOnce && lowPower && visible { oneShotConsumed = true }
        }
    }

}

/// Only the decorative artwork is video. A poster under the transparent layer
/// remains available during the first decode and in static previews.
private struct ArtistMotionPlayer: UIViewRepresentable {
    let url: URL
    let playsOnce: Bool

    func makeUIView(context: Context) -> ArtistPlayerView { ArtistPlayerView() }
    func updateUIView(_ view: ArtistPlayerView, context: Context) { view.configure(url: url, playsOnce: playsOnce) }
    static func dismantleUIView(_ view: ArtistPlayerView, coordinator: ()) { view.stop() }
}

final class ArtistPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var movieLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    private var url: URL?
    private var player: AVPlayer?
    private var looper: AVPlayerLooper?
    private var readyObservation: NSKeyValueObservation?
    private var playsOnce = false

    func configure(url: URL, playsOnce: Bool = false) {
        if self.url != url || self.playsOnce != playsOnce {
            stop()
            self.url = url
            self.playsOnce = playsOnce
        }
        startIfVisible()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop() } else { startIfVisible() }
    }

    private func startIfVisible() {
        guard window != nil, player == nil, let url else { return }
        let player: AVPlayer = playsOnce ? AVPlayer(playerItem: AVPlayerItem(url: url)) : AVQueuePlayer()
        player.isMuted = true
        if playsOnce { player.actionAtItemEnd = .pause }
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        self.player = player
        // Muting alone still lets playback activate the shared audio session.
        player.setDisconnectedFromSystemAudio(true) { [weak self, weak player] in
            Task { @MainActor in
                guard let self, let player, self.player === player else { return }
                self.startPlayback(player: player, url: url)
            }
        }
    }

    private func startPlayback(player: AVPlayer, url: URL) {
        guard let movieLayer else { return }
        isUserInteractionEnabled = false
        isOpaque = false
        movieLayer.opacity = 0
        movieLayer.videoGravity = .resizeAspectFill
        movieLayer.player = player
        if let queue = player as? AVQueuePlayer {
            looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
        }
        readyObservation = movieLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let layer = self?.movieLayer, layer.isReadyForDisplay else { return }
                layer.opacity = 1
            }
        }
        player.play()
    }

    func stop() {
        readyObservation = nil
        player?.pause()
        looper?.disableLooping()
        looper = nil
        movieLayer?.player = nil
        (player as? AVQueuePlayer)?.removeAllItems()
        player = nil
    }
}
