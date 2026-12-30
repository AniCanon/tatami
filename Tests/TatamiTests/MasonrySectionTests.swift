import CoreGraphics
import Testing
@testable import Tatami

@Suite struct MasonrySectionTests {
    private typealias Layout = MasonryLayout<Int>

    private func section(_ ids: Range<Int>, height: CGFloat = 20) -> Layout.Section {
        Layout.Section(items: ids.map { Layout.Item(id: $0, ratio: 1) }, headerHeight: height)
    }

    private func calculate(_ sections: [Layout.Section], from layout: Layout = .empty) -> Layout {
        layout.updating(
            sections: sections, containerWidth: 210, columns: .fixed(2),
            spacing: 10, sectionSpacing: 15
        )
    }

    @Test func columnsRestartBelowEachHeaderAndSkipEmptySections() {
        let empty = self.section(0..<0)
        let layout = self.calculate([empty, self.section(0..<3), empty, self.section(3..<5), empty])
        #expect(layout.groups.map(\.top) == [0, 245])
        #expect(layout.entries.map { $0.frame.minY } == [20, 20, 130, 265, 265])
        #expect(layout.contentHeight == 365)
        #expect(self.calculate([empty]) == .empty)
    }

    @Test func footerSitsBelowTheTallestColumnAndPushesTheNextSection() {
        func section(_ ids: Range<Int>, footer: CGFloat) -> Layout.Section {
            Layout.Section(items: ids.map { Layout.Item(id: $0, ratio: 1) }, headerHeight: 20, footerHeight: footer)
        }
        let plain = self.calculate([self.section(0..<3), self.section(3..<5)])
        let layout = self.calculate([section(0..<3, footer: 30), section(3..<5, footer: 12)])
        #expect(layout.groups.map(\.footer) == [230, 395])
        #expect(layout.groups.map(\.bottom) == [260, 407])
        #expect(layout.groups.map(\.top) == [0, 275])
        #expect(layout.entries.map { $0.frame.minY } == [20, 20, 130, 295, 295])
        #expect(layout.contentHeight == 407)
        #expect(layout.entries.map(\.frame.minX) == plain.entries.map(\.frame.minX))
        #expect(self.calculate([section(0..<3, footer: -5), section(3..<5, footer: 0)]) == plain)

        #expect(layout.item(at: CGPoint(x: 50, y: 240)) == nil)
        #expect(layout.entries(intersecting: CGRect(x: 0, y: 232, width: 210, height: 26)).isEmpty)
        #expect(layout.groups(intersecting: CGRect(x: 0, y: 232, width: 210, height: 26)).map(\.index) == [0])

        let grown = self.calculate([section(0..<3, footer: 50), section(3..<5, footer: 12)], from: layout)
        let inFooter = CGRect(x: 0, y: 240, width: 210, height: 100)
        #expect(layout.anchoredOffset(in: grown, viewport: inFooter) == 240)
        let inNextHeader = CGRect(x: 0, y: 280, width: 210, height: 100)
        #expect(layout.anchoredOffset(in: grown, viewport: inNextHeader) == 300)
    }

    @Test @MainActor func labelWaitsThroughAFooter() {
        let position = MasonryPosition<Int>()
        let first = Layout.Section(items: [.init(id: 0, ratio: 1)], headerHeight: 20, footerHeight: 30)
        let layout = self.calculate([first, self.section(1..<3)])
        position.update(layout, sections: ["first", "last"])
        #expect(position.sectionOffsets == ["first": 0, "last": 165])
        position.update(offset: 140, height: 100)
        #expect(position.topSection(labelHeight: 30)?.id == AnyHashable("first"))
        #expect(position.topSection(labelHeight: 30)?.push == 5)
    }

    @Test func headerlessSectionMatchesFlatLayout() {
        let section = self.section(0..<5, height: 0)
        let flat = Layout.calculate(items: section.items, containerWidth: 210, columns: .fixed(2), spacing: 10)
        #expect(self.calculate([section]) == flat)
        #expect(flat.entries.map { $0.frame.minY } == [0, 0, 110, 110, 220])
    }

