import Testing
@testable import Tatami

@Suite struct MasonryConfigurationTests {
    @Test func defaultsAreSensible() {
        let config = MasonryConfiguration()
        #expect(config.columns == .fixed(2))
        #expect(config.spacing == 8)
        #expect(config.clampRatio == nil)
        #expect(config.prefetchFactor == 1)
    }

    @Test func invalidValuesAreNormalized() {
        let config = MasonryConfiguration(columns: .fixed(0), spacing: -4, prefetchFactor: -1)
        #expect(config.columns.count(for: 300, spacing: 0) == 1)
        #expect(config.spacing == 0)
        #expect(config.prefetchFactor == 0)
    }

    @Test func nonPositiveClampRatioIsIgnored() {
        let config = MasonryConfiguration(clampRatio: 0...2)
        #expect(config.clampRatio == nil)
    }
}

@Suite struct MasonryColumnsTests {
    @Test func fixedCountIsClampedToAtLeastOne() {
        #expect(MasonryColumns.fixed(3).count(for: 300, spacing: 8) == 3)
        #expect(MasonryColumns.fixed(0).count(for: 300, spacing: 8) == 1)
        #expect(MasonryColumns.fixed(-2).count(for: 300, spacing: 8) == 1)
    }

    @Test func adaptiveFitsAsManyColumnsAsMinWidthAllows() {
        // n columns need n*minWidth + (n-1)*spacing ≤ width
        // width 350, spacing 10, minWidth 110 → 3 columns (3*110 + 2*10 = 350 exactly)
        #expect(MasonryColumns.adaptive(minWidth: 110).count(for: 350, spacing: 10) == 3)
        // One point narrower no longer fits 3.
        #expect(MasonryColumns.adaptive(minWidth: 110).count(for: 349, spacing: 10) == 2)
    }

    @Test func adaptiveAccountsForSpacing() {
        // Without spacing 4 columns fit; with spacing only 3 do.
        #expect(MasonryColumns.adaptive(minWidth: 100).count(for: 400, spacing: 0) == 4)
        #expect(MasonryColumns.adaptive(minWidth: 100).count(for: 400, spacing: 20) == 3)
    }

    @Test func adaptiveAlwaysYieldsAtLeastOneColumn() {
        #expect(MasonryColumns.adaptive(minWidth: 500).count(for: 300, spacing: 8) == 1)
        #expect(MasonryColumns.adaptive(minWidth: 0).count(for: 300, spacing: 8) == 1)
        #expect(MasonryColumns.adaptive(minWidth: -10).count(for: 300, spacing: 8) == 1)
        #expect(MasonryColumns.adaptive(minWidth: 100).count(for: 0, spacing: 8) == 1)
    }

    @Test func calculateUsesAdaptiveColumnCount() {
        // width 350, spacing 10, minWidth 110 → 3 columns → columnWidth = (350 - 20) / 3 = 110
        let layout = MasonryLayout<String>.calculate(
            items: [.init(id: "a", ratio: 1.0)],
            containerWidth: 350,
            configuration: MasonryConfiguration(columns: .adaptive(minWidth: 110), spacing: 10)
        )
        #expect(layout.entries[0].frame.width == 110)
    }
}
