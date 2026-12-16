import SwiftUI

struct TabLayoutEditor: View {
    let current: TabLayout
    let active: AppSection
    let onCancel: () -> Void
    let onSave: (TabLayout) -> Void

    @State private var draft: TabLayout
    @Environment(\.appTheme) private var theme

    init(current: TabLayout, active: AppSection, onCancel: @escaping () -> Void, onSave: @escaping (TabLayout) -> Void) {
        self.current = current
        self.active = active
        self.onCancel = onCancel
        self.onSave = onSave
        _draft = State(initialValue: current)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                HStack {
                    Button("Cancel", action: onCancel)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("settings-tab-layout-cancel")
                    Spacer()
                    Button("Save") { onSave(draft) }
                        .frame(minHeight: 44)
                        .fontWeight(.semibold)
                        .disabled(draft == current)
                        .accessibilityIdentifier("settings-tab-layout-save")
                }

                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Visible Tabs").font(.headline).accessibilityAddTraits(.isHeader)
                    Button("Restore Default Layout") { draft = .standard }
                        .frame(minHeight: 44, alignment: .leading)
                        .disabled(draft == .standard)
                        .accessibilityIdentifier("settings-tab-layout-reset")
                    StandardCard {
                        VStack(spacing: 0) {
                            ForEach(draft.visible) { section in
                                if section != .today { Divider() }
                                visibleRow(section)
                            }
                        }
                    }
                }

                if !draft.hidden.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Hidden Tabs").font(.headline).accessibilityAddTraits(.isHeader)
                        StandardCard {
                            VStack(spacing: 0) {
                                ForEach(draft.hidden) { section in
                                    Button { draft.show(section) } label: {
                                        HStack {
                                            sectionLabel(section)
                                            Spacer(minLength: DS.Spacing.sm)
                                            Text("Show Tab")
                                        }
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .accessibilityIdentifier("settings-tab-layout-show-\(section.rawValue)")
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Layout After Saving").font(.headline).accessibilityAddTraits(.isHeader)
                    StandardCard {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: DS.Spacing.lg) {
                                ForEach(draft.visible) { previewLabel($0) }
                            }
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                ForEach(draft.visible) { previewLabel($0) }
                            }
                        }
                    }
                    if draft.shortcut(for: active) != active {
                        Text("Saving this layout opens Today.")
                            .font(.footnote)
                    }
                    Text("Open hidden tabs from Settings. Your records stay in each section.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 560)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Color.surfacePrimary)
        .tint(theme.accentColor)
    }

    private func visibleRow(_ section: AppSection) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                sectionLabel(section)
                Spacer(minLength: DS.Spacing.xxs)
                rowActions(section)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                sectionLabel(section)
                rowActions(section)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
    }

    @ViewBuilder
    private func rowActions(_ section: AppSection) -> some View {
        if section == .today {
            Text("Fixed First").font(.footnote).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 0) {
                moveButton(section, offset: -1)
                moveButton(section, offset: 1)
                Button("Hide Tab") { draft.hide(section) }
                    .font(.subheadline)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(Text("Hide \(section.title)"))
                    .accessibilityIdentifier("settings-tab-layout-hide-\(section.rawValue)")
            }
        }
    }

    private func moveButton(_ section: AppSection, offset: Int) -> some View {
        let up = offset < 0
        return Button { draft.move(section, by: offset) } label: {
            Image(systemName: up ? "arrow.up" : "arrow.down")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(up ? Text("Move \(section.title) up") : Text("Move \(section.title) down"))
        .accessibilityIdentifier("settings-tab-layout-\(up ? "up" : "down")-\(section.rawValue)")
        .disabled(!draft.canMove(section, by: offset))
    }

    private func sectionLabel(_ section: AppSection) -> some View {
        Label {
            Text(verbatim: section.title)
                .font(.body.weight(.medium))
        } icon: {
            Image(systemName: section.icon)
                .foregroundStyle(theme.accentColor)
                .accessibilityHidden(true)
        }
    }

    private func previewLabel(_ section: AppSection) -> some View {
        let selected = section == draft.shortcut(for: active)
        return VStack(spacing: DS.Spacing.xxs) {
            Image(systemName: section.icon).accessibilityHidden(true)
            Text(verbatim: section.title).font(.caption).fixedSize()
            Capsule()
                .fill(selected ? theme.accentColor : .clear)
                .frame(width: 14, height: 2)
        }
        .foregroundStyle(selected ? theme.accentColor : .secondary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
