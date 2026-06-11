import CoreGraphics
import Testing
@testable import Tatami

@Suite struct MasonryLayoutTests {
    private func calculate(
        _ items: [MasonryLayout<String>.Item],
        width: CGFloat,
        columns: Int = 2,
        spacing: CGFloat = 0,
        clamp: ClosedRange<Double>? = nil
    ) -> MasonryLayout<String> {
        MasonryLayout<String>.calculate(
            items: items,
            containerWidth: width,
            columns: .fixed(columns),
            spacing: spacing,
            clampRatio: clamp
        )
    }

    @Test func emptyItemsProduceEmptyLayout() {
        let layout = self.calculate([], width: 300)
        #expect(layout.entries.isEmpty)
        #expect(layout.contentHeight == 0)
    }

    @Test func zeroWidthProducesEmptyLayout() {
        let layout = self.calculate([.init(id: "a", ratio: 1.0)], width: 0)
        #expect(layout.entries.isEmpty)
        #expect(layout.contentHeight == 0)
    }

    @Test func singleItemFillsColumnWidthAndDerivesHeightFromRatio() {
        // 2 columns, width 210, spacing 10 → columnWidth = (210 - 10) / 2 = 100
        // ratio 2.0 → height = 100 / 2 = 50
        let layout = self.calculate([.init(id: "a", ratio: 2.0)], width: 210, columns: 2, spacing: 10)
        #expect(layout.entries.count == 1)
        #expect(layout.entries[0].frame == CGRect(x: 0, y: 0, width: 100, height: 50))
        #expect(layout.contentHeight == 50)
    }

    @Test func itemsFlowToShortestColumn() {
        // 2 columns, width 200, spacing 0 → columnWidth 100
        // a: ratio 1.0 → h 100 → col 0 (y 0)
        // b: ratio 2.0 → h 50  → col 1 (y 0)
        // c: ratio 1.0 → h 100 → col 1 is shorter (50 < 100) → x 100, y 50
        let layout = self.calculate(
            [.init(id: "a", ratio: 1.0), .init(id: "b", ratio: 2.0), .init(id: "c", ratio: 1.0)],
            width: 200,
            columns: 2
        )
        #expect(layout.entries[2].frame == CGRect(x: 100, y: 50, width: 100, height: 100))
        #expect(layout.contentHeight == 150)
    }

    @Test func verticalSpacingSeparatesStackedItems() {
        // 1 column, width 100, spacing 10
        // a: ratio 1.0 → frame (0, 0, 100, 100)
        // b: ratio 1.0 → y = 100 + 10 = 110
        let layout = self.calculate(
            [.init(id: "a", ratio: 1.0), .init(id: "b", ratio: 1.0)],
            width: 100,
            columns: 1,
            spacing: 10
        )
        #expect(layout.entries[1].frame == CGRect(x: 0, y: 110, width: 100, height: 100))
        #expect(layout.contentHeight == 210)
    }

    @Test func tieBreaksToLeftmostColumn() {
        // 2 columns, equal heights after a and b → c goes back to column 0.
        let layout = self.calculate(
            [.init(id: "a", ratio: 1.0), .init(id: "b", ratio: 1.0), .init(id: "c", ratio: 1.0)],
            width: 200,
            columns: 2
        )
        #expect(layout.entries[2].frame.minX == 0)
    }

    @Test func ratioIsClampedToConfiguredBand() {
        let clamp = (9.0 / 16.0)...(16.0 / 9.0)
        let layout = self.calculate(
            [.init(id: "wide", ratio: 21.0 / 9.0), .init(id: "tall", ratio: 0.2)],
            width: 100,
            columns: 1,
            clamp: clamp
        )
        #expect(layout.entries[0].ratio == 16.0 / 9.0)
        #expect(layout.entries[1].ratio == 9.0 / 16.0)
    }

    @Test func ratioIsNotClampedWithoutBand() {
        let layout = self.calculate([.init(id: "wide", ratio: 21.0 / 9.0)], width: 100, columns: 1)
        #expect(layout.entries[0].ratio == 21.0 / 9.0)
    }

    @Test func invalidRatioFallsBackToSquare() {
        let layout = self.calculate(
            [.init(id: "zero", ratio: 0), .init(id: "negative", ratio: -2), .init(id: "nan", ratio: .nan)],
            width: 100,
            columns: 1
        )
        for entry in layout.entries {
            #expect(entry.ratio == 1.0)
        }
    }

    @Test func entriesPreserveSourceOrderAndOriginalIndex() {
        let layout = self.calculate(
            [.init(id: "a", ratio: 1.0), .init(id: "b", ratio: 0.5), .init(id: "c", ratio: 2.0)],
            width: 300,
            columns: 3
        )
        #expect(layout.entries.map(\.id) == ["a", "b", "c"])
        #expect(layout.entries.map(\.index) == [0, 1, 2])
    }

    @Test func intersectionQueryReturnsOnlyOverlappingEntries() {
        // 1 column, width 100, spacing 0, four square items stacked at y 0/100/200/300.
        let layout = self.calculate(
            [.init(id: "a", ratio: 1.0), .init(id: "b", ratio: 1.0), .init(id: "c", ratio: 1.0), .init(id: "d", ratio: 1.0)],
            width: 100,
            columns: 1
        )
        // Window y 150..<350 overlaps b (partially), c (fully), d (partially).
        let visible = layout.entries(intersecting: CGRect(x: 0, y: 150, width: 100, height: 200))
        #expect(visible.map(\.id) == ["b", "c", "d"])
    }

    @Test func intersectionQueryWithDisjointRectIsEmpty() {
        let layout = self.calculate([.init(id: "a", ratio: 1.0)], width: 100, columns: 1)
        let visible = layout.entries(intersecting: CGRect(x: 0, y: 500, width: 100, height: 100))
        #expect(visible.isEmpty)
    }
}
