import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Presses the buttons with Tab and Space. Buttons take the focus only while Keyboard navigation is on
/// in System Settings > Keyboard, and Tab moves it only in the app in front. Without both these tests are skipped.
@MainActor
final class KeyboardFocusTests: XCTestCase {
    private var brew: Brew!
    private var window: NSWindow!
    private var pasteboard: NSPasteboard!
    /// What Kill all finds. The signal is a stand-in that only writes the PID down.
    private var listed = [stranger(48107)]
    private var signaled: [Int32] = []

    private static func stranger(_ pid: Int32) -> CaffeinateProcess {
        CaffeinateProcess(pid: pid, parentPID: 1, userID: getuid(), arguments: nil, startedAt: 0)
    }

    override func setUp() async throws {
        try XCTSkipUnless(NSApp.isFullKeyboardAccessEnabled, "Keyboard navigation is off")
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in listed },
            terminate: { [unowned self] process in
                signaled.append(process.pid)
                return .gone
            },
            play: { _ in })
        pasteboard = .withUniqueName()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 475), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource(), pasteboard: pasteboard, haptic: {}))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        for _ in 0..<100 where !window.isKeyWindow { try await Task.sleep(for: .milliseconds(20)) }
        try XCTSkipUnless(window.isKeyWindow, "Another app is in front")
    }

    override func tearDown() async throws {
        brew?.stopBeforeQuit()
        window?.close()
        pasteboard?.releaseGlobally()
    }

    func testSpaceStartsStopsAndStartsAgain() async throws {
        try await focusStart()
        try await space()
        XCTAssertTrue(brew.isRunning)
        try await space()
        await waitForStop()
        try await space()
        XCTAssertTrue(brew.isRunning)
    }

    /// As when the time limit is over.
    func testFocusGoesBackToStartWhenTheProcessEnds() async throws {
        try await focusStart()
        try await space()
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        await waitForStop()
        try await space()
        XCTAssertTrue(brew.isRunning)
    }

    /// To Stop, because that one is always there. Not to Display off, which can take the place of Restart,
    /// and not to Kill all after it.
    func testFocusGoesFromRestartToStop() async throws {
        for display in [DisplayMode.offNow, .auto] {
            brew.settings.display = display
            brew.start()
            brew.settings.diskSleep.toggle()
            try await pause()
            let old = try XCTUnwrap(brew.run?.pid)
            try await focusStart()
            try await tab()
            try await space()
            XCTAssertNotEqual(try XCTUnwrap(brew.run?.pid), old)
            let lines = brew.log.count
            try await space()
            await waitForStop()
            XCTAssertNil(brew.killAllWarning)
            XCTAssertEqual(brew.log.count, lines + 2, "Only the kill of Stop and the exit")
        }
    }

    func testStartAndStopTakeNoFocusFromOthers() async throws {
        try await focusHours()
        brew.start()
        try await pause()
        XCTAssertTrue(isTyping)
        brew.stop()
        await waitForStop()
        XCTAssertTrue(isTyping)

        // Kill all, right after Start.
        try await tab()
        try await tab()
        brew.start()
        try await pause()
        try await space()
        XCTAssertEqual(brew.killAllWarning, listed)
        XCTAssertTrue(brew.isRunning)
    }

    /// Display off goes away too: together with the process, or when Restart takes its place.
    func testFocusGoesFromDisplayOffToStart() async throws {
        brew.start()
        try await focusStart()
        try await tab()
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        await waitForStop()
        try await space()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertTrue(brew.isRunning)
    }

    func testFocusGoesFromDisplayOffToStop() async throws {
        brew.start()
        try await focusStart()
        try await tab()
        brew.settings.diskSleep.toggle()
        try await pause()
        try await space()
        XCTAssertNil(brew.killAllWarning)
        await waitForStop()
    }

    /// It is the last control, under the terminal.
    func testTabReachesTheFeedbackLineAndSpaceCopiesTheAddress() async throws {
        try await focusHours()
        for _ in 0..<20 where focusedHint != .feedback { try await tab() }
        XCTAssertEqual(focusedHint, .feedback)
        try await space()
        XCTAssertEqual(pasteboard.string(forType: .string), "darkroast@dubenko.me")
        XCTAssertFalse(brew.isRunning)
    }

    // MARK: Space held down

    func testHeldSpaceStartsAndStopsOnce() async throws {
        brew.settings.display = .auto
        try await focusStart()
        try await holdSpace()
        XCTAssertTrue(brew.isRunning)
        XCTAssertEqual(brew.log.count, 2, "The command and its PID")
        try await holdSpace()
        await waitForStop()
        XCTAssertEqual(brew.log.count, 4, "The kill and the exit")
        // The key up has come through, so the button isn't stuck.
        try await space()
        XCTAssertTrue(brew.isRunning)
    }

    func testHeldSpaceRestartsOnce() async throws {
        brew.start()
        brew.settings.diskSleep.toggle()
        try await focusStart()
        try await tab()
        let old = brew.run?.pid
        let lines = brew.log.count
        try await holdSpace()
        XCTAssertTrue(brew.isRunning)
        XCTAssertNotEqual(brew.run?.pid, old)
        XCTAssertEqual(brew.log.count, lines + 3, "The kill, the command and its PID")
    }

    func testHeldSpaceDoesNotConfirmAChangedList() async throws {
        try await openCardAndFocusKillAll()
        listed.append(Self.stranger(48108))
        try await holdSpace()
        XCTAssertEqual(brew.killAllWarning, listed)
        XCTAssertEqual(signaled, [])
    }

    // MARK: The card with a changed list

    /// The second Space is a press of its own, made before anyone could read the new list.
    func testSecondSpaceDoesNotConfirmAChangedList() async throws {
        try await openCardAndFocusKillAll()
        for pid in [Int32(48108), 48109] {
            listed.append(Self.stranger(pid))
            try await space(wait: 60)
            XCTAssertEqual(brew.killAllWarning, listed)
            try await space()
            XCTAssertEqual(signaled, [])
            // That was Cancel.
            XCTAssertNil(brew.killAllWarning)
            try await openCardAndFocusKillAll()
        }
    }

    /// The app is busy, and both presses wait for it. The second one was made while the card still showed the old list.
    func testPressesThatWaitedConfirmOnlyTheListOnTheScreen() async throws {
        try await openCardAndFocusKillAll()
        listed.append(Self.stranger(48108))
        for _ in 0..<2 {
            try post(.keyDown, " ", code: 49)
            try post(.keyUp, " ", code: 49)
        }
        usleep(300_000)
        try await pause()
        XCTAssertEqual(signaled, [])
        XCTAssertEqual(brew.killAllWarning, listed)
    }

    /// The focus leaves the red button after every change, not only the first one.
    func testFocusLeavesKillAllEachTimeTheListChanges() async throws {
        try await openCardAndFocusKillAll()
        for pid in [Int32(48108), 48109] {
            listed.append(Self.stranger(pid))
            try await space()
            XCTAssertEqual(brew.killAllWarning, listed)
            // From Cancel back to the red button.
            try await tab()
        }
        try await space()
        XCTAssertEqual(signaled, listed.map(\.pid), "An unchanged list is confirmed")
    }

    // MARK: Helpers

    private func openCardAndFocusKillAll() async throws {
        brew.killAll()
        try await pause()
        // Cancel comes right after the hours field, then Kill all.
        window.makeFirstResponder(nil)
        try await focusHours()
        try await tab()
        try await tab()
    }

    /// As a keyboard does it: after the press the same key comes again and again until it is released.
    private func holdSpace() async throws {
        try post(.keyDown, " ", code: 49)
        for _ in 0..<15 {
            try await Task.sleep(for: .milliseconds(40))
            try post(.keyDown, " ", code: 49, isRepeat: true)
        }
        try post(.keyUp, " ", code: 49)
        try await pause()
    }

    private var isTyping: Bool { (window.firstResponder as? NSTextView)?.isEditable == true }

    /// The view of the hint cards knows which control has the focus.
    private var focusedHint: ControlHint? {
        func find(_ view: NSView) -> HintTracker.Area? {
            view as? HintTracker.Area ?? view.subviews.lazy.compactMap(find).first
        }
        return window.contentView.flatMap(find)?.controls.first(where: \.isFocused)?.hint
    }

    private func pause() async throws { try await Task.sleep(for: .milliseconds(200)) }

    private func waitForStop() async {
        for _ in 0..<100 where brew.isRunning { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(brew.isRunning)
        try? await pause()
    }

    private func focusHours() async throws {
        for _ in 0..<20 where !isTyping { try await tab() }
        XCTAssertTrue(isTyping)
    }

    /// Start comes right after the hours field.
    private func focusStart() async throws {
        try await focusHours()
        try await tab()
    }

    private func tab() async throws { try await key("\t", code: 48) }
    private func space(wait: Int = 200) async throws { try await key(" ", code: 49, wait: wait) }

    private func key(_ characters: String, code: UInt16, wait: Int = 200) async throws {
        try post(.keyDown, characters, code: code)
        try post(.keyUp, characters, code: code)
        try await Task.sleep(for: .milliseconds(wait))
    }

    private func post(_ type: NSEvent.EventType, _ characters: String, code: UInt16, isRepeat: Bool = false) throws {
        NSApp.postEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: isRepeat, keyCode: code)), atStart: false)
    }
}
