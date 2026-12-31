import SwiftUI
import Testing
@testable import Tatami

@Suite @MainActor struct MasonryPositionTests {
    private typealias Layout = MasonryLayout<Int>

    private func layout(header: CGFloat = 0, count: Int = 10) -> Layout {
        let items = (0..<count).map { Layout.Item(id: $0, ratio: 1) }
        return Layout.empty.updating(
            sections: [Layout.Section(items: items, headerHeight: header)],
            containerWidth: 100, columns: .fixed(1), spacing: 0, sectionSpacing: 0
        )
    }

    private func position() -> MasonryPosition<Int> {
        let position = MasonryPosition<Int>()
        position.update(self.layout(), sections: [0])
        position.update(offset: 150, height: 100)
        return position
    }

    @Test func scrollViewWritebackDoesNotPublishAnotherCommand() {
        let position = self.position()
        position.scroll(to: 300)
        _ = withObservationTracking {
            position.target
        } onChange: {
            Issue.record("Scroll view writeback invalidated its own binding")
        }
        position.target = ScrollPosition(idType: Int.self)
        #expect(position.inFlight?.offset == 300)
    }

    @Test func motionBetweenMeasurementsDoesNotReleaseACorrection() {
        let position = self.position()
        position.update(self.layout(header: 50), sections: [0])
        let first = position.target
        #expect(position.inFlight?.offset == 200)
        position.update(offset: 170, height: 100)
        position.update(self.layout(header: 80), sections: [0])
        position.update(offset: 180, height: 100)
        position.update(self.layout(header: 120), sections: [0])
        #expect(position.offset == 180)
        #expect(position.target == first)

        position.update(offset: 199.75, height: 100)
        #expect(position.inFlight?.offset == 270)
        position.update(offset: 270, height: 100)
        #expect(position.inFlight == nil)
        position.update(self.layout(), sections: [0])
        #expect(position.inFlight?.offset == 150)
    }

    @Test func jumpAndCorrectionWaitForEachOther() {
        let position = self.position()
        position.scroll(to: 350)
        position.update(self.layout(header: 50), sections: [0])
        #expect(position.inFlight?.offset == 350)
        position.update(offset: 350, height: 100)
        #expect(position.inFlight?.offset == 400)

        position.scroll(to: 600)
        position.scroll(toSection: 0, animated: true)
        #expect(position.inFlight?.offset == 400)
        position.update(offset: 400, height: 100)
        #expect(position.inFlight?.offset == 0)
        #expect(position.inFlight?.animated == true)
    }

    @Test func returningToTheCurrentOffsetStillWaitsForTheFirstJump() {
        let position = self.position()
        position.scroll(to: 450)
        position.scroll(to: 150, animated: true)
        position.update(self.layout(header: 20), sections: [0])
        #expect(position.inFlight?.offset == 450)
        position.update(offset: 450, height: 100)
        #expect(position.inFlight?.offset == 170)
        #expect(position.inFlight?.animated == true)
    }

    @Test func aLateMeasurementCannotUndoAnInsertionBetweenJumps() {
        func inputs(_ ids: Range<Int>, header: CGFloat) -> MasonryInputs<Int> {
            let items = ids.map { Layout.Item(id: $0, ratio: 1) }
            return MasonryInputs(
                ids: [0], sections: [Layout.Section(items: items, headerHeight: header)],
                width: 100, columns: .fixed(1), spacing: 0, gap: nil, sectionSpacing: 0,
                clampRatio: nil, textSize: .large, accessories: .top
            )
        }

        let position = MasonryPosition<Int>()
        _ = position.resolve(inputs(0..<10, header: 40))
        position.publish()
        position.update(offset: 0, height: 100)
        position.scroll(to: 30)
        position.scroll(to: 90)
        _ = position.resolve(inputs(-1..<10, header: 40))
        position.publish(measuring: inputs(0..<10, header: 60))
        #expect(position.layout.entries.first?.id == -1)
        #expect(position.inFlight?.offset == 30)

        position.publish(measuring: inputs(-1..<10, header: 60))
        position.update(offset: 30, height: 100)
        #expect(position.inFlight?.offset == 210)
        position.update(offset: 210, height: 100)
        #expect(position.inFlight == nil)
    }

    @Test func anIdleOffsetBetweenJumpsIsNotAnAnimationEnding() {
        let position = self.position()
        position.scroll(to: 500)
        position.scroll(to: 300)
        position.update(offset: 250, height: 100, phase: .idle)
        #expect(position.inFlight?.offset == 500)
        position.update(offset: 500, height: 100)
        #expect(position.inFlight?.offset == 300)
    }

    @Test func clampingUsesTheLatestViewportEvenWithoutMovement() {
        let position = self.position()
        position.scroll(to: 2000)
        position.scroll(to: 800)
        #expect(position.inFlight?.offset == 900)
        position.update(offset: 150, height: 400)
        #expect(position.inFlight?.offset == 600)
        position.update(offset: 600, height: 400)
        position.scroll(to: 2000)
        #expect(position.inFlight == nil)
        position.scroll(to: 0)
        #expect(position.inFlight?.offset == 0)
    }

    @Test func aMeasuredLimitClampsTheNextJumpEvenIfTheLayoutIsTaller() {
        let position = self.position()
        position.update(offset: 150, height: 100, maximum: 900)
        position.scroll(to: 800)
        position.scroll(to: 700)
        position.update(offset: 150, height: 100, maximum: 600)
        #expect(position.inFlight?.offset == 600)
        position.update(offset: 600, height: 100, maximum: 600)
        position.scroll(to: 900)
        #expect(position.inFlight == nil)
        position.scroll(to: 200)
        #expect(position.inFlight?.offset == 200)
    }

