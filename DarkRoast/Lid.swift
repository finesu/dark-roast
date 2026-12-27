import IOKit

/// Tells whether this Mac has a lid.
enum Lid {
    /// macOS keeps the lid's state, open or closed, only on Macs that have one. It can't change while the app runs.
    static let exists: Bool = {
        let power = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard power != 0 else { return false }
        defer { IOObjectRelease(power) }
        return IORegistryEntryCreateCFProperty(power, "AppleClamshellState" as CFString, nil, 0) != nil
    }()
}
