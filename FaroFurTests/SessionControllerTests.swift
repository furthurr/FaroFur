import Foundation
import XCTest

final class SessionControllerTests: XCTestCase {
    @MainActor
    func testLidRequiresOptInDuringEachLaptopSession() async {
        let f = Fixture()
        f.session.setClosedLid(true)
        f.session.setEnabled(true)
        f.session.woke()
        XCTAssertFalse(f.session.closedLidRequested)
        XCTAssertTrue(f.lid.calls.isEmpty)
        f.lid.hasLid = false
        f.session.setClosedLid(true)
        XCTAssertFalse(f.session.closedLidRequested)
        f.lid.hasLid = true
        f.session.setClosedLid(true)
        XCTAssertNotNil(f.session.lidStatus)
        f.session.setClosedLid(false)
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.live, [1])
        f.session.setClosedLid(true)
        f.session.setEnabled(false)
        f.session.setEnabled(true)
        XCTAssertFalse(f.session.closedLidRequested)
        XCTAssertNil(f.session.lidStatus)
        XCTAssertEqual(f.store.writes, 0)
        XCTAssertEqual(f.lid.calls, [.prevent, .restore, .prevent, .restore])
    }

    @MainActor
    func testLidAlwaysRequiresACWithoutRestrictingNormalIdleProtection() async {
        let f = Fixture()
        f.session.setACOnly(false)
        f.session.setProtectBattery(false)
        f.session.setEnabled(true)
        f.session.setClosedLid(true)
        f.power.snapshot = .init(source: .battery, battery: .percent(85))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertTrue(f.session.closedLidRequested)
        XCTAssertTrue(f.session.lidStatus?.contains("en pausa") == true)
        f.power.snapshot = .unknown
        f.session.refreshPower()
        XCTAssertEqual(f.lid.calls, [.prevent, .restore])
        f.power.snapshot = Fixture.external
        f.session.refreshPower()
        f.session.woke()
        f.session.stop()
        f.session.stop()
        XCTAssertFalse(f.session.closedLidRequested)
        XCTAssertEqual(f.lid.calls, [.prevent, .restore, .prevent, .prevent, .restore])
        XCTAssertEqual(f.assertions.calls, [.acquire, .inspect(1), .release(1)])
    }

    @MainActor
    func testLidFollowsPauseAndOriginalDeadline() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.clock.advance(600)
        f.session.setClosedLid(true)
        f.power.snapshot = .init(source: .battery, battery: .percent(80))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .paused([.needsExternalPower]))
        XCTAssertEqual(f.lid.calls, [.prevent, .restore])
        f.power.snapshot = Fixture.external
        f.session.refreshPower()
        f.clock.advance(3000)
        f.clock.fireLast()
        XCTAssertEqual(f.session.state, .expired)
        XCTAssertFalse(f.session.closedLidRequested)
        XCTAssertEqual(f.lid.calls, [.prevent, .restore, .prevent, .restore])
    }

    @MainActor
    func testLidOpenWaitClosedFailureTransitionAndRestoreFailure() async {
        let f = Fixture()
        f.session.setEnabled(true)
        f.lid.canPrevent = false

        // Open lid: the idle assertion remains confirmed, but the lid
        // override is not needed yet, so its absence is not an error.
        f.lid.lidPosition = .open
        f.session.setClosedLid(true)
        XCTAssertEqual(f.session.state, .active)
        XCTAssertTrue(f.session.closedLidRequested)
        XCTAssertNil(f.session.lidStatus)
        XCTAssertFalse(f.session.state.canRetry)
        XCTAssertEqual(f.assertions.live, [1])

        // Closed lid: the override is needed now, so failure is visible.
        f.lid.lidPosition = .closed
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .lidActivationFailed)
        XCTAssertTrue(f.session.state.canRetry)
        XCTAssertNil(f.session.lidStatus)
        XCTAssertEqual(f.assertions.live, [1])

        // Unknown position remains conservative and visible.
        f.lid.lidPosition = .unknown
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .lidActivationFailed)
        XCTAssertTrue(f.session.state.canRetry)

        // Returning to an open lid restores the normal waiting behaviour.
        f.lid.lidPosition = .open
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertNil(f.session.lidStatus)
        XCTAssertFalse(f.session.state.canRetry)

        // Closing again with a successful prevent() confirms the override.
        f.lid.canPrevent = true
        f.lid.lidPosition = .closed
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.session.lidStatus, "Modo de tapa cerrada activo.")
        XCTAssertEqual(f.assertions.live, [1])

        // A failed restore stays visible until it succeeds.
        f.lid.canRestore = false
        f.session.setEnabled(false)
        XCTAssertEqual(f.session.state, .lidReleaseUnconfirmed)
        XCTAssertTrue(f.session.state.canRetry)
        XCTAssertTrue(f.assertions.live.isEmpty)
        f.lid.canRestore = true
        f.session.retry()
        XCTAssertEqual(f.session.state, .off)
        XCTAssertEqual(f.lid.calls, [.prevent, .prevent, .prevent, .prevent, .prevent, .restore, .restore])
    }

    @MainActor
    func testLidRequiresConfirmedIdleAssertionAndRestoresEvenIfReleaseFails() async {
        let f = Fixture()
        f.assertions.nextAcquire = .fail
        f.session.setEnabled(true)
        f.session.setClosedLid(true)
        XCTAssertTrue(f.lid.calls.isEmpty)
        f.assertions.nextAcquire = .success
        f.session.retry()
        f.assertions.reportedPresence = .unknown
        f.session.woke()
        XCTAssertEqual(f.session.state, .assertionUnverified)
        XCTAssertEqual(f.lid.calls, [.prevent, .restore])
        f.assertions.reportedPresence = .active
        f.session.retry()
        f.assertions.canRelease = false
        f.session.setEnabled(false)
        XCTAssertEqual(f.session.state, .releaseUnconfirmed)
        XCTAssertEqual(f.lid.calls, [.prevent, .restore, .prevent, .restore])
    }

    @MainActor
    func testStartsOffEvenWithSavedPreferencesAndNeverSchedulesIndefinite() async {
        var saved = Preferences()
        saved.duration = .until
        let fixture = Fixture(preferences: saved)
        fixture.session.refreshPower()
        XCTAssertEqual(fixture.session.state, .off)
        XCTAssertNil(fixture.session.request)
        XCTAssertEqual(fixture.assertions.calls, [])
        XCTAssertFalse(fixture.session.setEnabled(true))
        XCTAssertEqual(fixture.session.state, .off)

        fixture.session.chooseDuration(.indefinite)
        XCTAssertTrue(fixture.session.setEnabled(true))
        XCTAssertEqual(fixture.session.state, .active)
        XCTAssertEqual(fixture.session.request?.deadline, .indefinite)
        XCTAssertTrue(fixture.clock.events.isEmpty)
        XCTAssertEqual(fixture.assertions.calls, [.acquire])
        XCTAssertEqual(fixture.store.writes, 1)
    }

    @MainActor
    func testRepeatedEventsAndDurationChangesKeepOneAssertion() async {
        let f = Fixture()
        f.session.setEnabled(true)
        for _ in 0..<12 { f.session.refreshPower() }
        f.session.chooseDuration(.hour)
        XCTAssertEqual(f.session.remainingMinutes(), 60)
        f.session.woke()
        f.session.chooseDuration(.indefinite)
        XCTAssertEqual(f.assertions.calls, [.acquire, .inspect(1)])
        XCTAssertEqual(f.assertions.live, [1])
        XCTAssertEqual(f.clock.pendingCount, 0)
        XCTAssertEqual(f.session.state, .active)
    }

    @MainActor
    func testPausedHourResumesOnlyForRemainingTime() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.clock.advance(20 * 60)
        f.power.snapshot = .init(source: .battery, battery: .percent(75))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .paused([.needsExternalPower]))
        XCTAssertNotNil(f.session.request)
        XCTAssertTrue(f.assertions.live.isEmpty)

        f.clock.advance(25 * 60)
        f.power.snapshot = Fixture.external
        f.session.refreshPower()
        XCTAssertEqual(f.session.remainingMinutes(), 15)
        XCTAssertEqual(f.session.state, .active)
        f.clock.advance(15 * 60)
        f.clock.fireLast()
        XCTAssertNil(f.session.request)
        XCTAssertEqual(f.session.state, .expired)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1), .acquire, .release(2)])
    }

    @MainActor
    func testWakeChecksExpiredDeadlineBeforeTryingToResume() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.power.snapshot = .init(source: .battery, battery: .percent(65))
        f.session.refreshPower()
        f.clock.advance(3_601) // No expiration callback delivered while asleep.
        f.power.snapshot = Fixture.external
        f.session.woke()
        XCTAssertEqual(f.session.state, .expired)
        XCTAssertNil(f.session.request)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1)])
        XCTAssertEqual(f.clock.pendingCount, 0)
    }

    @MainActor
    func testManualOffDuringPauseDoesNotResume() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.power.snapshot = .init(source: .battery, battery: .percent(80))
        f.session.refreshPower()
        f.session.setEnabled(false)
        f.power.snapshot = Fixture.external
        f.session.refreshPower()
        f.clock.fireLast(evenIfCancelled: true)
        XCTAssertEqual(f.session.state, .off)
        XCTAssertNil(f.session.request)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1)])
    }

    @MainActor
    func testTwoRestrictionsAndHysteresisIncludingUnknownReading() async {
        let f = Fixture()
        f.power.snapshot = .init(source: .battery, battery: .percent(20))
        f.session.setEnabled(true)
        XCTAssertEqual(f.session.state, .paused([.needsExternalPower, .lowBattery]))
        f.session.setACOnly(false)
        XCTAssertEqual(f.session.state, .paused([.lowBattery]))
        f.power.snapshot = .unknown
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .paused([.unknownPower]))
        f.power.snapshot = .init(source: .battery, battery: .percent(24))
        f.session.retry()
        XCTAssertEqual(f.session.state, .paused([.lowBattery]))
        f.power.snapshot = .init(source: .battery, battery: .percent(25))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        f.power.snapshot = .init(source: .battery, battery: .percent(21))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        f.session.setACOnly(true)
        XCTAssertEqual(f.session.state, .paused([.needsExternalPower]))
        XCTAssertTrue(f.assertions.live.isEmpty)
    }

    @MainActor
    func testExternalPowerResetsBatteryLatchAndChargingIsNotRequired() async {
        let f = Fixture()
        f.session.setACOnly(false)
        f.power.snapshot = .init(source: .battery, battery: .percent(18))
        f.session.setEnabled(true)
        XCTAssertEqual(f.session.state, .paused([.lowBattery]))
        f.power.snapshot = .init(source: .external, battery: .percent(18))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        f.power.snapshot = .init(source: .battery, battery: .percent(21))
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls, [.acquire])
    }

    @MainActor
    func testDesktopAndMissingDataOnlyAffectPoliciesThatNeedThem() async {
        let f = Fixture()
        f.session.setEnabled(true)
        XCTAssertEqual(f.session.power.battery, .absent)
        XCTAssertEqual(f.session.state, .active)
        f.power.snapshot = .init(source: .external, battery: .unknown)
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        f.session.setACOnly(false)
        f.power.snapshot = .init(source: .battery, battery: .unknown)
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .paused([.unknownPower]))
        f.session.setProtectBattery(false)
        f.power.snapshot = .unknown
        f.session.refreshPower()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1), .acquire])
    }

    @MainActor
    func testHourUsesContinuousTimeNotWallClock() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        let originalEnd = f.session.estimatedEnd()
        f.clock.now.addTimeInterval(-7_200)
        f.session.civilTimeChanged()
        XCTAssertEqual(f.session.remainingMinutes(), 60)
        XCTAssertEqual(f.session.estimatedEnd(), originalEnd?.addingTimeInterval(-7_200))
        XCTAssertEqual(f.clock.events.count, 1)
        f.clock.advance(3_600)
        f.clock.fireLast()
        XCTAssertEqual(f.session.state, .expired)
    }

    @MainActor
    func testStaleTimerCannotExpireReplacement() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        let superseded = f.clock.events[0]
        f.clock.advance(60)
        f.session.chooseDuration(.indefinite)
        f.session.chooseDuration(.hour)
        XCTAssertTrue(superseded.cancelled)
        XCTAssertEqual(f.clock.pendingCount, 1)
        f.clock.advance(3_540)
        superseded.fire(evenIfCancelled: true)
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.session.remainingMinutes(), 1)
        f.clock.advance(60)
        f.clock.fireLast()
        XCTAssertEqual(f.session.state, .expired)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1)])
    }

    @MainActor
    func testWallDeadlinePreservesInstantAndRearmsAfterClockMovesBack() async throws {
        let f = Fixture()
        let utc = calendar(in: "UTC")
        let time = try XCTUnwrap(CivilTime(hour: 18, minute: 0))
        let date = try XCTUnwrap(utc.date(bySettingHour: 18, minute: 0, second: 0, of: f.clock.now))
        let option = WallTimeResolver.Option(date: date, occurrence: .first)
        XCTAssertTrue(f.session.confirmUntil(option, time: time, calendar: utc, enableIfOff: true))
        let old = f.clock.events[0]
        f.clock.now.addTimeInterval(-600)
        f.session.civilTimeChanged()
        XCTAssertTrue(old.cancelled)
        XCTAssertEqual(f.session.estimatedEnd(), date)
        XCTAssertEqual(f.session.remainingMinutes(), 70)
        old.fire(evenIfCancelled: true)
        XCTAssertEqual(f.session.state, .active)
        f.clock.now = date
        f.session.civilTimeChanged()
        XCTAssertEqual(f.session.state, .expired)
        XCTAssertTrue(f.assertions.live.isEmpty)
    }

    @MainActor
    func testEarlyCallbackIsRearmedWithoutReacquiring() async {
        let f = Fixture()
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.clock.fireLast()
        XCTAssertEqual(f.clock.pendingCount, 1)
        XCTAssertEqual(f.clock.events.last?.delay, .seconds(3_600))
        XCTAssertEqual(f.assertions.calls, [.acquire])
    }

    @MainActor
    func testPreparedWallTimeRequiresNewConfirmationWhenStale() async throws {
        let f = Fixture()
        let utc = calendar(in: "UTC")
        let time = try XCTUnwrap(CivilTime(hour: 17, minute: 1))
        let date = f.clock.now.addingTimeInterval(60)
        let option = WallTimeResolver.Option(date: date, occurrence: .first)
        XCTAssertTrue(f.session.confirmUntil(option, time: time, calendar: utc, enableIfOff: false))
        XCTAssertNil(f.session.request)
        XCTAssertTrue(f.clock.events.isEmpty)
        XCTAssertEqual(f.session.preparedUntil, date)
        f.clock.advance(61)
        XCTAssertFalse(f.session.setEnabled(true))
        XCTAssertFalse(f.session.confirmUntil(option, time: time, calendar: utc, enableIfOff: true))
        XCTAssertTrue(f.assertions.calls.isEmpty)
    }

    @MainActor
    func testCreateFailureAndInvalidIDStayYellowUntilRetry() async {
        let f = Fixture()
        f.assertions.nextAcquire = .fail
        f.session.setEnabled(true)
        XCTAssertEqual(f.session.state, .acquireFailed)
        XCTAssertNotNil(f.session.request)
        f.assertions.nextAcquire = .invalid
        f.session.retry()
        XCTAssertEqual(f.session.state, .acquireFailed)
        f.assertions.nextAcquire = .success
        f.session.retry()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls, [.acquire, .acquire, .acquire])
    }

    @MainActor
    func testReleaseFailureIsUnconfirmedAndNoNewAssertionMayBeCreated() async {
        let f = Fixture()
        f.session.setEnabled(true)
        f.assertions.canRelease = false
        f.session.setEnabled(false)
        XCTAssertEqual(f.session.state, .releaseUnconfirmed)
        XCTAssertNil(f.session.request)
        f.session.setEnabled(true)
        XCTAssertEqual(f.session.state, .releaseUnconfirmed)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1), .inspect(1), .release(1)])
        f.assertions.canRelease = true
        f.session.retry()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls.suffix(3), [.inspect(1), .release(1), .acquire])
        XCTAssertEqual(f.assertions.live, [2])
    }

    @MainActor
    func testConfirmedMissingAfterReleaseFailureDoesNotReleaseAgain() async {
        let f = Fixture()
        f.session.setEnabled(true)
        f.assertions.canRelease = false
        f.session.setEnabled(false)
        f.assertions.live.removeAll()
        f.session.retry()
        XCTAssertEqual(f.session.state, .off)
        XCTAssertEqual(f.assertions.calls, [.acquire, .release(1), .inspect(1)])
    }

    @MainActor
    func testWakeDoesNotDuplicateAnUnverifiableAssertion() async {
        let f = Fixture()
        f.session.setEnabled(true)
        f.assertions.reportedPresence = .unknown
        f.session.woke()
        XCTAssertEqual(f.session.state, .assertionUnverified)
        f.session.retry()
        XCTAssertEqual(f.assertions.calls, [.acquire, .inspect(1), .inspect(1)])
        f.assertions.reportedPresence = nil
        f.assertions.live.removeAll()
        f.session.woke()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls.suffix(2), [.inspect(1), .acquire])
        XCTAssertEqual(f.assertions.live, [2])
    }

    @MainActor
    func testInactiveAssertionIsReleasedBeforeReplacement() async {
        let f = Fixture()
        f.session.setEnabled(true)
        f.assertions.reportedPresence = .inactive
        f.session.woke()
        XCTAssertEqual(f.session.state, .active)
        XCTAssertEqual(f.assertions.calls, [.acquire, .inspect(1), .release(1), .acquire])
    }

    @MainActor
    func testFiftySimulatedCyclesAndStopCancelAllWork() async {
        let f = Fixture()
        for _ in 0..<50 {
            f.session.setEnabled(true)
            XCTAssertEqual(f.assertions.live.count, 1)
            f.session.setEnabled(false)
            XCTAssertTrue(f.assertions.live.isEmpty)
        }
        XCTAssertEqual(f.assertions.calls.count, 100)
        f.session.chooseDuration(.hour)
        f.session.setEnabled(true)
        f.session.stop()
        f.session.stop()
        f.clock.fireLast(evenIfCancelled: true)
        f.session.setEnabled(true)
        f.session.woke()
        XCTAssertEqual(f.session.state, .off)
        XCTAssertNil(f.session.request)
        XCTAssertTrue(f.assertions.live.isEmpty)
        XCTAssertEqual(f.clock.pendingCount, 0)
        XCTAssertEqual(f.assertions.calls.count, 102)
    }
}

