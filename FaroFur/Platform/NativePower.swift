import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

struct IOKitAssertion: PowerAssertion {
    // The SDK's CFSTR-backed macros aren't imported by Swift.
    static let assertionType = "PreventUserIdleSystemSleep"
    static let assertionName = "FaroFur mantiene la Mac activa"
    static let typeKey = "AssertType"
    static let nameKey = "AssertName"
    static let levelKey = "AssertLevel"

    func acquire() -> UInt32? {
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(Self.assertionType as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 Self.assertionName as CFString, &id)
        return result == kIOReturnSuccess && id != 0 ? id : nil
    }

    func inspect(_ id: UInt32) -> AssertionPresence {
        if let properties = IOPMAssertionCopyProperties(id)?.takeRetainedValue() as? [String: Any] {
            guard properties[Self.typeKey] as? String == Self.assertionType,
                  properties[Self.nameKey] as? String == Self.assertionName,
                  let level = properties[Self.levelKey] as? Int else { return .unknown }
            if level == kIOPMAssertionLevelOn { return .active }
            if level == kIOPMAssertionLevelOff { return .inactive }
            return .unknown
        }

        // A nil property result alone doesn't distinguish absence from an API failure.
        // If a successful per-process query still lists our assertion by name, keep its ID.
        guard let current = Self.processAssertions() else { return .unknown }
        for entry in current {
            guard let name = entry[Self.nameKey] as? String else { return .unknown }
            if name == Self.assertionName { return .unknown }
        }
        return .missing
    }

    func release(_ id: UInt32) -> Bool {
        IOPMAssertionRelease(id) == kIOReturnSuccess
    }

    static func processAssertions() -> [[String: Any]]? {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let byPID = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return nil }
        return byPID[NSNumber(value: ProcessInfo.processInfo.processIdentifier)] ?? []
    }
}

enum PowerSourceReader {
    static func read() -> PowerSnapshot {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return .unknown }
        let source = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() as String?
        guard let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return decode(provider: source, descriptions: nil) }
        let descriptions = sources.map { reference in
            IOPSGetPowerSourceDescription(snapshot, reference)?.takeUnretainedValue() as? [String: Any]
        }
        return decode(provider: source, descriptions: descriptions)
    }

    static func decode(provider: String?, descriptions: [[String: Any]?]?) -> PowerSnapshot {
        let source: PowerSource
        switch provider {
        case kIOPMACPowerKey: source = .external
        case kIOPMBatteryPowerKey: source = .battery
        default: source = .unknown // Includes UPS: do not equate it to wall power.
        }

        guard let descriptions else { return PowerSnapshot(source: source, battery: .unknown) }
        var batteryLevels: [Int] = []
        var incomplete = false
        for entry in descriptions {
            guard let entry, let type = entry[kIOPSTypeKey] as? String else {
                incomplete = true
                continue
            }
            guard type == kIOPSInternalBatteryType else { continue }
            if entry[kIOPSIsPresentKey] as? Bool == false { continue }
            guard let current = entry[kIOPSCurrentCapacityKey] as? Int,
                  let maxCapacity = entry[kIOPSMaxCapacityKey] as? Int,
                  maxCapacity > 0, (0...maxCapacity).contains(current) else {
                incomplete = true
                continue
            }
            // Round down conservatively near the thresholds.
            batteryLevels.append(Int(100 * (Double(current) / Double(maxCapacity))))
        }
        let battery: InternalBattery
        if incomplete {
            battery = .unknown
        } else if let level = batteryLevels.min() {
            battery = .percent(level)
        } else {
            battery = source == .external ? .absent : .unknown
        }
        return PowerSnapshot(source: source, battery: battery)
    }
}

@MainActor
final class PowerMonitor {
    private var source: CFRunLoopSource?
    var onChange: (() -> Void)?

    func start() {
        guard source == nil,
              let notification = IOPSNotificationCreateRunLoopSource({ context in
                  guard let context else { return }
                  // This source is installed only on the main run loop.
                  MainActor.assumeIsolated {
                      let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
                      monitor.onChange?()
                  }
              }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue() else { return }
        source = notification
        CFRunLoopAddSource(CFRunLoopGetMain(), notification, .commonModes)
    }

    func stop() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
        source = nil
        onChange = nil
    }

    func read() -> PowerSnapshot {
        // Don't trust a snapshot alone if no source is installed to report changes.
        guard source != nil else { return .unknown }
        return PowerSourceReader.read()
    }
}