    @Test func deletingTheDestinationReleasesTheNextJump() {
        let position = self.position()
        position.scroll(to: 800)
        position.scroll(to: 250)
        position.update(self.layout(count: 4), sections: [0])
        #expect(position.inFlight?.offset == 250)
    }

    @Test func anOldMeasurementCannotKeepADeletedDestinationAlive() {
        let position = self.position()
        position.update(offset: 150, height: 100, maximum: 900)
        position.scroll(to: 800)
        position.scroll(to: 250)
        position.update(self.layout(count: 4), sections: [0])
        #expect(position.inFlight?.offset == 250)
        position.update(offset: 250, height: 100, maximum: 300)
        #expect(position.inFlight == nil)
    }

    @Test func correctionAtTheBottomWaitsForTheScrollViewToGrow() {
        let position = self.position()
        position.update(offset: 900, height: 100, maximum: 900)
        position.update(self.layout(header: 50), sections: [0])
        #expect(position.inFlight == nil)
        position.update(offset: 900, height: 100, maximum: 950)
        #expect(position.inFlight?.offset == 950)
        position.scroll(to: 250)
        position.update(offset: 900, height: 100, maximum: 900)
        #expect(position.inFlight?.offset == 250)
    }

    @Test func anIntermediateHeightDoesNotClipTheLastCorrection() {
        let position = self.position()
        position.update(offset: 900, height: 100, maximum: 900)
        position.update(self.layout(header: 50), sections: [0])
        position.update(self.layout(header: 100), sections: [0])
        position.update(offset: 900, height: 100, maximum: 950)
        #expect(position.inFlight == nil)
        position.update(offset: 900, height: 100, maximum: 1000)
        #expect(position.inFlight?.offset == 1000)
    }

    @Test func aFingerCancelsTheOldAnchorAndCorrectionsWaitThroughDeceleration() {
        let position = self.position()
        position.update(self.layout(header: 20), sections: [0])
        position.update(self.layout(header: 40), sections: [0])
        position.update(offset: 150, height: 100, phase: .tracking)
        position.update(offset: 300, height: 100, phase: .interacting)
        position.update(offset: 400, height: 100, phase: .decelerating)
        position.update(self.layout(header: 60), sections: [0])
        #expect(position.inFlight == nil)
        position.update(offset: 500, height: 100)
        position.update(offset: 500, height: 100, phase: .idle)
        #expect(position.inFlight == nil)
        position.update(self.layout(header: 80), sections: [0])
        #expect(position.inFlight?.offset == 520)
    }

    @Test func aJumpWaitsOnlyUntilTheFingerLifts() {
        let position = self.position()
        let initial = position.target
        position.update(offset: 150, height: 100, phase: .tracking)
        position.scroll(to: 110)
        #expect(position.inFlight == nil)
        position.update(offset: 500, height: 100, phase: .interacting)
        position.scroll(to: 210)
        #expect(position.inFlight == nil)
        #expect(position.target == initial)
        position.update(offset: 550, height: 100, phase: .decelerating)
        #expect(position.inFlight?.offset == 210)
    }

    @Test func aJumpTakesOverDecelerationButACorrectionWaits() {
        let position = self.position()
        position.update(offset: 200, height: 100, phase: .decelerating)
        let initial = position.target
        position.scroll(to: 400)
        #expect(position.target != initial)
        #expect(position.inFlight?.offset == 400)
        position.update(self.layout(header: 50), sections: [0])
        position.update(offset: 230, height: 100)
        #expect(position.inFlight?.offset == 400)
        position.update(offset: 400, height: 100)
        #expect(position.inFlight == nil)
        position.update(offset: 400, height: 100, phase: .idle)
        #expect(position.inFlight?.offset == 450)
    }

    @Test func jumpsDuringDecelerationKeepOnlyTheLatestDestination() {
        let position = self.position()
        position.update(offset: 200, height: 100, phase: .decelerating)
        position.scroll(to: 400)
        let first = position.target
        for offset in 501...600 {
            position.scroll(to: CGFloat(offset))
            position.update(offset: CGFloat(offset - 300), height: 100)
        }
        #expect(position.target == first)
        #expect(position.inFlight?.offset == 400)
        position.update(offset: 400, height: 100)
        #expect(position.inFlight?.offset == 600)
        position.update(offset: 400, height: 100, phase: .idle)
        #expect(position.inFlight?.offset == 600)
        position.update(offset: 600, height: 100)
        #expect(position.inFlight == nil)
    }

    @Test func aJumpTakesOverAnAnimation() {
        let position = self.position()
        position.scroll(to: 700, animated: true)
        position.update(offset: 200, height: 100, phase: .animating)
        let first = position.target
        position.scroll(to: 400)
        #expect(position.target != first)
        #expect(position.inFlight?.offset == 400)
        position.scroll(to: 300)
        position.update(offset: 250, height: 100, phase: .idle)
        #expect(position.inFlight?.offset == 400)
        position.update(offset: 400, height: 100)
        #expect(position.inFlight?.offset == 300)
    }

    @Test func animationEndingShortReleasesACorrection() {
        let position = self.position()
        position.scroll(to: 700, animated: true)
        position.update(offset: 200, height: 100, phase: .animating)
        position.update(self.layout(header: 50), sections: [0])
        #expect(position.inFlight?.offset == 700)
        position.update(offset: 650, height: 100, phase: .idle)
        #expect(position.inFlight?.offset == 750)
    }
}