func calendar(in zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

@MainActor
private struct Fixture {
    static let external = PowerSnapshot(source: .external, battery: .absent)
    let power = TestPower()
    let assertions = TestAssertions()
    let lid = TestLid()
    let clock = TestClock()
    let store: TestPreferences
    let session: SessionController

    init(preferences: Preferences = Preferences()) {
        store = TestPreferences(preferences)
        session = SessionController(clock: clock, store: store, assertions: assertions, lid: lid,
                                    readPower: { [power] in power.snapshot })
    }
}

@MainActor
private final class TestLid: LidSleepControl {
    enum Call { case prevent, restore }
    var calls: [Call] = []
    var hasLid = true
    var lidPosition: LidPosition = .open
    var canPrevent = true
    var canRestore = true

    func prevent() -> Bool {
        calls.append(.prevent)
        return canPrevent
    }

    func restore() -> Bool {
        calls.append(.restore)
        return canRestore
    }
}

@MainActor
private final class TestPower {
    var snapshot = Fixture.external
}

@MainActor
private final class TestPreferences: PreferencesStore {
    var saved: Preferences
    private(set) var writes = 0
    init(_ preferences: Preferences) { saved = preferences }
    func load() -> Preferences { saved }
    func save(_ preferences: Preferences) {
        saved = preferences
        writes += 1
    }
}

private final class TestAssertions: PowerAssertion {
    enum Call: Equatable {
        case acquire, inspect(UInt32), release(UInt32)
    }
    enum Acquire { case success, fail, invalid }
    var nextAcquire: Acquire = .success
    var canRelease = true
    var reportedPresence: AssertionPresence?
    var calls: [Call] = []
    var live: Set<UInt32> = []
    private var next: UInt32 = 1

    func acquire() -> UInt32? {
        calls.append(.acquire)
        switch nextAcquire {
        case .fail: return nil
        case .invalid: return 0
        case .success:
            defer { next += 1 }
            live.insert(next)
            return next
        }
    }

    func inspect(_ id: UInt32) -> AssertionPresence {
        calls.append(.inspect(id))
        return reportedPresence ?? (live.contains(id) ? .active : .missing)
    }

    func release(_ id: UInt32) -> Bool {
        calls.append(.release(id))
        return canRelease && live.remove(id) != nil
    }
}

@MainActor
private final class TestClock: FaroClock {
    @MainActor
    final class Event {
        let delay: Duration
        let action: @MainActor () -> Void
        var cancelled = false

        init(delay: Duration, action: @escaping @MainActor () -> Void) {
            self.delay = delay
            self.action = action
        }

        func fire(evenIfCancelled: Bool) {
            if !cancelled || evenIfCancelled { action() }
        }
    }

    var now = ISO8601DateFormatter().date(from: "2026-02-01T17:00:00Z")!
    var elapsed: Duration = .zero
    private(set) var events: [Event] = []
    var pendingCount: Int { events.filter { !$0.cancelled }.count }

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> () -> Void {
        let event = Event(delay: delay, action: action)
        events.append(event)
        return { event.cancelled = true }
    }

    func advance(_ seconds: TimeInterval) {
        elapsed += .seconds(seconds)
        now.addTimeInterval(seconds)
    }

    func fireLast(evenIfCancelled: Bool = false) {
        events.last?.fire(evenIfCancelled: evenIfCancelled)
    }
}
