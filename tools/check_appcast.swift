// Checks a finished appcast.xml the way the app will: with the public key from the app itself.
// swift tools/check_appcast.swift <appcast.xml> <dmg> <app> <address of the dmg>
import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func check(_ what: String, _ actual: String?, _ expected: String) {
    guard actual == expected else { fail("\(what) is \(actual ?? "missing"), not \(expected)") }
}

func read(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else { fail("can't read \(path)") }
    return data
}

let arguments = CommandLine.arguments
guard arguments.count == 5 else { fail("four arguments needed") }
let feed = read(arguments[1])
let dmg = read(arguments[2])
let infoFile = read(arguments[3] + "/Contents/Info.plist")
guard let info = try PropertyListSerialization.propertyList(from: infoFile, format: nil) as? [String: Any],
      let bundleID = info["CFBundleIdentifier"] as? String,
      let build = info["CFBundleVersion"] as? String,
      let version = info["CFBundleShortVersionString"] as? String,
      let keyText = info["SUPublicEDKey"] as? String, let keyData = Data(base64Encoded: keyText)
else { fail("the app's Info.plist isn't complete") }
let key = try Curve25519.Signing.PublicKey(rawRepresentation: keyData)

func isSigned(_ data: Data, by signature: String?) -> Bool {
    guard let signature, let bytes = Data(base64Encoded: signature) else { return false }
    return key.isValidSignature(bytes, for: data)
}

// Sparkle puts the feed's signature in a comment at the end. It covers everything before that comment.
guard let mark = feed.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) else {
    fail("the feed isn't signed. Is SPARKLE_PRIVATE_KEY the pair of SUPublicEDKey?")
}
let content = feed[..<mark.lowerBound]
let signingLines = String(decoding: feed[mark.upperBound...], as: UTF8.self).split(separator: "\n")
func signingValue(_ name: String) -> String? {
    signingLines.first { $0.hasPrefix(name) }.map { $0.dropFirst(name.count).trimmingCharacters(in: .whitespaces) }
}
check("the feed's signed length", signingValue("length:"), String(content.count))
guard isSigned(Data(content), by: signingValue("edSignature:")) else {
    fail("the feed's signature doesn't fit SUPublicEDKey")
}

let document = try XMLDocument(data: Data(content))
func texts(_ path: String) throws -> [String] { try document.nodes(forXPath: path).compactMap(\.stringValue) }
/// The value, only if there is exactly one.
func text(_ path: String) throws -> String? {
    let all = try texts(path)
    return all.count == 1 ? all[0] : nil
}
check("the number of items", String(try document.nodes(forXPath: "/rss/channel/item").count), "1")
check("the number of files", String(try document.nodes(forXPath: "//enclosure").count), "1")
check("the bundle id", try text("/rss/channel/sparkle:bundleIdentifier"), bundleID)
check("the build number", try text("//item/sparkle:version"), build)
check("the version", try text("//item/sparkle:shortVersionString"), version)
check("the address", try text("//item/enclosure/@url"), arguments[4])
check("the length", try text("//item/enclosure/@length"), String(dmg.count))
guard isSigned(dmg, by: try text("//item/enclosure/@sparkle:edSignature")) else {
    fail("the DMG's signature doesn't fit SUPublicEDKey")
}
print("The feed and the DMG are signed with the app's key: \(version) (\(build)), \(dmg.count) bytes")
