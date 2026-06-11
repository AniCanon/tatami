import Testing
@testable import Tatami

@Suite struct MasonryConfigurationTests {
    @Test func defaultsAreSensible() {
        let config = MasonryConfiguration()
        #expect(config.columns == 2)
        #expect(config.spacing == 8)
        #expect(config.clampRatio == nil)
        #expect(config.prefetchFactor == 1)
    }

    @Test func invalidValuesAreNormalized() {
        let config = MasonryConfiguration(columns: 0, spacing: -4, prefetchFactor: -1)
        #expect(config.columns == 1)
        #expect(config.spacing == 0)
        #expect(config.prefetchFactor == 0)
    }

    @Test func nonPositiveClampRatioIsIgnored() {
        let config = MasonryConfiguration(clampRatio: 0...2)
        #expect(config.clampRatio == nil)
    }
}
