import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import XCTest

final class AdaptersAndTimeTests: XCTestCase {
    @MainActor
    func testLidAdapterLeavesPreexistingAndNativeDesktopPoliciesAlone() async {
        var values = [kAppleClamshellStateKey: false, kAppleClamshellCausesSleepKey: false]
        let lid = NativeLidSleep(property: { values[$0] },
                                 apply: { XCTFail("Unexpected override"); return false },
                                 reset: { XCTFail("Unexpected reset"); return false },
                                 startGuard: { XCTFail("Unexpected guard"); return nil })
        XCTAssertTrue(lid.hasLid)
        XCTAssertFalse(lid.prevent())
        values["DesktopMode"] = false
        XCTAssertFalse(lid.prevent())
        XCTAssertTrue(lid.restore())
        values["DesktopMode"] = true
        XCTAssertTrue(lid.prevent())
        XCTAssertTrue(lid.restore())
    }

    @MainActor
    func testLidAdapterReportsOpenClosedAndUnknownPosition() async {
        var values: [String: Bool] = [kAppleClamshellStateKey: false]
        let lid = NativeLidSleep(property: { values[$0] },
                                 apply: { XCTFail("Unexpected override"); return false },
                                 reset: { XCTFail("Unexpected reset"); return false },
                                 startGuard: { XCTFail("Unexpected guard"); return nil })
        XCTAssertTrue(lid.hasLid)
        XCTAssertEqual(lid.lidPosition, .open)
        values[kAppleClamshellStateKey] = true
        XCTAssertEqual(lid.lidPosition, .closed)
        values.removeValue(forKey: kAppleClamshellStateKey)
        XCTAssertEqual(lid.lidPosition, .unknown)
    }

    @MainActor
    func testLidAdapterKeepsOneGuardUntilConfirmedReset() async {
        var values = [kAppleClamshellStateKey: false, kAppleClamshellCausesSleepKey: true, "DesktopMode": false]
        var events: [String] = []
        var canReset = false
        var canApply = false
        let lid = NativeLidSleep(property: { values[$0] },
                                 apply: { events.append("apply"); return canApply },
                                 reset: { events.append("reset"); return canReset },
                                 startGuard: {
                                     events.append("start")
                                     return { events.append("finish") }
                                 })
        XCTAssertFalse(lid.prevent())
        XCTAssertTrue(lid.restore())
        XCTAssertEqual(events, ["start", "apply", "finish"])
        events.removeAll()
        canApply = true
        XCTAssertTrue(lid.prevent())
        values[kAppleClamshellCausesSleepKey] = false
        XCTAssertTrue(lid.prevent())
        XCTAssertFalse(lid.restore())
        XCTAssertEqual(events, ["start", "apply", "apply", "reset"])
        canReset = true
        XCTAssertTrue(lid.restore())
        XCTAssertTrue(lid.restore())
        XCTAssertEqual(events, ["start", "apply", "apply", "reset", "reset", "finish"])
        events.removeAll()
        XCTAssertTrue(lid.prevent(), "An old registry value from our own override can outlive the reset")
        values["DesktopMode"] = true
        XCTAssertTrue(lid.prevent())
        XCTAssertTrue(lid.restore())
        XCTAssertEqual(events, ["start", "apply", "finish"])
    }

    func testLidGuardRecoversOnlyIfAppDisappearsWhileArmed() throws {
        func needsRecovery(_ bytes: [UInt8]) throws -> Bool {
            let pipe = Pipe()
            try pipe.fileHandleForWriting.write(contentsOf: Data(bytes))
            try pipe.fileHandleForWriting.close()
            return LidSleepGuard.needsRecovery(input: pipe.fileHandleForReading)
        }
        XCTAssertFalse(try needsRecovery([]))
        XCTAssertFalse(try needsRecovery([2]))
        XCTAssertTrue(try needsRecovery([1]))
        XCTAssertFalse(try needsRecovery([1, 2]))
    }