    @Test func pageContinuesLastColumns() {
        let first = self.section(0..<10)
        let old = self.calculate([first, self.section(10..<15)])
        let sections = [first, self.section(10..<75)]
        let updated = self.calculate(sections, from: old)
        #expect(Array(updated.entries.prefix(15)) == old.entries)
        #expect(updated == self.calculate(sections))
    }

    @Test func insertionAndDeletionPreserveVisibleItem() {
        let last = self.section(5..<20)
        let old = self.calculate([self.section(1..<5), last])
        let updated = self.calculate([self.section(0..<5), last], from: old)
        let viewport = CGRect(x: 0, y: 300, width: 210, height: 200)
        #expect(old.anchoredOffset(in: updated, viewport: viewport) == 410)
        #expect(updated.anchoredOffset(in: old, viewport: viewport.offsetBy(dx: 0, dy: 110)) == 300)
        #expect(updated.entries[5].frame.minY == old.entries[4].frame.minY + 110)
    }

    @Test func measuredHeightMovesFollowingOffsets() {
        let last = self.section(2..<4)
        let old = self.calculate([self.section(0..<2), last])
        let updated = self.calculate([self.section(0..<2, height: 37), last], from: old)
        #expect(old.groups.map(\.top) == [0, 135])
        #expect(updated.groups.map(\.top) == [0, 152])
        #expect(updated.entries[2].frame.minY == 172)
        #expect(updated.contentHeight == old.contentHeight + 17)
    }

    @Test @MainActor func labelIsPushedUntilTheNextHeaderTakesOver() {
        let position = MasonryPosition<Int>()
        let layout = self.calculate([self.section(0..<2), self.section(2..<6)])
        position.update(layout, sections: ["first", "last"])
        position.update(offset: 125, height: 100)
        #expect(position.topSection(labelHeight: 30)?.id == AnyHashable("first"))
        #expect(position.topSection(labelHeight: 30)?.push == 20)
        position.update(offset: 135, height: 100)
        #expect(position.topSection(labelHeight: 30)?.id == AnyHashable("last"))
        #expect(position.topSection(labelHeight: 30)?.push == 0)
    }

    @Test func pointLookupExcludesHeadersAndGaps() {
        let layout = self.calculate([self.section(0..<4), self.section(4..<6)])
        #expect(layout.item(at: CGPoint(x: 120, y: 270)) == 5)
        #expect(layout.item(at: CGPoint(x: 105, y: 60)) == nil)
        #expect(layout.item(at: CGPoint(x: 50, y: 125)) == nil)
        #expect(layout.item(at: CGPoint(x: 50, y: 250)) == nil)
    }

    @Test func indexedWindowsMatchPlainScan() {
        let sections = (0..<20).map { index in
            Layout.Section(items: (0..<50).map { item in
                Layout.Item(id: index * 50 + item, ratio: Double.random(in: 0.1...4))
            }, headerHeight: CGFloat.random(in: 0...60))
        }
        let layout = self.calculate(sections)
        let entries = layout.entries
        for _ in 0..<500 {
            let rect = CGRect(
                x: CGFloat.random(in: -100...220), y: CGFloat.random(in: -500...layout.contentHeight),
                width: CGFloat.random(in: 1...300), height: CGFloat.random(in: 1...1500)
            )
            let expected = entries.filter { $0.frame.intersects(rect) }
            #expect(layout.entries(intersecting: rect) == expected)
        }
    }

    @Test func largeGalleryTiming() {
        let clock = ContinuousClock()
        let start = clock.now
        let layout = self.calculate([self.section(0..<10_000)])
        let placed = clock.now
        var hits = 0
        for index in 0..<1000 {
            let rect = CGRect(x: 0, y: CGFloat(index * 540), width: 210, height: 800)
            hits += layout.entries(intersecting: rect).count
        }
        let end = clock.now
        print("10,000 items: \(placed - start), 1,000 windows: \(end - placed), \(hits) hits")
        #expect(end - start < .seconds(30))
    }
}
