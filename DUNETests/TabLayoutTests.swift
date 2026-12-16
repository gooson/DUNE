import Testing
@testable import DUNE

@Suite("Tab layout")
struct TabLayoutTests {
    @Test func preservesDistinctSavedShortcutsAndPinsToday() {
        let layout = TabLayout(storedValue: "life,today,train,life,obsolete")
        #expect(layout.visible == [.today, .life, .train])
        #expect(layout.hidden == [.wellness])
        #expect(TabLayout(storedValue: layout.storedValue) == layout)
    }

    @Test func defaultsWhenStorageIsAbsentOrInvalid() {
        #expect(TabLayout(storedValue: "") == .standard)
        #expect(TabLayout(storedValue: "invalid,train") == .standard)
    }

    @Test func optionalShortcutsCanAllBeHiddenAndReopenedIndependently() {
        var layout = TabLayout.standard
        for section in AppSection.allCases { layout.hide(section) }
        #expect(layout.visible == [.today])
        #expect(layout.hidden == [.train, .wellness, .life])
        #expect(layout.shortcut(for: .wellness) == .today)
        #expect(TabLayout(storedValue: layout.storedValue) == layout)
        layout.show(.wellness)
        layout.show(.wellness)
        #expect(layout.visible == [.today, .wellness])
        #expect(layout.shortcut(for: .wellness) == .wellness)
    }

    @Test func movesRespectThePinnedAndTrailingBounds() {
        var layout = TabLayout.standard
        layout.move(.today, by: 1)
        layout.move(.train, by: -1)
        layout.move(.life, by: 1)
        #expect(layout == .standard)
        layout.move(.life, by: -1)
        #expect(layout.visible == [.today, .train, .life, .wellness])
        layout.move(.train, by: 1)
        #expect(layout.visible == [.today, .life, .train, .wellness])
    }
}