    func testWallTimeAtMidnightAndPastTimeRollToTomorrow() throws {
        let utc = calendar(in: "UTC")
        let now = date("2026-02-01T23:59:40Z")
        let midnight = try XCTUnwrap(CivilTime(hour: 0, minute: 0))
        XCTAssertEqual(WallTimeResolver.resolve(midnight, after: now, calendar: utc),
                       .available([.init(date: date("2026-02-02T00:00:00Z"), occurrence: .first)]))
        let past = try XCTUnwrap(CivilTime(hour: 22, minute: 0))
        XCTAssertEqual(WallTimeResolver.resolve(past, after: now, calendar: utc),
                       .available([.init(date: date("2026-02-02T22:00:00Z"), occurrence: .first)]))
    }

    func testSpringGapTodayAndTomorrowIsNotSilentlyMoved() throws {
        let eastern = calendar(in: "America/New_York")
        let time = try XCTUnwrap(CivilTime(hour: 2, minute: 30))
        XCTAssertEqual(WallTimeResolver.resolve(time, after: date("2026-03-08T05:30:00Z"), calendar: eastern),
                       .nonexistent)
        XCTAssertEqual(WallTimeResolver.resolve(time, after: date("2026-03-08T03:30:00Z"), calendar: eastern),
                       .nonexistent)
        XCTAssertEqual(WallTimeResolver.resolve(time, after: date("2026-03-08T07:30:00Z"), calendar: eastern),
                       .available([.init(date: date("2026-03-09T06:30:00Z"), occurrence: .first)]))
    }

    func testFallFoldOffersBothInstantsAndKeepsFutureOccurrenceAfterFirstPasses() throws {
        let eastern = calendar(in: "America/New_York")
        let time = try XCTUnwrap(CivilTime(hour: 1, minute: 30))
        let first = WallTimeResolver.Option(date: date("2026-11-01T05:30:00Z"), occurrence: .first)
        let last = WallTimeResolver.Option(date: date("2026-11-01T06:30:00Z"), occurrence: .last)
        XCTAssertEqual(WallTimeResolver.resolve(time, after: date("2026-11-01T04:30:00Z"), calendar: eastern),
                       .available([first, last]))
        XCTAssertEqual(WallTimeResolver.resolve(time, after: date("2026-11-01T05:45:00Z"), calendar: eastern),
                       .available([last]))
    }

    func testPreferencesAreValidatedPerFieldAndOnlySaveOptions() {
        let preferences = Preferences(stored: [
            "duration": "unknown", "hour": 25, "minute": 30,
            "repeatedTime": RepeatedTime.last.rawValue, "acOnly": false, "protectBattery": 0,
            "request": true, "assertionID": 99, "launchAtLogin": true
        ])
        XCTAssertEqual(preferences.duration, .indefinite)
        XCTAssertEqual(preferences.time, Preferences().time)
        XCTAssertEqual(preferences.repeatedTime, .last)
        XCTAssertFalse(preferences.acOnly)
        XCTAssertTrue(preferences.protectBattery)
        XCTAssertEqual(Preferences(stored: preferences.stored), preferences)
        XCTAssertEqual(Set(preferences.stored.keys),
                       ["duration", "hour", "minute", "repeatedTime", "acOnly", "protectBattery"])
        XCTAssertNil(CivilTime(hour: 15, minute: 60))
    }

    func testIOPSDecodingUsesProviderNotChargingAndIgnoresPeripherals() {
        let battery: [String: Any] = [
            kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 411,
            kIOPSMaxCapacityKey: 2_000, kIOPSIsChargingKey: false
        ]
        let device: [String: Any] = [kIOPSTypeKey: "Accessory", kIOPSCurrentCapacityKey: 0]
        XCTAssertEqual(PowerSourceReader.decode(provider: kIOPSACPowerValue, descriptions: [device, battery]),
                       PowerSnapshot(source: .external, battery: .percent(20)))
        XCTAssertEqual(PowerSourceReader.decode(provider: kIOPSBatteryPowerValue, descriptions: [device, battery]),
                       PowerSnapshot(source: .battery, battery: .percent(20)))
        XCTAssertEqual(PowerSourceReader.decode(provider: kIOPSACPowerValue, descriptions: [device]),
                       PowerSnapshot(source: .external, battery: .absent))
    }

