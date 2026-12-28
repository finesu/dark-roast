import XCTest
@testable import DarkRoast

/// When the hint card comes and goes. The time is made up, so nothing here waits.
final class HintTimingTests: XCTestCase {
    private var timing = HintTiming()
    private var now = ContinuousClock.now
    private let all = Set(ControlHint.allCases)

    override func setUp() {
        timing = HintTiming()
        now = .now
    }

    /// Lets the time pass, and calls `tick` as the timer does.
    private func wait(_ milliseconds: Int) {
        let end = now + .milliseconds(milliseconds)
        while let deadline = timing.deadline, deadline <= end { timing.tick(at: deadline) }
        now = end
    }

    private func hover(_ hint: ControlHint?) { timing.pointerMoved(over: hint, at: now) }
    private func open(_ hint: ControlHint) {
        hover(hint)
        wait(400)
        XCTAssertEqual(timing.shown, hint)
    }

    // MARK: Pointer

    func testAppearsAfterTheDelay() {
        hover(.start)
        wait(399)
        XCTAssertNil(timing.shown)
        wait(1)
        XCTAssertEqual(timing.shown, .start)
        XCTAssertNil(timing.deadline)
    }

    func testMovesInsideAControlDontRestartTheDelay() {
        hover(.start)
        wait(300)
        hover(.start)
        wait(100)
        XCTAssertEqual(timing.shown, .start)
    }

