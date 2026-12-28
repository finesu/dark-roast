import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// The Ukrainian texts. The tests themselves run in English, which the shared scheme sets.
@MainActor
final class TranslationTests: XCTestCase {
    private struct Catalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization]? }
        struct Localization: Decodable { let stringUnit: Unit?, variations: Variations? }
        struct Variations: Decodable { let plural: [String: Plural] }
        struct Plural: Decodable { let stringUnit: Unit }
        struct Unit: Decodable { let state, value: String }
        let sourceLanguage: String
        let strings: [String: Entry]
    }

    private static let project = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private let locale = Locale(identifier: "uk")
    private var catalog: Catalog!
    private var uk: Bundle!

    override func setUp() async throws {
        catalog = try JSONDecoder().decode(
            Catalog.self, from: Data(contentsOf: Self.project.appending(path: "DarkRoast/Localizable.xcstrings")))
        uk = try XCTUnwrap(Bundle(path: try XCTUnwrap(Bundle.main.path(forResource: "uk", ofType: "lproj"))))
    }

    // MARK: The catalog

    func testLanguageFollowsTheSystem() {
        XCTAssertEqual(Bundle.main.preferredLocalizations, ["en"], "The scheme sets it")
        for (languages, expected) in [
            (["uk"], "uk"), (["uk-UA", "en-US"], "uk"), (["ru"], "en"), (["ru-UA"], "en"), (["de"], "en"),
            (["en-UA", "uk"], "en"), (["ru", "uk"], "uk"),
        ] {
            let chosen = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: languages)
            XCTAssertEqual(chosen.first, expected, "\(languages)")
        }
    }

    func testEveryTextIsTranslatedWithTheSamePlaceholders() throws {
        XCTAssertEqual(catalog.sourceLanguage, "en")
        XCTAssertGreaterThan(catalog.strings.count, 90)
        for (key, entry) in catalog.strings {
            let localization = try XCTUnwrap(entry.localizations?["uk"], key)
            var units = [localization.stringUnit].compactMap { $0 }
            if let plural = localization.variations?.plural {
                XCTAssertEqual(Set(plural.keys), ["one", "few", "many", "other"], key)
                units += plural.values.map(\.stringUnit)
            }
            XCTAssertFalse(units.isEmpty, key)
            for unit in units {
                XCTAssertEqual(unit.state, "translated", key)
                XCTAssertFalse(unit.value.isEmpty, key)
                XCTAssertEqual(placeholders(unit.value), placeholders(key), key)
            }
        }
    }

    /// A build on the command line doesn't add new texts to the catalog, so a forgotten one would stay English.
    /// Texts with values inside are left out: their keys look different in the code.
    func testTextsInTheCodeAreInTheCatalog() throws {
        let pattern = /(?:localized: |Text\(|Button\(|abel\(|int\(|Value\(|voiceOverHint: )"([^"]*)"/
        var found = Set<String>()
        for file in try FileManager.default.contentsOfDirectory(
            at: Self.project.appending(path: "DarkRoast"), includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: pattern) where !match.1.contains("\\(") {
                found.insert(String(match.1))
            }
        }
        XCTAssertGreaterThan(found.count, 80)
        XCTAssertEqual(found.subtracting(catalog.strings.keys), [])
    }

    func testPlurals() {
        let forms = [2: "чужі процеси", 5: "чужих процесів", 11: "чужих процесів", 21: "чужий процес", 22: "чужі процеси", 25: "чужих процесів"]
        for (count, form) in forms {
            XCTAssertEqual(
                String(localized: "This also stops \(count) processes that other apps started, possibly Claude Code:", bundle: uk, locale: locale),
                "Це зупинить ще й \(count)\u{A0}\(form), можливо, від Claude Code:")
            XCTAssertEqual(
                String(
                    localized: "The list has changed, so nothing was stopped. It now has \(count) processes that other apps started:",
                    bundle: uk, locale: locale),
                "Список змінився, тому нічого не зупинено. Тепер у ньому \(count)\u{A0}\(form):")
        }
        // One has a sentence without a number.
        XCTAssertEqual(
            text(KillAllCard.title(count: 1, listChanged: false)), "Це зупинить ще й чужий процес, можливо, від Claude Code:")
        XCTAssertEqual(
            text(KillAllCard.title(count: 1, listChanged: true)),
            "Список змінився, тому нічого не зупинено. Тепер у ньому чужий процес:")
        XCTAssertEqual(String(localized: "and \(2) more", bundle: uk, locale: locale), "і ще 2")
    }

    // MARK: Room

    func testButtonsFit() {
        let killAll = width("Kill all", 13) + 28
        for (first, second) in [("Stop", "Display off"), ("Stop", "Restart")] {
            let room = (308 - 2 * 8 - killAll) / 2 - 28
            XCTAssertLessThanOrEqual(width(first, 13, .semibold), room, first)
            XCTAssertLessThanOrEqual(width(second, 13), room, second)
        }
        // The card has a padding of 12 and two buttons.
        let room = (308.0 - 2 * 12 - 8) / 2 - 28
        XCTAssertLessThanOrEqual(width("Cancel", 13), room)
        XCTAssertLessThanOrEqual(width("Kill all", 13, .semibold), room)
    }

    /// In a row of three it is offered a third of the width, less than it needs. The others give way.
    func testKillAllStaysOnOneLineInARowOfThree() {
        let button = Button(text("Kill all")) {}
            .buttonStyle(BoxButtonStyle(fill: .clear, text: .black, border: .black, isWide: false))
        let size = NSHostingController(rootView: button).sizeThatFits(in: CGSize(width: (308 - 2 * 8) / 3, height: 36))
        XCTAssertGreaterThanOrEqual(size.width, width("Kill all", 13) + 28)
    }

    func testTilesAndRowsFit() {
        for label in ["Idle sleep", "Disk sleep", "Sleep on AC"] {
            XCTAssertLessThanOrEqual(width(label, 12), (308 - 2 * 8) / 3 - 20, label)
        }
        for label in ["Display", "Time"] { XCTAssertLessThanOrEqual(width(label, 12), 50, label) }
        let track = 308.0 - 50 - 8 - 4
        // 6 is a little air on both sides.
        for label in ["Off now", "Keep on", "Auto"] { XCTAssertLessThanOrEqual(width(label, 12), track / 3 - 6, label) }
        for label in ["No limit", "1 h", "5 h"] { XCTAssertLessThanOrEqual(width(label, 12), track / 4 - 6, label) }
        // The number and a gap of 3 are in front of it.
        XCTAssertLessThanOrEqual(16 + 3 + width("h", 12), track / 4 - 6)
    }

    /// Each on one line.
    func testLinesFit() {
        var hints = Set<String>()
        for display in DisplayMode.allCases {
            for flags in 0..<16 {
                let settings = CaffeinateSettings(
                    idleSleep: flags & 1 > 0, diskSleep: flags & 1 > 0, systemSleep: flags & 1 > 0, display: display)
                hints.insert(settings.hint(
                    onBattery: flags & 2 > 0, isRunning: flags & 4 > 0, needsRestart: flags & 12 == 12, isTypingHours: flags & 8 > 0))
            }
        }
        XCTAssertEqual(hints.count, 8)
        for hint in hints { XCTAssertLessThanOrEqual(width(hint, 12), 308, hint) }
        XCTAssertLessThanOrEqual(
            width("For here, not to go.", 12) + width(" ", 12) + width("Keep the lid open.", 12, .semibold), 308)
        XCTAssertLessThanOrEqual(
            width("Idea? Bug? Fly in your coffee?", 12) + measure(" " + FeedbackLine.address, 12, .regular), 308)
        XCTAssertLessThanOrEqual(width("Address copied. Spill the beans.", 12), 308)
        // Both labels have 8 on each side, and the header 4.
        XCTAssertLessThanOrEqual(20 + width("Terminal", 12) + width("Copy command", 12), 308 - 8 - 32)
    }

    func testHeaderFits() {
        // The mug and the gap of 12 are in front of it.
        let room = 308 - MugView.size - 12
        let longest = String(localized: "\("99:00:00") of \("99:00:00") · PID \("99999")", bundle: uk, locale: locale)
        XCTAssertEqual(longest, "99:00:00 із 99:00:00 · PID 99999")
        XCTAssertLessThanOrEqual(measure(longest, 13, .regular), room)
        XCTAssertLessThanOrEqual(width("Your Mac can sleep as usual", 13), room)
        let serif = NSFont(descriptor: NSFont.systemFont(ofSize: 24, weight: .medium).fontDescriptor.withDesign(.serif)!, size: 24)!
        for title in ["Ready to brew", "Wide awake"] {
            XCTAssertLessThanOrEqual(NSAttributedString(string: text(title), attributes: [.font: serif]).size().width, room, title)
        }
    }

    /// As `testCardsFitIntoThePanel` for English: the panel is 170 high, with 24 for the shadow on each side.
    func testHintCardsFit() {
        for hint in ControlHint.allCases {
            XCTAssertLessThanOrEqual(width(hint.title, 13, .semibold), HintCard.width - 24, hint.title)
            let height = NSAttributedString(string: text(hint.text), attributes: [.font: NSFont.systemFont(ofSize: 12)])
                .boundingRect(with: CGSize(width: HintCard.width - 24, height: .infinity), options: .usesLineFragmentOrigin).height
            XCTAssertLessThan(10 + 16 + 3 + height + 11, 170 - 48, hint.title)
        }
    }

    // MARK: The pane stays English

    func testErrorsInThePaneAreThoseOfMacOSInEnglish() {
        let missing = Process()
        missing.executableURL = URL(filePath: "/nonexistent/program")
        XCTAssertThrowsError(try missing.run()) { XCTAssertEqual(Brew.english($0), $0.localizedDescription) }
        XCTAssertEqual(Brew.english(POSIXError(.EIO)), POSIXError(.EIO).localizedDescription)
    }

    // MARK: Helpers

    /// The Ukrainian text. Fails for a key that isn't in the catalog.
    private func text(_ key: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        let result = uk.localizedString(forKey: key, value: "?", table: nil)
        XCTAssertNotEqual(result, "?", key, file: file, line: line)
        return result
    }

    private func width(_ key: String, _ size: Double, _ weight: NSFont.Weight = .regular) -> Double {
        measure(key == " " ? key : text(key), size, weight)
    }

    private func measure(_ text: String, _ size: Double, _ weight: NSFont.Weight) -> Double {
        NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)]).size().width
    }

    /// "%1$@" and "%@" ask for the same thing.
    private func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld|d)/).map { String($0.1) }.sorted()
    }
}
