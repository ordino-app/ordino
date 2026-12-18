import Geometry
import Testing

@testable import LayoutEngine

private let engine = LayoutEngine()

/// Layout choices fit the display's orientation: no layout offered whose windows would be slivers.
@Suite("Orientation")
struct OrientationTests {
    /// Long side / short side of the slots of an even split (columns or rows).
    private func sliverAspect(_ layout: LayoutID, count n: Int, area: Rect) -> Double? {
        let p = LayoutPreferences()
        let a = area.inset(by: p.outerPadding)
        let g = p.gap * Double(n - 1)
        let w: Double
        let h: Double
        switch layout {
        case .columns: (w, h) = ((a.w - g) / Double(n), a.h)
        case .rows: (w, h) = (a.w, (a.h - g) / Double(n))
        default: return nil
        }
        return max(w, h) / min(w, h)
    }

    @Test func portraitThreeWindowsOffersNoColumns() {
        #expect(engine.candidates(count: 3, area: Fixture.portrait) == [.rows, .masterStack])
    }

    @Test func landscapeThreeWindowsOffersNoRows() {
        #expect(engine.candidates(count: 3, area: Fixture.external) == [.masterStack, .columns])
        #expect(engine.candidates(count: 3, area: Fixture.laptop) == [.masterStack, .columns])
    }

    @Test func ultrawideThreeWindowsOffersNoRows() {
        #expect(engine.candidates(count: 3, area: Fixture.ultrawide) == [.columns, .masterStack])
    }

    @Test func twoWindowsSideBySideStayOnPortrait() {
        // 2 columns on 1440 pt are ~710 pt wide: narrow but usable, so still offered.
        #expect(engine.candidates(count: 2, area: Fixture.portrait) == [.rows, .columns])
    }

    @Test func noAlternativeIsASliverOnAnyDisplay() {
        for (name, area) in Fixture.displays {
            for n in 2...9 {
                for layout in engine.candidates(count: n, area: area).dropFirst() {
                    if let aspect = sliverAspect(layout, count: n, area: area) {
                        #expect(aspect <= LayoutPreferences().maxEvenSplitAspect, "\(name) \(n) \(layout)")
                    }
                }
            }
        }
    }

    @Test func alternativesAreReallyDifferent() {
        for (name, area) in Fixture.displays {
            for n in 2...9 {
                let windows = Fixture.windows(n, in: area)
                var seen: [Set<Rect>: LayoutID] = [:]
                for layout in engine.candidates(count: n, area: area) {
                    let frames = Set(
                        engine.plan(LayoutContext(area: area, windows: windows), layout: layout)?.frames.values
                            .map { Rect(x: $0.x.rounded(), y: $0.y.rounded(), w: $0.w.rounded(), h: $0.h.rounded()) }
                            ?? [])
                    #expect(
                        seen[frames] == nil, "\(name) \(n): \(layout) looks like \(seen[frames].map { "\($0)" } ?? "")")
                    seen[frames] = layout
                }
            }
        }
    }

    /// Distinct column x positions and row y positions of a plan.
    private func shape(_ n: Int, _ area: Rect, _ layout: LayoutID) throws -> (xs: [Int: Int], widths: Set<Int>) {
        let plan = try #require(
            engine.plan(LayoutContext(area: area, windows: Fixture.windows(n, in: area)), layout: layout))
        var perColumn: [Int: Int] = [:]
        for f in plan.frames.values { perColumn[Int(f.x.rounded()), default: 0] += 1 }
        return (perColumn, Set(plan.frames.values.map { Int($0.w.rounded()) }))
    }

    @Test func portraitGridIsTheLandscapeGridTurned() throws {
        // 6 windows: 3x2 on landscape, 2 columns of 3 on portrait.
        #expect(try shape(6, Fixture.portrait, .grid).xs.values.sorted() == [3, 3])
        #expect(try shape(6, Fixture.external, .grid).xs.values.sorted() == [2, 2, 2])
        // 5 windows: columns of 3 + 2 on portrait, never a cell across the whole width.
        let five = try shape(5, Fixture.portrait, .grid)
        #expect(five.xs.values.sorted() == [2, 3])
        #expect(five.widths.allSatisfy { Double($0) < Fixture.portrait.w * 0.6 })
        // 4 windows: 2x2 on both.
        #expect(try shape(4, Fixture.portrait, .grid).xs.values.sorted() == [2, 2])
    }

    @Test func masterIsOnTopOnPortrait() throws {
        let windows = Fixture.windows(3, in: Fixture.portrait)
        let plan = try #require(
            engine.plan(LayoutContext(area: Fixture.portrait, windows: windows), layout: .masterStack))
        let master = try #require(plan.frames[1])
        #expect(plan.frames.values.allSatisfy { $0.y >= master.y })
        #expect(master.w > Fixture.portrait.w * 0.9)
    }

    @Test func masterIsOnTheLeftOnLandscape() throws {
        let windows = Fixture.windows(3, in: Fixture.external)
        let plan = try #require(
            engine.plan(LayoutContext(area: Fixture.external, windows: windows), layout: .masterStack))
        let master = try #require(plan.frames[1])
        #expect(plan.frames.values.allSatisfy { $0.x >= master.x })
        #expect(master.h > Fixture.external.h * 0.9)
    }

    @Test func anExplicitlyRequestedLayoutIsStillHonoured() throws {
        let windows = Fixture.windows(3, in: Fixture.portrait)
        let plan = try #require(
            engine.plan(LayoutContext(area: Fixture.portrait, windows: windows), layout: .columns))
        #expect(plan.layout == .columns)
    }
}
