import XCTest
@testable import DarkRoastKit

/// Runs the real caffeinate. Kill all is left out: it would stop the developer's own processes.
@MainActor
final class RealCaffeinateTests: XCTestCase {
    func testStartHoldsAssertionsAndStopReleasesThem() async throws {
        let shell = MacShell()
        let model = BrewModel(shell: shell)
        model.settings.display = .keepOn
        model.start()
        let pid = try XCTUnwrap(model.run?.pid)
        try await Task.sleep(for: .seconds(1))

        let processes = await shell.caffeinateProcesses()
        XCTAssertTrue(processes.contains(CaffeinateProcess(pid: pid, command: "caffeinate -dims")), "\(processes)")

        let held = await assertions(of: pid, shell)
        for name in ["PreventUserIdleSystemSleep", "PreventUserIdleDisplaySleep", "PreventDiskIdle", "PreventSystemSleep"] {
            XCTAssertTrue(held.contains(name), "\(name) is missing in:\n\(held)")
        }

        model.stop()
        await waitUntil("caffeinate stopped") { !model.isRunning }
        XCTAssertEqual(model.log.last?.text, "[1]  + terminated caffeinate -dims")
        let left = await assertions(of: pid, shell)
        XCTAssertEqual(left, "")
    }

    private func assertions(of pid: Int32, _ shell: MacShell) async -> String {
        await shell.run("/usr/bin/pmset", ["-g", "assertions"]).output
            .split(separator: "\n").filter { $0.contains("pid \(pid)(") }.joined(separator: "\n")
    }
}