    func testIOPSDistinguishesFailureFromDesktopAndDoesNotAcceptUPSAsAC() {
        let malformed: [String: Any] = [
            kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 18, kIOPSMaxCapacityKey: 0
        ]
        for data in [nil, [nil], [malformed]] as [[[String: Any]?]?] {
            XCTAssertEqual(PowerSourceReader.decode(provider: kIOPSACPowerValue, descriptions: data),
                           PowerSnapshot(source: .external, battery: .unknown))
        }
        XCTAssertEqual(PowerSourceReader.decode(provider: kIOPSBatteryPowerValue, descriptions: []),
                       PowerSnapshot(source: .battery, battery: .unknown))
        XCTAssertEqual(PowerSourceReader.decode(provider: kIOPMUPSPowerKey, descriptions: []), .unknown)
    }

    @MainActor
    func testLoginRequiresExplicitActionAndReflectsApprovalAndRevocation() async {
        let adapter = TestLoginService()
        let login = LoginController(service: adapter)
        login.refresh()
        XCTAssertEqual(adapter.calls, [])
        login.setEnabled(true)
        XCTAssertEqual(login.status, .needsApproval)
        XCTAssertTrue(login.status.requested)
        XCTAssertNotNil(login.status.guidance)
        adapter.status = .enabled
        login.refresh()
        XCTAssertEqual(login.status, .enabled)
        adapter.status = .disabled
        login.refresh()
        XCTAssertFalse(login.status.requested)
        XCTAssertEqual(adapter.calls, [.register])
    }

    @MainActor
    func testMissingLoginItemCanBeRegisteredOnRequest() async {
        let adapter = TestLoginService()
        adapter.status = .notFound
        let login = LoginController(service: adapter)
        login.refresh()

        XCTAssertEqual(login.status, .notFound)
        XCTAssertTrue(login.status.canChange)
        XCTAssertFalse(login.status.requested)
        login.setEnabled(false)
        XCTAssertTrue(adapter.calls.isEmpty)

        adapter.fail = true
        login.setEnabled(true)
        XCTAssertEqual(login.status, .notFound)
        XCTAssertNotNil(login.operationError)
        XCTAssertTrue(login.status.canChange)

        adapter.fail = false
        login.setEnabled(true)
        XCTAssertEqual(adapter.calls, [.register, .register])
        XCTAssertEqual(login.status, .needsApproval)
        XCTAssertNil(login.operationError)
    }

    @MainActor
    func testUnconfirmedRegistrationDoesNotReportSuccess() async {
        let adapter = TestLoginService()
        adapter.status = .notFound
        adapter.registrationStatus = .notFound
        let login = LoginController(service: adapter)
        login.setEnabled(true)
        XCTAssertEqual(adapter.calls, [.register])
        XCTAssertFalse(login.status.requested)
        XCTAssertNotNil(login.operationError)
    }

    @MainActor
    func testLoginFailuresAndExplicitRemovalReflectSystemState() async {
        let adapter = TestLoginService()
        let login = LoginController(service: adapter)
        adapter.fail = true
        login.setEnabled(true)
        XCTAssertNotNil(login.operationError)
        XCTAssertEqual(login.status, .disabled)
        adapter.fail = false
        login.setEnabled(true)
        adapter.fail = true
        login.setEnabled(false)
        XCTAssertNotNil(login.operationError)
        XCTAssertEqual(login.status, .needsApproval)
        adapter.fail = false
        login.setEnabled(false)
        XCTAssertNil(login.operationError)
        XCTAssertEqual(login.status, .disabled)
        XCTAssertEqual(adapter.calls, [.register, .register, .unregister, .unregister])
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
}

@MainActor
private final class TestLoginService: LoginService {
    enum Call { case register, unregister }
    struct Rejected: Error {}

    var status: LoginStatus = .disabled
    var registrationStatus: LoginStatus = .needsApproval
    var fail = false
    private(set) var calls: [Call] = []

    func register() throws {
        calls.append(.register)
        if fail { throw Rejected() }
        status = registrationStatus
    }

    func unregister() throws {
        calls.append(.unregister)
        if fail { throw Rejected() }
        status = .disabled
    }
}
