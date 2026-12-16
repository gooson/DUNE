import SwiftUI

/// The shortcuts shown on this device. An omitted section still has a navigation root.
struct TabLayout: Equatable {
    static let storageKey = "com.dune.app.tabLayout"
    static let standard = TabLayout(visible: AppSection.allCases)

    private(set) var visible: [AppSection]

    init(visible: [AppSection]) {
        var seen: Set<AppSection> = [.today]
        self.visible = [.today] + visible.filter { seen.insert($0).inserted }
    }

    init(storedValue: String) {
        let sections = storedValue.split(separator: ",").compactMap { AppSection(rawValue: String($0)) }
        self = sections.contains(.today) ? TabLayout(visible: sections) : .standard
    }

    var storedValue: String { visible.map(\.rawValue).joined(separator: ",") }
    var hidden: [AppSection] { AppSection.allCases.filter { !visible.contains($0) } }

    mutating func hide(_ section: AppSection) {
        guard section != .today else { return }
        visible.removeAll { $0 == section }
    }

    mutating func show(_ section: AppSection) {
        guard !visible.contains(section) else { return }
        visible.append(section)
    }

    func canMove(_ section: AppSection, by offset: Int) -> Bool {
        guard let index = visible.firstIndex(of: section), index > 0 else { return false }
        let destination = index + offset
        return destination > 0 && visible.indices.contains(destination)
    }

    mutating func move(_ section: AppSection, by offset: Int) {
        guard canMove(section, by: offset), let index = visible.firstIndex(of: section) else { return }
        visible.swapAt(index, index + offset)
    }

    func shortcut(for section: AppSection) -> AppSection {
        visible.contains(section) ? section : .today
    }
}

struct TabSettingsActions {
    var layout: TabLayout
    var section: AppSection
    var openSettings: () -> Void
    var saveLayout: (TabLayout) -> Void
    var openHidden: (AppSection) -> Void
    var finishTheme: () -> Void
}

extension EnvironmentValues {
    @Entry var tabSettingsActions: TabSettingsActions? = nil
}
