import CoreGraphics
import Testing
@testable import Tatami

@Suite struct ScrollBandTests {
    @Test func sameBandForNearbyOffsets() {
        // viewport 800, factor 1 → granularity = 800 * 1 / 2 = 400
        let a = ScrollBand(offsetY: 0, viewportHeight: 800, prefetchFactor: 1)
        let b = ScrollBand(offsetY: 399, viewportHeight: 800, prefetchFactor: 1)
        let c = ScrollBand(offsetY: 400, viewportHeight: 800, prefetchFactor: 1)
        #expect(a == b)
        #expect(a != c)
    }

    @Test func renderRectCoversViewportAnywhereInBand() {
        let viewport: CGFloat = 800
        let factor: CGFloat = 1
        // Try offsets across several bands, including band-edge offsets.
        for offsetY in stride(from: CGFloat(0), through: 4000, by: 133) {
            let band = ScrollBand(offsetY: offsetY, viewportHeight: viewport, prefetchFactor: factor)
            let rect = band.renderRect(width: 320, prefetchFactor: factor)
            #expect(rect.minY <= offsetY)
            #expect(rect.maxY >= offsetY + viewport)
        }
    }

    @Test func renderRectIncludesPrefetchMargin() {
        // Band start 0, viewport 800, factor 1 → margin 800 above and below.
        let band = ScrollBand(offsetY: 0, viewportHeight: 800, prefetchFactor: 1)
        let rect = band.renderRect(width: 320, prefetchFactor: 1)
        #expect(rect.minY <= -800)
        #expect(rect.maxY >= 1600)
    }

    @Test func negativeOffsetsAreStable() {
        // Bounce / content inset overshoot must not crash or flicker bands wildly.
        let band = ScrollBand(offsetY: -50, viewportHeight: 800, prefetchFactor: 1)
        let rect = band.renderRect(width: 320, prefetchFactor: 1)
        #expect(rect.minY <= -50)
    }

    @Test func zeroViewportProducesInitialBand() {
        let band = ScrollBand(offsetY: 0, viewportHeight: 0, prefetchFactor: 1)
        #expect(band == ScrollBand.initial)
    }
}
