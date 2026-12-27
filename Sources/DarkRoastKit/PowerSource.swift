import Foundation
import IOKit.ps

/// Tells whether the Mac runs on battery, where `-s` has no effect.
final class PowerSource {
    private var source: CFRunLoopSource?
    private var onChange: (() -> Void)?

    static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue()
        else { return false }
        return type as String == kIOPSBatteryPowerValue
    }

    /// Calls `onChange` on the main thread when the charger is plugged in or out.
    func observe(_ onChange: @escaping () -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<PowerSource>.fromOpaque(context).takeUnretainedValue().onChange?()
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
    }
}
