import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// What VoiceOver reads after the name of a control. The hint card is for the eyes only.
@MainActor
final class VoiceOverHintTests: XCTestCase {
    func testEachControlKeepsItsHint() async throws {
        let brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .gone }, play: { _ in })
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 475), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource()))
        window.orderBack(nil)
        defer { window.close() }
        // SwiftUI describes its views only after an accessibility client has asked. The answer doesn't matter.
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        try await Task.sleep(for: .milliseconds(400))

        var expected = [
            "-i, Idle sleep": "Prevent the system from idle sleeping",
            "-m, Disk sleep": "Prevent the disk from idle sleeping",
            "-s, Sleep on AC": "Prevent system sleep. Works only on AC power",
            "Custom hours, 1 to 99": "Your own number of hours, 1 to 99",
            "Kill all": "Stops every caffeinate process of yours",
            "Copy command": "Copies the command without -w, which ties it to this app",
            "Feedback and bugs, darkroast@dubenko.me": "Copies the email address",
        ]
        if Lid.exists { expected["For here, not to go. Keep the lid open."] = "Closing it usually puts your Mac to sleep" }
        var found: [String: String] = [:]
        collect(try XCTUnwrap(window.contentView), into: &found)
        XCTAssertEqual(found, expected)
    }

    private func collect(_ element: NSObject, into found: inout [String: String]) {
        func value(_ name: String) -> Any? { element.responds(to: Selector((name))) ? element.value(forKey: name) : nil }
        if let help = value("accessibilityHelp") as? String, !help.isEmpty {
            let names = ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value($0) as? String }
            found[names.first { !$0.isEmpty } ?? "?"] = help
        }
        for child in value("accessibilityChildren") as? [NSObject] ?? [] { collect(child, into: &found) }
    }
}
