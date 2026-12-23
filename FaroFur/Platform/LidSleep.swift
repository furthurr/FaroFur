import Foundation
import IOKit
import IOKit.pwr_mgt

// Unlike an IOPMAssertion, this selector changes a shared kernel flag. It is
// not reference counted and closing the IOKit connection does not undo it.
private enum Clamshell {
    static func property(_ key: String) -> Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool
    }

    static func setPrevented(_ prevented: Bool) -> Bool {
        let connection = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
        guard connection != IO_OBJECT_NULL else { return false }
        defer { IOServiceClose(connection) }
        var value: UInt64 = prevented ? 1 : 0
        return IOConnectCallScalarMethod(connection, UInt32(kPMSetClamshellSleepState),
                                         &value, 1, nil, nil) == kIOReturnSuccess
    }

    static func restore() -> Bool {
        // Don't clear powerd's own flag if a display was attached in the meantime.
        guard let desktop = property("DesktopMode") else { return false }
        if desktop {
            switch PowerSourceReader.read().source {
            case .external: return true
            case .unknown: return false
            case .battery: break
            }
        }
        return setPrevented(false)
    }
}

@MainActor
final class NativeLidSleep: LidSleepControl {
    let hasLid: Bool
    private let property: (String) -> Bool?
    private let apply: () -> Bool
    private let reset: () -> Bool
    private let startGuard: () -> (() -> Void)?
    private var disarm: (() -> Void)?
    private var staleAfterReset = false

    init(property: @escaping (String) -> Bool? = Clamshell.property,
         apply: @escaping () -> Bool = { Clamshell.setPrevented(true) },
         reset: @escaping () -> Bool = Clamshell.restore,
         startGuard: @escaping () -> (() -> Void)? = { LidSleepGuard()?.disarm }) {
        hasLid = property(kAppleClamshellStateKey) != nil
        self.property = property
        self.apply = apply
        self.reset = reset
        self.startGuard = startGuard
    }

    var lidPosition: LidPosition {
        guard hasLid, let closed = property(kAppleClamshellStateKey) else { return .unknown }
        return closed ? .closed : .open
    }

    func prevent() -> Bool {
        guard hasLid, let desktop = property("DesktopMode") else { return false }
        // Called only on AC. In native desktop mode macOS owns the policy.
        if desktop {
            disarm?()
            disarm = nil
            staleAfterReset = false
            return true
        }
        // Reapply after wake or a display/power transition: powerd can reset it.
        if disarm != nil { return apply() }
        // The registry value updates on lid/display events, not on selector
        // writes. Don't take over an override that predates this session.
        guard let causesSleep = property(kAppleClamshellCausesSleepKey),
              causesSleep || staleAfterReset, let cancel = startGuard() else { return false }
        guard apply() else {
            cancel()
            return false
        }
        disarm = cancel
        return true
    }

    func restore() -> Bool {
        guard let disarm else { return true }
        guard reset() else { return false }
        staleAfterReset = property(kAppleClamshellCausesSleepKey) == false
        disarm()
        self.disarm = nil
        return true
    }
}

// A second invocation of the same binary waits on a pipe, without AppKit,
// polling or privileges. EOF without a clean finish means the app died.
final class LidSleepGuard {
    static let argument = "--lid-sleep-guard"
    private static let arm: UInt8 = 1
    private static let finished: UInt8 = 2
    private let pipe = Pipe()
    private let process = Process()

    init?() {
        guard let url = Bundle.main.executableURL,
              fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { return nil }
        process.executableURL = url
        process.arguments = [Self.argument]
        process.standardInput = pipe
        do {
            try process.run()
            try pipe.fileHandleForWriting.write(contentsOf: Data([Self.arm]))
        } catch {
            try? pipe.fileHandleForWriting.close()
            return nil
        }
    }

    func disarm() {
        try? pipe.fileHandleForWriting.write(contentsOf: Data([Self.finished]))
        try? pipe.fileHandleForWriting.close()
    }

    static func run() {
        if needsRecovery(input: .standardInput) { _ = Clamshell.restore() }
    }

    static func needsRecovery(input: FileHandle) -> Bool {
        guard (try? input.read(upToCount: 1)) == Data([arm]) else { return false }
        return (try? input.read(upToCount: 1)) != Data([finished])
    }
}
