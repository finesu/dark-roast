import AppKit
import SwiftUI
import XCTest
@testable import DarkRoastKit

/// Draws the window's main states to PNG files, to look at after a UI change.
/// Runs only when SNAPSHOT_DIR is set.
@MainActor
final class SnapshotTests: XCTestCase {
    func testDrawStates() async throws {
        guard let path = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else {
            throw XCTSkip("SNAPSHOT_DIR is not set")
        }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let shell = FakeShell()
        shell.psOutput = "900 caffeinate -i -t 300"
        let running = BrewModel(shell: shell)
        running.start()
        let changed = BrewModel(shell: FakeShell())
        changed.start()
        changed.settings.hours = 4
        let asking = BrewModel(shell: shell)
        await asking.requestKillAll()

        for (name, model, isOpen) in [
            ("idle", BrewModel(shell: shell), true), ("running", running, true),
            ("restart", changed, true), ("killall", asking, true), ("collapsed", running, false),
        ] {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                let view = NSHostingView(rootView: ContentView(model: model, terminalOpen: isOpen))
                let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: appearance)
                window.contentView = view
                window.setContentSize(view.fittingSize)
                try await Task.sleep(for: .milliseconds(200))
                XCTAssertEqual(view.fittingSize.width, 340)

                let size = view.bounds.size
                let bitmap = try XCTUnwrap(NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
                bitmap.size = size
                view.cacheDisplay(in: view.bounds, to: bitmap)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: folder.appendingPathComponent("\(name)-\(appearance == .aqua ? "light" : "dark").png"))
            }
        }
    }
}
