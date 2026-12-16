import SwiftUI

/// Body diagram with recovery/volume coloring — front and back side by side.
/// Segmented picker to switch between Recovery and Volume modes.
/// Uses original outline + muscle paths from react-native-body-highlighter (MIT).
struct MuscleRecoveryMapView: View {
    let fatigueStates: [MuscleFatigueState]
    var isExpanded: Bool = false
    var recoverySummaryStates: [MuscleFatigueState]? = nil
    var modeSelection: Binding<MapMode>? = nil
    var selectedMuscle: MuscleGroup? = nil
    var showsUnrecordedSets = false
    var detailRecovery: A03MuscleRecoveryCard? = nil
    let onMuscleSelected: (MuscleGroup) -> Void

    // MARK: - Mode

    enum MapMode: Int, CaseIterable {
        case recovery
        case volume

        var label: String {
            switch self {
            case .recovery: String(localized: "Recovery")
            case .volume: String(localized: "Sets")
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var mode: MapMode = .recovery
    @State private var showingRecoveryInfoSheet = false
    @State private var showingVolumeInfoSheet = false

    private var selectedMode: MapMode { modeSelection?.wrappedValue ?? mode }
    // The detail card uses an opaque dark surface in every app appearance.
    private var mapColorScheme: ColorScheme { detailRecovery == nil ? colorScheme : .dark }

    var body: some View {
        VStack(spacing: DS.Spacing.md) {
            headerSection
            if let detailRecovery {
                if dynamicTypeSize >= .xxLarge {
                    stackedRecovery(detailRecovery)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: DS.Spacing.sm) {
                            recoveryStatus(detailRecovery)
                                .frame(minWidth: 132, maxWidth: .infinity, alignment: .leading)
                            bodyDiagramSection
                                .frame(minWidth: 140, maxWidth: .infinity)
                        }
                        stackedRecovery(detailRecovery)
                    }
                }
                detailRecovery.expandedEvidence
            } else {
                bodyDiagramSection
            }
            if selectedMuscle != nil {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(subtitle)
                    if selectedMode == .recovery || showsUnrecordedSets {
                        Label("Gray areas have insufficient records", systemImage: "circle.dotted")
                    }
                    if selectedMode == .volume {
                        Text("Weekly sets are adjusted for supporting muscles.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.colorScheme, mapColorScheme)
        .animation(.easeInOut(duration: 0.3), value: selectedMode)
        .sheet(isPresented: $showingRecoveryInfoSheet) {
            FatigueAlgorithmSheet()
        }
        .sheet(isPresented: $showingVolumeInfoSheet) {
            VolumeAlgorithmSheet()
        }
    }

    private func stackedRecovery(_ detailRecovery: A03MuscleRecoveryCard) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            recoveryStatus(detailRecovery)
            bodyDiagramSection
        }
    }

    private func recoveryStatus(_ detailRecovery: A03MuscleRecoveryCard) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            detailRecovery
            legendRow
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            HStack {
            if let selectedMuscle {
                musclePicker(selectedMuscle)
            } else {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .contentTransition(.numericText())
            }

            Button {
                switch selectedMode {
                case .recovery: showingRecoveryInfoSheet = true
                case .volume: showingVolumeInfoSheet = true
                }
            } label: {
                Image(systemName: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("activity-muscle-map-algorithm-info")
            .accessibilityLabel("About Muscle Map")

            Spacer()
            }

            if detailRecovery != nil {
                HStack(spacing: DS.Spacing.sm) {
                    ForEach(MapMode.allCases, id: \.rawValue) { candidate in
                        Button {
                            (modeSelection ?? $mode).wrappedValue = candidate
                        } label: {
                            VStack(spacing: 4) {
                                Text(candidate.label)
                                    .font(.subheadline.weight(selectedMode == candidate ? .semibold : .regular))
                                Rectangle()
                                    .fill(selectedMode == candidate ? Color.primary : Color.clear)
                                    .frame(height: 2)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedMode == candidate ? .isSelected : [])
                        .accessibilityIdentifier("a03-map-mode-\(candidate.rawValue)")
                    }
                }
                .accessibilityIdentifier("activity-muscle-map-mode")
            } else {
                Picker("Mode", selection: modeSelection ?? $mode) {
                    ForEach(MapMode.allCases, id: \.rawValue) { m in
                        Text(m.label).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("activity-muscle-map-mode")
                .frame(maxWidth: dynamicTypeSize >= .xxLarge ? .infinity : 160)
            }
        }
    }

    private var subtitle: String {
        switch selectedMode {
        case .recovery:
            let states = recoverySummaryStates ?? fatigueStates
            let total = states.count
            let ready = states.filter(\.isRecovered).count
            guard total > 0 else { return String(localized: "Start training to track recovery") }
            if ready == total { return String(localized: "All \(total) muscle groups ready") }
            return String(localized: "\(ready)/\(total) muscle groups ready")
        case .volume:
            let trainedCount = fatigueStates.filter { $0.weeklyVolume > 0 }.count
            guard trainedCount > 0 else { return String(localized: "Start recording workouts to see volume") }
            return String(localized: "\(trainedCount) muscles trained this week")
        }
    }

    private func musclePicker(_ selected: MuscleGroup) -> some View {
        Menu {
            ForEach(MuscleGroup.allCases) { muscle in
                Button {
                    onMuscleSelected(muscle)
                } label: {
                    if selected == muscle {
                        Label(muscle.displayName, systemImage: "checkmark")
                    } else {
                        Text(muscle.displayName)
                    }
                }
                .accessibilityIdentifier("a03-muscle-option-\(muscle.rawValue)")
            }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Text(selected.displayName).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .tint(.primary)
        .accessibilityValue(selected.displayName)
        .accessibilityIdentifier("a03-muscle-picker")
    }

    // MARK: - Body Diagram

    private var bodyDiagramSection: some View {
        let maxDiagramWidth: CGFloat = detailRecovery == nil || sizeClass == .regular ? (isExpanded ? 220 : 120) : 120
        let byMuscle = Dictionary(fatigueStates.map { ($0.muscle, $0) }, uniquingKeysWith: { _, last in last })

        return VStack(spacing: DS.Spacing.sm) {
            HStack(spacing: detailRecovery == nil ? DS.Spacing.sm : DS.Spacing.xxs) {
                ForEach([true, false], id: \.self) { isFront in
                    VStack(spacing: DS.Spacing.xs) {
                        if selectedMuscle != nil {
                            (isFront ? Text("Front of Body") : Text("Back of Body"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        bodyDiagram(isFront: isFront, byMuscle: byMuscle)
                    }
                    .frame(maxWidth: maxDiagramWidth)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            if detailRecovery == nil { legendRow }
        }
    }

    private func bodyDiagram(isFront: Bool, byMuscle: [MuscleGroup: MuscleFatigueState]) -> some View {
        let parts = isFront ? MuscleMapData.svgFrontParts : MuscleMapData.svgBackParts
        let outlineShape = isFront ? MuscleMapData.frontOutlineShape : MuscleMapData.backOutlineShape
        // Original renders at 200x400 (1:2 aspect)
        let aspectRatio: CGFloat = 200.0 / 400.0

        return GeometryReader { geo in
            let size = geo.size
            // Center body content using outline's actual bounding box
            let outlineBounds = outlineShape.path(
                in: CGRect(origin: .zero, size: size)
            ).boundingRect
            let centerOffsetX = (size.width - outlineBounds.width) / 2 - outlineBounds.minX

            ZStack {
                // Body outline from original SVG
                outlineShape
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1.5)
                    .frame(width: size.width, height: size.height)

                // Muscle parts with mode-dependent coloring
                ForEach(parts) { part in
                    Button {
                        onMuscleSelected(part.muscle)
                    } label: {
                        let colors = muscleColors(state: byMuscle[part.muscle])
                        let isSelected = selectedMuscle == part.muscle
                        part.shape
                            .fill(colors.fill)
                            .overlay {
                                part.shape
                                    .stroke(isSelected ? Color.primary : colors.stroke, lineWidth: isSelected ? 2 : 0.5)
                            }
                            .frame(width: size.width, height: size.height)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(muscleLabel(part.muscle, isFront: isFront))
                    .accessibilityValue(muscleValue(state: byMuscle[part.muscle]))
                    .accessibilityAddTraits(selectedMuscle == part.muscle ? .isSelected : [])
                    .accessibilityIdentifier(
                        "musclemap-body-\(isFront ? "front" : "back")-\(part.muscle.rawValue)"
                    )
                }
            }
            .frame(width: size.width, height: size.height)
            .offset(x: centerOffsetX)
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .frame(maxHeight: isExpanded ? expandedDiagramHeight : 240)
        .clipped()
    }

    private func muscleLabel(_ muscle: MuscleGroup, isFront: Bool) -> Text {
        guard detailRecovery != nil else { return Text(muscle.displayName) }
        return isFront
            ? Text("\(muscle.displayName), front of body")
            : Text("\(muscle.displayName), back of body")
    }

    private var expandedDiagramHeight: CGFloat {
        if detailRecovery != nil && dynamicTypeSize < .xxLarge && sizeClass != .regular { return 220 }
        return selectedMuscle != nil && sizeClass != .regular ? 328 : 400
    }

    // MARK: - Legend

    @ViewBuilder
    private var legendRow: some View {
        switch selectedMode {
        case .recovery:
            FatigueLegendView(onTap: { showingRecoveryInfoSheet = true })
                .accessibilityIdentifier("activity-muscle-map-legend-recovery")
        case .volume:
            VolumeLegendView(onTap: { showingVolumeInfoSheet = true })
                .accessibilityIdentifier("activity-muscle-map-legend-sets")
        }
    }

    // MARK: - Colors (mode-dependent)

    private func muscleColors(state: MuscleFatigueState?) -> (fill: Color, stroke: Color) {
        switch selectedMode {
        case .recovery:
            let level = state?.fatigueLevel ?? .noData
            return (level.color(for: mapColorScheme), level.strokeColor(for: mapColorScheme))
        case .volume:
            let sets = state?.weeklyVolume ?? 0
            if showsUnrecordedSets && sets == 0 {
                return (FatigueLevel.noData.color(for: mapColorScheme), FatigueLevel.noData.strokeColor(for: mapColorScheme))
            }
            let intensity = VolumeIntensity.from(sets: sets)
            return (intensity.color, intensity.strokeColor)
        }
    }

    private func muscleValue(state: MuscleFatigueState?) -> String {
        switch selectedMode {
        case .recovery:
            (state?.fatigueLevel ?? .noData).displayName
        case .volume:
            if showsUnrecordedSets && (state?.weeklyVolume ?? 0) == 0 {
                String(localized: "No Data")
            } else {
                String(localized: "\(state?.weeklyVolume ?? 0) sets")
            }
        }
    }
}