    func testPassingByShowsNothing() {
        hover(.start)
        wait(300)
        hover(.killAll)
        wait(300)
        hover(nil)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    func testOpenCardChangesAtOnce() {
        open(.idleSleep)
        hover(.diskSleep)
        XCTAssertEqual(timing.shown, .diskSleep)
    }

    func testStaysOverTheGapBetweenControls() {
        open(.idleSleep)
        hover(nil)
        wait(119)
        XCTAssertEqual(timing.shown, .idleSleep)
        hover(.diskSleep)
        XCTAssertEqual(timing.shown, .diskSleep)
        wait(1000)
        XCTAssertEqual(timing.shown, .diskSleep)
    }

    func testGoesAfterThePointerLeaves() {
        open(.idleSleep)
        hover(nil)
        wait(120)
        XCTAssertNil(timing.shown)
        // From here on it is a first card again.
        hover(.diskSleep)
        XCTAssertNil(timing.shown)
        wait(400)
        XCTAssertEqual(timing.shown, .diskSleep)
    }

    // MARK: Presses

    func testPressHidesUntilThePointerHasLeft() {
        open(.idleSleep)
        timing.dismiss(under: .idleSleep)
        XCTAssertNil(timing.shown)
        hover(.idleSleep)
        wait(1000)
        XCTAssertNil(timing.shown)
        hover(nil)
        open(.idleSleep)
    }

    func testPressBeforeTheDelayIsOver() {
        hover(.idleSleep)
        wait(200)
        timing.dismiss(under: .idleSleep)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    /// A click that activates the window comes before any move of the pointer in it.
    func testPressWithoutAMoveBefore() {
        timing.dismiss(under: .idleSleep)
        hover(.idleSleep)
        wait(1000)
        XCTAssertNil(timing.shown)
        open(.diskSleep)
    }

    func testStartThatBecomesStopStaysHidden() {
        open(.start)
        timing.dismiss(under: .start)
        timing.controlsChanged(to: all.subtracting([.start]), under: .stop, at: now)
        hover(.stop)
        wait(1000)
        XCTAssertNil(timing.shown)
        open(.killAll)
        open(.stop)
    }

    /// Kill all goes away for the card with Cancel, and Esc brings it back under a pointer that hasn't moved.
    func testControlThatComesBackAfterAPressStaysHidden() {
        open(.killAll)
        timing.dismiss(under: .killAll)
        timing.controlsChanged(to: all.subtracting([.killAll]), under: nil, at: now)
        timing.dismiss(under: nil)
        timing.controlsChanged(to: all, under: .killAll, at: now)
        hover(.killAll)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    // MARK: Controls that change by themselves

    func testCardGoesWithItsControl() {
        open(.stop)
        timing.controlsChanged(to: all.subtracting([.stop]), under: .start, at: now)
        XCTAssertNil(timing.shown)
        wait(400)
        XCTAssertEqual(timing.shown, .start)
    }

    func testControlThatGoesBeforeTheDelayShowsNothing() {
        hover(.restart)
        wait(200)
        timing.controlsChanged(to: all.subtracting([.restart]), under: nil, at: now)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    func testControlUnderARestingPointerShowsNothing() {
        timing.controlsChanged(to: all, under: .start, at: now)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    // MARK: Keyboard

    private func tab(to hint: ControlHint?) {
        timing.tabPressed(at: now)
        timing.focusMoved(to: hint, at: now)
    }

    func testTabShowsTheSameCard() {
        tab(to: .idleSleep)
        wait(400)
        XCTAssertEqual(timing.shown, .idleSleep)
        tab(to: .diskSleep)
        XCTAssertEqual(timing.shown, .diskSleep)
        // The Terminal button has no card.
        tab(to: nil)
        wait(120)
        XCTAssertNil(timing.shown)
    }

    func testFocusFromCodeShowsNothing() {
        timing.focusMoved(to: .stop, at: now)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    /// Tab reached Stop, and when the time is over the code gives the focus to Start.
    func testFocusFromCodeAfterATab() {
        tab(to: .stop)
        wait(400)
        timing.controlsChanged(to: all.subtracting([.stop]), under: nil, at: now)
        timing.focusMoved(to: .start, at: now)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    func testTabThatMovedNoFocusIsForgotten() {
        timing.tabPressed(at: now)
        wait(251)
        timing.focusMoved(to: .start, at: now)
        wait(1000)
        XCTAssertNil(timing.shown)
    }

    func testSpaceHidesUntilTheNextTab() {
        tab(to: .idleSleep)
        wait(400)
        timing.dismiss(under: nil)
        wait(1000)
        XCTAssertNil(timing.shown)
        tab(to: .diskSleep)
        wait(400)
        XCTAssertEqual(timing.shown, .diskSleep)
    }

    /// The pointer rests on Stop, Tab has gone to -i, and the time is over: Start comes under the pointer.
    func testControlThatChangesUnderThePointerLeavesTheCardOfTab() {
        open(.stop)
        tab(to: .idleSleep)
        timing.controlsChanged(to: all.subtracting([.stop]), under: .start, at: now)
        XCTAssertEqual(timing.shown, .idleSleep)
        wait(1000)
        XCTAssertEqual(timing.shown, .idleSleep)
        // The pointer has its say again once it moves to another control.
        hover(.killAll)
        XCTAssertEqual(timing.shown, .killAll)
    }

    /// The same before the card of Tab is there.
    func testControlThatChangesUnderThePointerLeavesTheWaitingCardOfTab() {
        open(.stop)
        hover(nil)
        wait(120)
        hover(.stop)
        tab(to: .idleSleep)
        timing.controlsChanged(to: all.subtracting([.stop]), under: .start, at: now)
        wait(400)
        XCTAssertEqual(timing.shown, .idleSleep)
    }

    func testLeavingPointerDoesntHideTheCardOfTab() {
        open(.killAll)
        tab(to: .idleSleep)
        XCTAssertEqual(timing.shown, .idleSleep)
        hover(nil)
        wait(1000)
        XCTAssertEqual(timing.shown, .idleSleep)
        hover(.start)
        XCTAssertEqual(timing.shown, .start)
        // And the other way round.
        timing.focusMoved(to: nil, at: now)
        wait(1000)
        XCTAssertEqual(timing.shown, .start)
    }
}

/// Where the card goes. The screen starts at the bottom left, with a menu bar on top and a Dock below.
final class HintPlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 80, width: 1440, height: 790)
    private let size = CGSize(width: 232, height: 60)

    private func place(windowX: Double, control: CGRect, height: Double = 480) -> HintPlacement? {
        HintPlacement(
            size: size, control: control, window: CGRect(x: windowX, y: 300, width: 340, height: height), visibleScreen: screen)
    }

    private func control(y: Double) -> CGRect { CGRect(x: 120, y: y, width: 80, height: 28) }

    func testRightOfTheWindowAndCentered() throws {
        let placement = try XCTUnwrap(place(windowX: 100, control: control(y: 500)))
        XCTAssertEqual(placement.side, .right)
        XCTAssertEqual(placement.card, CGRect(x: 452, y: 484, width: 232, height: 60))
        XCTAssertEqual(placement.arrow, 30)
    }

    func testLeftOnlyWhenTheRightHasNoRoom() throws {
        // 1440 - 8 - 232 - 12 - 340
        XCTAssertEqual(place(windowX: 848, control: control(y: 500))?.side, .right)
        let left = try XCTUnwrap(place(windowX: 849, control: control(y: 500)))
        XCTAssertEqual(left.side, .left)
        XCTAssertEqual(left.card.maxX, 849 - 12)
    }

    func testStaysOnTheScreenAndPointsAtTheControl() throws {
        let top = try XCTUnwrap(place(windowX: 100, control: control(y: 835)))
        XCTAssertEqual(top.card.maxY, 870 - 8)
        XCTAssertEqual(top.card.maxY - top.arrow, 849 - 1, "14 points from the corner, one below the middle")
        let low = try XCTUnwrap(place(windowX: 100, control: control(y: 95)))
        XCTAssertEqual(low.card.minY, 88)
        XCTAssertEqual(low.card.maxY - low.arrow, 109, "The control's middle")
    }

    func testArrowKeepsAwayFromTheCorners() {
        XCTAssertEqual(place(windowX: 100, control: control(y: 900))?.arrow, 14)
        XCTAssertEqual(place(windowX: 100, control: control(y: 0))?.arrow, 46)
    }

    /// Better no card than one over the controls.
    func testNothingWithoutRoom() {
        XCTAssertNil(HintPlacement(
            size: size, control: control(y: 500), window: CGRect(x: 200, y: 300, width: 340, height: 480),
            visibleScreen: CGRect(x: 0, y: 80, width: 740, height: 790)))
    }
}
