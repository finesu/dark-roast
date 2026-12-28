import AppKit
import AudioToolbox
import XCTest
@testable import DarkRoast

/// Which action plays what, and when nothing plays. The sounds are only written down, so the tests are silent.
/// `caffeinate` is the real one unless a test says otherwise. The list and the signal of Kill all are stand-ins.
@MainActor
final class SoundTests: XCTestCase {
    private var brew: Brew!
    private var played: [Sound] = []
    /// What had been printed when the latest sound was played.
    private var lastLineWhenPlayed: String?
    private var wasRunningWhenPlayed = false
    private var listed: [CaffeinateProcess] = []
    private var listError: Error?
    private var answer = CaffeinateProcess.Signal.sent

    override func setUp() async throws { brew = makeBrew() }
    override func tearDown() async throws { brew.stopBeforeQuit() }

    // MARK: Start, Stop and Restart

    func testStartAndStop() async throws {
        brew.start()
        XCTAssertEqual(played, [.start])
        XCTAssertTrue(wasRunningWhenPlayed, "The sound comes after the launch")
        brew.start()
        XCTAssertEqual(played, [.start], "The second Start does nothing")

        let pid = try XCTUnwrap(brew.run?.pid)
        brew.stop()
        XCTAssertEqual(played, [.start, .stop])
        XCTAssertEqual(lastLineWhenPlayed, "$ kill \(pid)", "The sound comes after the signal")
        try await waitForStop()
        XCTAssertEqual(played, [.start, .stop], "The exit itself is silent")
    }

    func testStopAndRestartWhenStoppedAreSilent() {
        brew.stop()
        brew.restart()
        XCTAssertEqual(played, [])
    }

    func testRestartPlaysStartOnce() async throws {
        brew.start()
        played = []
        brew.settings.diskSleep = false
        brew.restart()
        XCTAssertEqual(played, [.start])
        // Time for the old process to end.
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(played, [.start])
    }

    func testFailedLaunchIsSilent() {
        brew = makeBrew(caffeinate: "/nonexistent/program")
        brew.start()
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(played, [])
    }

    func testDisplayOffIsSilent() {
        brew.start()
        played = []
        brew.turnDisplayOff()
        XCTAssertEqual(played, [])
    }

    // MARK: Ends that nobody pressed

    /// `caffeinate -t` exits with 0 when the time is over, like this stand-in.
    func testTimeLimitIsSilent() async throws {
        brew = makeBrew(caffeinate: "/usr/bin/true")
        brew.settings.limit = .oneHour
        brew.start()
        try await waitForStop()
        XCTAssertEqual(played, [.start])
    }

    func testEndFromOutsideIsSilent() async throws {
        brew.start()
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        try await waitForStop()
        XCTAssertEqual(played, [.start])
    }

    func testQuitIsSilent() async throws {
        brew.start()
        let delegate = AppDelegate(brew: brew, updates: Updates(engine: EngineStandIn()))
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        try await waitForStop()
        XCTAssertEqual(played, [.start])
    }

    // MARK: Kill all

    func testKillAllOfOursPlaysStop() {
        listed = [process(1, parent: getpid()), process(2, parent: getpid())]
        brew.killAll()
        XCTAssertEqual(played, [.stop], "Once, however many there are")
        XCTAssertEqual(lastLineWhenPlayed, "$ kill 1 2")
    }

    func testKillAllThatFindsNothingIsSilent() {
        brew.killAll()
        XCTAssertEqual(brew.log.count, 1)
        XCTAssertEqual(played, [])
    }

    func testCardIsSilentUntilItIsConfirmed() throws {
        listed = [process(1)]
        brew.killAll()
        XCTAssertNotNil(brew.killAllWarning)
        brew.cancelKillAll()
        XCTAssertEqual(played, [], "Opened and cancelled")

        brew.killAll()
        let old = listed
        listed.append(process(2))
        brew.confirmKillAll(shown: old)
        XCTAssertTrue(brew.killAllListChanged)
        XCTAssertEqual(played, [], "The card came back with a new list")

        brew.confirmKillAll(shown: try XCTUnwrap(brew.killAllWarning))
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(played, [.stop])
    }

    func testKillAllThatSentNoSignalIsSilent() {
        listed = [process(1, parent: getpid())]
        for result in [CaffeinateProcess.Signal.gone, .failed(EPERM)] {
            brew = makeBrew()
            answer = result
            brew.killAll()
            XCTAssertFalse(brew.log.isEmpty)
        }
        XCTAssertEqual(played, [])
    }

    func testKillAllWithoutAListIsSilent() {
        listError = POSIXError(.EIO)
        brew.killAll()
        XCTAssertEqual(brew.log.count, 1)
        XCTAssertEqual(played, [])
    }

    // MARK: The player

    /// Only loads the sounds. Whether the setting really silences them has to be heard.
    func testBothSoundsLoadAndFollowTheSystemSetting() throws {
        let player = SoundPlayer()
        XCTAssertEqual(Set(player.sounds.keys), Set(Sound.allCases))
        for var id in player.sounds.values {
            var followsSetting: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            let status = AudioServicesGetProperty(
                kAudioServicesPropertyIsUISound, UInt32(MemoryLayout<SystemSoundID>.size), &id, &size, &followsSetting)
            XCTAssertEqual(status, kAudioServicesNoError)
            XCTAssertEqual(followsSetting, 1)
            AudioServicesDisposeSystemSoundID(id)
        }
    }

    func testTheAppUnderTestHasNoPlayer() {
        XCTAssertTrue(AppDelegate.isUnderTest)
        XCTAssertNil(AppDelegate.soundPlayer(isUnderTest: true))
        XCTAssertNotNil(AppDelegate.soundPlayer(isUnderTest: false))
    }

    // MARK: Helpers

    private func makeBrew(caffeinate: String = "/usr/bin/caffeinate") -> Brew {
        Brew(
            caffeinate: URL(filePath: caffeinate), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in
                if let listError { throw listError }
                return listed
            },
            terminate: { [unowned self] _ in answer },
            play: { [unowned self] sound in
                played.append(sound)
                lastLineWhenPlayed = brew.log.last?.text
                wasRunningWhenPlayed = brew.isRunning
            })
    }

    /// Made up. Nothing is signaled.
    private func process(_ pid: Int32, parent: Int32 = 1) -> CaffeinateProcess {
        CaffeinateProcess(pid: pid, parentPID: parent, userID: getuid(), arguments: nil, startedAt: 0)
    }

    private func waitForStop() async throws {
        for _ in 0..<250 where brew.isRunning { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(brew.isRunning)
    }
}
