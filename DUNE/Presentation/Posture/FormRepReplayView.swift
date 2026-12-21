#if !os(visionOS)
import AVFoundation
import Combine
import SwiftUI

struct FormRepReplayView: View {
    let report: FormVideoReport
    let videoURL: URL?
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedNumber: Int
    @State private var time: TimeInterval
    @State private var player = AVPlayer()
    @State private var playing = false
    @State private var scrubbing = false
    @State private var rate: Float = 1
    @State private var showSkeleton = true
    @State private var showPath = false
    private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(report: FormVideoReport, videoURL: URL?, initialRep: Int) {
        self.report = report
        self.videoURL = videoURL
        _selectedNumber = State(initialValue: initialRep)
        _time = State(initialValue: report.repetitions.first(where: { $0.number == initialRep })?.bottom ?? 0)
    }

    private var rep: FormVideoRep? { report.repetitions.first { $0.number == selectedNumber } }
    private var currentFrame: FormVideoFrame? {
        guard let frame = report.frames.min(by: { abs($0.time - time) < abs($1.time - time) }),
              abs(frame.time - time) <= 0.25 else { return nil }
        return frame
    }

    var body: some View {
        GeometryReader { viewport in
        ScrollView {
            let wide = viewport.size.width >= 760 && !dynamicTypeSize.isAccessibilitySize
            let layout = wide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.lg))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.lg))
            layout {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if videoURL != nil { replayPanel(wide: wide); playbackControls }
                    else {
                        StandardCard {
                            Label("Video was not retained", systemImage: "film.slash")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityIdentifier("form-replay-no-video")
                    }
                    repPicker
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let rep { repDetails(rep).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 940)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("form-replay-screen")
        }
        .background { DetailWaveBackground() }
        .navigationTitle("Repetition Replay")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let videoURL else { return }
            player.replaceCurrentItem(with: AVPlayerItem(url: videoURL))
            seek(time)
        }
        .onDisappear { player.pause(); playing = false; player.replaceCurrentItem(with: nil) }
        .onReceive(clock) { _ in
            guard playing, !scrubbing else { return }
            let position = player.currentTime().seconds
            guard position.isFinite else { return }
            time = min(position, report.duration)
            if let activeRep = report.repetitions.first(where: { $0.start <= time && $0.end >= time }) { selectedNumber = activeRep.number }
            if time >= report.duration - 0.05 || player.currentItem?.status == .failed { playing = false; player.pause() }
        }
    }

    private func replayPanel(wide: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            FormPlayerSurface(player: player)
            if let currentFrame {
                FormReplayOverlay(frame: currentFrame, path: showPath ? report.frames.filter { $0.time <= time } : [], showSkeleton: showSkeleton)
                    .allowsHitTesting(false)
            }
            HStack(spacing: DS.Spacing.sm) {
                Button { showSkeleton.toggle() } label: {
                    Image(systemName: "figure.stand").padding(DS.Spacing.md).background(.black.opacity(0.7), in: Circle())
                }
                .accessibilityLabel("Skeleton overlay")
                .accessibilityAddTraits(showSkeleton ? .isSelected : [])
                .accessibilityIdentifier("form-replay-skeleton")
                Button { showPath.toggle() } label: {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").padding(DS.Spacing.md).background(.black.opacity(0.7), in: Circle())
                }
                .accessibilityLabel("Barbell path")
                .accessibilityAddTraits(showPath ? .isSelected : [])
                .accessibilityIdentifier("form-replay-path-toggle")
                .disabled(!report.frames.contains { $0.barbellCenter != nil })
            }
            .tint(.white)
            .padding(DS.Spacing.sm)
        }
        .frame(height: wide ? 420 : 320)
        .background(.black)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private var playbackControls: some View {
        VStack(spacing: DS.Spacing.sm) {
            Slider(value: Binding(get: { time }, set: { seek($0) }), in: 0...max(0.01, report.duration), onEditingChanged: { scrubbing = $0 })
                .accessibilityLabel("Video position")
                .accessibilityIdentifier("form-replay-scrubber")
            HStack {
                Text(formNumber(time, digits: 2) + " s").font(.caption.monospacedDigit()).accessibilityIdentifier("form-replay-position")
                Spacer()
                Text(formNumber(report.duration) + " s").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: DS.Spacing.lg) {
                Button { rate = rate == 1 ? 0.5 : 1; if playing { player.rate = rate } } label: {
                    Text(rate == 1 ? "1×" : "0.5×").font(.headline).frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Playback speed")
                .accessibilityValue(rate == 1 ? "1×" : "0.5×")
                .accessibilityIdentifier("form-replay-rate")
                Button { seek(time - 0.1) } label: { Image(systemName: "backward.frame.fill").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Previous frame")
                    .accessibilityIdentifier("form-replay-previous")
                Button(action: togglePlayback) {
                    Image(systemName: playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 46))
                        .frame(minWidth: 48, minHeight: 48)
                }
                .accessibilityLabel(playing ? Text("Pause") : Text("Play"))
                .accessibilityIdentifier("form-replay-play")
                Button { seek(time + 0.1) } label: { Image(systemName: "forward.frame.fill").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Next frame")
                    .accessibilityIdentifier("form-replay-next")
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accentColor)
        }
    }

    private var repPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Spacing.sm) {
                ForEach(report.repetitions) { item in
                    Button {
                        selectedNumber = item.number
                        seek(item.bottom, updateRep: false)
                    } label: {
                        VStack(spacing: DS.Spacing.xs) {
                            Text("Rep \(item.number)").font(.caption)
                            Text(item.score.map(String.init) ?? "—").font(.title2.bold().monospacedDigit())
                        }
                        .padding(DS.Spacing.md)
                        .frame(minWidth: 82, minHeight: 60)
                        .background(theme.accentColor.opacity(selectedNumber == item.number ? 0.19 : 0.06), in: RoundedRectangle(cornerRadius: DS.Radius.md))
                        .overlay { RoundedRectangle(cornerRadius: DS.Radius.md).strokeBorder(selectedNumber == item.number ? theme.accentColor : .clear) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedNumber == item.number ? .isSelected : [])
                    .accessibilityIdentifier("form-replay-rep-\(item.number)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func repDetails(_ item: FormVideoRep) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            Text("Rep \(item.number)").font(DS.Typography.sectionTitle).accessibilityIdentifier("form-replay-selected-rep")
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Movement Phases").font(.headline)
                    phaseRow("Start of Rep", at: item.start, id: "form-replay-start")
                    Divider()
                    phaseRow("Bottom Position", at: item.bottom, id: "form-replay-bottom")
                    Divider()
                    phaseRow("Top Position", at: item.peak, id: "form-replay-top")
                    Divider()
                    phaseRow("End of Rep", at: item.end, id: "form-replay-end")
                    Divider()
                    valueRow("Raising time", value: item.raisingDuration.map { formNumber($0) + " s" })
                    valueRow("Lowering time", value: item.loweringDuration.map { formNumber($0) + " s" })
                    valueRow("Holding time", value: item.holdingDuration.map { formNumber($0) + " s" })
                    valueRow("Range of motion", value: item.rangeOfMotionDegrees.map { formNumber($0, digits: 0) + "°" })
                    valueRow("Average ascent speed", value: item.meanVelocity.map { formNumber($0, digits: 2) + " m/s" })
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Text("Form Checkpoints").font(.headline)
                    ForEach(Array(item.checkpoints.enumerated()), id: \.offset) { _, checkpoint in
                        HStack(alignment: .top) {
                            Image(systemName: checkpoint.isScored == false && checkpoint.status != .unmeasurable ? "ruler" : statusIcon(checkpoint.status))
                                .foregroundStyle(checkpoint.isScored == false ? .secondary : statusColor(checkpoint.status))
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(LocalizedStringKey(checkpoint.name)).font(.subheadline.bold())
                                Text(checkpoint.isScored == false && checkpoint.status != .unmeasurable ? LocalizedStringKey("Measured") : checkpointLabel(checkpoint.status))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Text(angleRange(checkpoint)).font(.subheadline.monospacedDigit())
                        }
                    }
                    let visibleRatio = (item.coverage * 100).rounded(.towardZero) / 100
                    Text("Visible observations: \(visibleRatio.formatted(.percent.precision(.fractionLength(0))))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func phaseRow(_ title: LocalizedStringKey, at time: TimeInterval, id: String) -> some View {
        Button { seek(time) } label: {
            HStack { Image(systemName: "play"); Text(title); Spacer(); Text(formNumber(time, digits: 2) + " s").monospacedDigit() }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(videoURL == nil)
        .accessibilityIdentifier(id)
    }

    private func valueRow(_ title: LocalizedStringKey, value: String?) -> some View {
        HStack(alignment: .firstTextBaseline) { Text(title).foregroundStyle(.secondary); Spacer(); Text(value ?? "—").monospacedDigit() }
            .font(.subheadline)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(value == nil ? Text("Unable to measure") : Text(value ?? ""))
    }

    private func togglePlayback() {
        if playing { player.pause(); playing = false }
        else {
            if time >= report.duration - 0.05 { seek(0) }
            player.rate = rate
            playing = true
        }
    }

    private func seek(_ position: TimeInterval, updateRep: Bool = true) {
        time = min(max(0, position), report.duration)
        if updateRep, let activeRep = report.repetitions.first(where: { $0.start <= time && $0.end >= time }) { selectedNumber = activeRep.number }
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func angleRange(_ checkpoint: FormVideoCheckpoint) -> String {
        guard let min = checkpoint.minimumDegrees, let max = checkpoint.maximumDegrees, checkpoint.status != .unmeasurable else { return "—" }
        return formNumber(min, digits: 0) + "–" + formNumber(max, digits: 0) + "°"
    }

    private func statusIcon(_ status: PostureStatus) -> String {
        switch status {
        case .normal: "checkmark.circle.fill"
        case .caution, .warning: "exclamationmark.circle.fill"
        case .unmeasurable: "minus.circle"
        }
    }

    private func statusColor(_ status: PostureStatus) -> Color {
        switch status {
        case .normal: DS.Color.positive
        case .caution, .warning: DS.Color.caution
        case .unmeasurable: .secondary
        }
    }

    private func checkpointLabel(_ status: PostureStatus) -> LocalizedStringKey {
        switch status {
        case .normal: "Within target range"
        case .caution: "Near target range"
        case .warning: "Review this movement"
        case .unmeasurable: "Unable to measure"
        }
    }
}

private struct FormPlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) { uiView.playerLayer.player = player }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

private struct FormReplayOverlay: View {
    let frame: FormVideoFrame
    let path: [FormVideoFrame]
    let showSkeleton: Bool
    private static let connections = [
        ("leftShoulder", "rightShoulder"), ("leftShoulder", "leftElbow"), ("leftElbow", "leftWrist"),
        ("rightShoulder", "rightElbow"), ("rightElbow", "rightWrist"),
        ("leftShoulder", "leftHip"), ("rightShoulder", "rightHip"), ("leftHip", "rightHip"),
        ("leftHip", "leftKnee"), ("leftKnee", "leftAnkle"), ("rightHip", "rightKnee"), ("rightKnee", "rightAnkle")
    ]

    var body: some View {
        Canvas { context, size in
            let rect = formVideoRect(imageSize: frame.imageSize, in: size)
            if showSkeleton {
                for (a, b) in Self.connections {
                    guard let first = frame.keypoints[a], let second = frame.keypoints[b] else { continue }
                    var line = Path(); line.move(to: formVideoPoint(first, rect)); line.addLine(to: formVideoPoint(second, rect))
                    context.stroke(line, with: .color(.cyan), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                for joint in frame.keypoints.values {
                    let point = formVideoPoint(joint, rect)
                    let dot = Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
                    context.fill(dot, with: .color(.white)); context.stroke(dot, with: .color(.cyan), lineWidth: 1.5)
                }
            }
            if !path.isEmpty { context.stroke(formBarbellPath(path, rect: rect), with: .color(.orange), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [4, 4])) }
        }
        .accessibilityHidden(true)
    }
}

struct FormBarbellTraceView: View {
    let frames: [FormVideoFrame]
    @Environment(\.appTheme) private var theme

    var body: some View {
        Canvas { context, size in
            guard let frame = frames.first else { return }
            let rect = formVideoRect(imageSize: frame.imageSize, in: size).insetBy(dx: 6, dy: 6)
            for index in 1..<5 {
                var line = Path()
                let y = rect.minY + rect.height * CGFloat(index) / 5
                line.move(to: CGPoint(x: rect.minX, y: y)); line.addLine(to: CGPoint(x: rect.maxX, y: y))
                context.stroke(line, with: .color(.secondary.opacity(0.25)), lineWidth: 0.8)
            }
            context.stroke(formBarbellPath(frames, rect: rect), with: .color(theme.accentColor), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .accessibilityLabel("Tracked barbell path")
    }
}

private func formBarbellPath(_ frames: [FormVideoFrame], rect: CGRect) -> Path {
    var path = Path()
    var drawing = false
    for frame in frames {
        guard let center = frame.barbellCenter else { drawing = false; continue }
        let point = formVideoPoint(center, rect)
        if drawing { path.addLine(to: point) } else { path.move(to: point); drawing = true }
    }
    return path
}

private func formVideoRect(imageSize: CGSize, in size: CGSize) -> CGRect {
    guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: size) }
    let scale = min(size.width / imageSize.width, size.height / imageSize.height)
    let width = imageSize.width * scale, height = imageSize.height * scale
    return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
}

private func formVideoPoint(_ point: CGPoint, _ rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + (1 - point.y) * rect.height)
}

struct FormBarbellCalibrationSheet: View {
    let videoURL: URL
    let onCalibrated: (FormBarbellCalibration) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var region: CGRect?
    @State private var diameterCentimeters = 45.0
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    Text("Drag around the visible weight plate in the first frame.").font(.subheadline)
                    if let image {
                        GeometryReader { proxy in
                            let rect = formVideoRect(imageSize: image.size, in: proxy.size)
                            ZStack {
                                Image(uiImage: image).resizable().scaledToFit()
                                if let region {
                                    Rectangle().strokeBorder(.yellow, lineWidth: 2)
                                        .frame(width: region.width * rect.width, height: region.height * rect.height)
                                        .position(formVideoPoint(CGPoint(x: region.midX, y: region.midY), rect))
                                }
                            }
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .contentShape(Rectangle())
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 3)
                                    .onChanged { value in
                                        select(from: value.startLocation, to: value.location, rect: rect)
                                    }
                                    .onEnded { value in
                                        select(from: value.startLocation, to: value.location, rect: rect)
                                    }
                            )
                            .accessibilityLabel("Select the weight plate")
                            .accessibilityIdentifier("form-calibration-region")
                        }
                        .frame(height: 320)
                        .background(.black)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
                    } else if failed { Text("Could not open the video") }
                    else { ProgressView() }
                    LabeledContent("Actual plate diameter") {
                        TextField("cm", value: $diameterCentimeters, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .frame(maxWidth: 90).textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("form-calibration-diameter")
                        Text("cm").foregroundStyle(.secondary)
                    }
                    Text("A fixed camera and a plate of known diameter allow an estimate of movement in the image plane.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(DS.Spacing.lg)
            }
            .navigationTitle("Calibrate Barbell")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        guard let region else { return }
                        onCalibrated(FormBarbellCalibration(region: region, diameterMeters: diameterCentimeters / 100))
                    }
                    .disabled(!isValid)
                    .accessibilityIdentifier("form-calibration-apply")
                }
            }
            .task {
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: videoURL))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 1200, height: 1200)
                do { image = UIImage(cgImage: try await generator.image(at: .zero).image) }
                catch { failed = true }
            }
        }
    }

    private var isValid: Bool {
        guard let region, region.width >= 0.015, region.height >= 0.015, diameterCentimeters.isFinite else { return false }
        return (1...200).contains(diameterCentimeters)
    }

    private func select(from start: CGPoint, to end: CGPoint, rect: CGRect) {
        guard rect.width > 0, rect.height > 0 else { return }
        let x1 = min(max((start.x - rect.minX) / rect.width, 0), 1)
        let x2 = min(max((end.x - rect.minX) / rect.width, 0), 1)
        let y1 = 1 - min(max((start.y - rect.minY) / rect.height, 0), 1)
        let y2 = 1 - min(max((end.y - rect.minY) / rect.height, 0), 1)
        region = CGRect(x: min(x1, x2), y: min(y1, y2), width: abs(x1 - x2), height: abs(y1 - y2))
    }
}
#endif
