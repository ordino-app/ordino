import Testing

@testable import LayoutEngine

@Suite struct WindowMatchingTests {
    @Test func withoutTitlesSlotsTakeWindowsInOrder() {
        #expect(WindowMatching.assign(slotTitles: [nil, nil], windowTitles: ["a", "b", "c"]) == [0, 1])
    }

    @Test func matchingTitleWinsOverOrder() {
        // Front window is "Mail", but slot 0 was saved for "Docs".
        let r = WindowMatching.assign(slotTitles: ["Docs", "Mail"], windowTitles: ["Mail", "Docs"])
        #expect(r == [1, 0])
    }

    @Test func unmatchedSlotsFillFromTheRestInOrder() {
        let r = WindowMatching.assign(
            slotTitles: ["gone", "Docs", nil], windowTitles: ["front", "Docs", "back"])
        #expect(r == [0, 1, 2])
    }

    @Test func tooFewWindowsLeavesSlotsEmpty() {
        #expect(WindowMatching.assign(slotTitles: ["x", "y", "z"], windowTitles: ["y"]) == [nil, 0, nil])
    }

    @Test func eachWindowIsUsedOnceEvenWithDuplicateTitles() {
        let r = WindowMatching.assign(slotTitles: ["Untitled", "Untitled"], windowTitles: ["Untitled", "Untitled"])
        #expect(r == [0, 1])
    }

    @Test func emptyTitlesNeverMatch() {
        let r = WindowMatching.assign(slotTitles: ["", "B"], windowTitles: ["B", ""])
        #expect(r == [1, 0])
    }

    @Test func noSlots() {
        #expect(WindowMatching.assign(slotTitles: [], windowTitles: ["a"]).isEmpty)
    }
}
