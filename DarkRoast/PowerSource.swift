import Foundation
import IOKit.ps
import Observation
import notify

/// Knows whether the Mac runs on battery, where `-s` has no effect.
@MainActor @Observable
final class PowerSource {
    private(set) var isOnBattery = PowerSource.readIsOnBattery()

    init() {
        // macOS posts this notification when the charger is plugged in or out.
        // It is never cancelled, because this object lives as long as the app.
        var token: Int32 = 0
        notify_register_dispatch(kIOPSNotifyPowerSource, &token, .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isOnBattery = PowerSource.readIsOnBattery() }
        }
    }

    private static func readIsOnBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue()
        else { return false }
        return type as String == kIOPSBatteryPowerValue
    }
}
