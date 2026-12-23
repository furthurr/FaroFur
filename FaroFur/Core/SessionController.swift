import Combine
import Foundation

enum SessionState: Equatable {
    case off
    case expired
    case active
    case paused([PowerLimit])
    case acquireFailed
    case releaseUnconfirmed
    case assertionUnverified
    case lidActivationFailed
    case lidReleaseUnconfirmed

    var label: String {
        switch self {
        case .off: "Desactivada"
        case .expired: "Tiempo cumplido"
        case .active: "Activa"
        case let .paused(limits): limits.first?.title ?? "En pausa"
        case .acquireFailed: "No se pudo activar"
        case .releaseUnconfirmed: "No se pudo confirmar la desactivación"
        case .assertionUnverified: "No se pudo verificar la aserción"
        case .lidActivationFailed: "No se pudo activar el modo de tapa cerrada"
        case .lidReleaseUnconfirmed: "No se pudo restaurar el reposo al cerrar la tapa"
        }
    }

    var advice: String? {
        switch self {
        case let .paused(limits): limits.map(\.advice).joined(separator: "\n")
        case .acquireFailed: "macOS no confirmó la aserción. Puedes reintentar."
        case .releaseUnconfirmed: "Puedes reintentar o cerrar FaroFur para terminar el proceso."
        case .assertionUnverified: "FaroFur no creará otra aserción hasta comprobar la anterior."
        case .lidActivationFailed: "La protección por inactividad sigue activa. Deja la tapa abierta y reintenta."
        case .lidReleaseUnconfirmed: "Mantén la tapa abierta y reintenta. Si el problema continúa, reinicia la Mac."
        default: nil
        }
    }

    var canRetry: Bool {
        switch self {
        case .paused(let limits): limits.contains(.unknownPower)
        case .acquireFailed, .releaseUnconfirmed, .assertionUnverified,
             .lidActivationFailed, .lidReleaseUnconfirmed: true
        default: false
        }
    }
}

enum SessionDeadline: Equatable {
    case indefinite
    case elapsed(Duration)
    case wall(Date)
}

struct SessionRequest: Equatable {
    let startedAt: Date
    let deadline: SessionDeadline
}

@MainActor
final class SessionController: ObservableObject {
    @Published private(set) var state: SessionState = .off
    @Published private(set) var request: SessionRequest?
    @Published private(set) var preferences: Preferences
    @Published private(set) var power: PowerSnapshot = .unknown
    @Published private(set) var closedLidRequested = false
    @Published private(set) var preparedUntil: Date?
    @Published private(set) var civilRevision = 0
    private(set) var assertedSince: Date?

    private let clock: FaroClock
    private let store: PreferencesStore
    private let assertions: PowerAssertion
    private let lid: LidSleepControl
    private var lidEngaged = false
    private let readPower: () -> PowerSnapshot
    private var powerPolicy = PowerPolicy()
    private var limits: [PowerLimit] = []
    private var assertionID: UInt32?
    private var assertedAtElapsed: Duration?
    private var cleanupPending = false
    private var verificationPending = false
    private var idleState: SessionState = .off
    private var cancelExpiration: (() -> Void)?
    private var expirationGeneration = 0
    private var stopped = false

    init(clock: FaroClock, store: PreferencesStore, assertions: PowerAssertion, lid: LidSleepControl,
         readPower: @escaping () -> PowerSnapshot) {
        self.clock = clock
        self.store = store
        self.assertions = assertions
        self.lid = lid
        self.readPower = readPower
        preferences = store.load()
    }

    var now: Date { clock.now }
    var hasLid: Bool { lid.hasLid }

    var lidStatus: String? {
        guard closedLidRequested, state != .lidReleaseUnconfirmed else { return nil }
        if power.source != .external { return "Tapa cerrada en pausa: conecta la corriente." }
        guard lidEngaged, state == .active else { return nil }
        return "Modo de tapa cerrada activo."
    }

    func setClosedLid(_ enabled: Bool) {
        guard !stopped, request != nil, hasLid, enabled != closedLidRequested else { return }
        closedLidRequested = enabled
        refreshPower()
    }

    // False means the caller should present the wall-time confirmation instead.
    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        guard !stopped else { return true }
        if enabled {
            guard request == nil else { return true }
            switch preferences.duration {
            case .indefinite: start(.indefinite)
            case .hour: start(.elapsed(clock.elapsed + .seconds(3_600)))
            case .until:
                guard let date = preparedUntil, date > clock.now else {
                    preparedUntil = nil
                    return false
                }
                preparedUntil = nil
                start(.wall(date))
            }
        } else {
            idleState = .off
            endRequest()
            reconcile()
        }
        return true
    }

    func chooseDuration(_ choice: DurationChoice) {
        guard !stopped, choice != .until, choice != preferences.duration else { return }
        expireIfNeeded()
        preferences.duration = choice
        store.save(preferences)
        preparedUntil = nil
        if request != nil {
            changeDeadline(choice == .indefinite ? .indefinite : .elapsed(clock.elapsed + .seconds(3_600)))
        } else {
            reconcile()
        }
    }

    @discardableResult
    func confirmUntil(_ option: WallTimeResolver.Option, time: CivilTime, calendar: Calendar,
                      enableIfOff: Bool) -> Bool {
        guard !stopped,
              case let .available(options) = WallTimeResolver.resolve(time, after: clock.now, calendar: calendar),
              options.contains(option) else { return false }
        expireIfNeeded()
        preferences.duration = .until
        preferences.time = time
        preferences.repeatedTime = option.occurrence
        store.save(preferences)
        if request != nil {
            changeDeadline(.wall(option.date))
        } else if enableIfOff {
            start(.wall(option.date))
        } else {
            preparedUntil = option.date
            reconcile()
        }
        return true
    }

    func setACOnly(_ value: Bool) {
        guard !stopped, preferences.acOnly != value else { return }
        preferences.acOnly = value
        store.save(preferences)
        refreshPower()
    }

    func setProtectBattery(_ value: Bool) {
        guard !stopped, preferences.protectBattery != value else { return }
        preferences.protectBattery = value
        store.save(preferences)
        refreshPower()
    }

    func refreshPower() {
        guard !stopped else { return }
        expireIfNeeded()
        samplePower()
        reconcile()
    }

    func retry() {
        guard !stopped else { return }
        expireIfNeeded()
        samplePower()
        reconcile(verify: true)
    }

    func woke() {
        guard !stopped else { return }
        expireIfNeeded()
        samplePower()
        reconcile(verify: true)
        armExpiration()
        civilRevision += 1
    }

    func civilTimeChanged() {
        guard !stopped else { return }
        if let date = preparedUntil, date <= clock.now { preparedUntil = nil }
        if case .wall = request?.deadline {
            if expireIfNeeded() { reconcile() }
            armExpiration()
        }
        civilRevision += 1
    }

    func prepareForPanel() {
        guard !stopped else { return }
        if expireIfNeeded() { reconcile() }
        if let date = preparedUntil, date <= clock.now { preparedUntil = nil }
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        idleState = .off
        endRequest()
        reconcile()
    }

    func estimatedEnd() -> Date? {
        switch request?.deadline {
        case .wall(let date): date
        case .elapsed(let at): clock.now.addingTimeInterval(max(0, (at - clock.elapsed).secondsValue))
        default: nil
        }
    }

    func remainingMinutes() -> Int? {
        guard let delay = remaining() else { return nil }
        return Int(ceil(max(0, delay.secondsValue) / 60))
    }

    func activeMinutes() -> Int? {
        guard state == .active, let start = assertedAtElapsed else { return nil }
        return Int(max(0, (clock.elapsed - start).secondsValue) / 60)
    }

    private func start(_ deadline: SessionDeadline) {
        request = SessionRequest(startedAt: clock.now, deadline: deadline)
        samplePower()
        armExpiration()
        reconcile()
    }

    private func changeDeadline(_ deadline: SessionDeadline) {
        guard let request else { return }
        self.request = SessionRequest(startedAt: request.startedAt, deadline: deadline)
        armExpiration()
        reconcile()
    }

    private func samplePower() {
        let reading = readPower()
        if reading != power { power = reading }
        limits = powerPolicy.limits(for: reading, preferences: preferences)
    }

    private func remaining() -> Duration? {
        switch request?.deadline {
        case .wall(let date): .seconds(date.timeIntervalSince(clock.now))
        case .elapsed(let at): at - clock.elapsed
        default: nil
        }
    }

    @discardableResult
    private func expireIfNeeded() -> Bool {
        guard let delay = remaining(), delay <= .zero else { return false }
        idleState = .expired
        endRequest()
        return true
    }

    private func endRequest() {
        if closedLidRequested { closedLidRequested = false }
        if request != nil { request = nil }
        invalidateExpiration()
    }

    private func invalidateExpiration() {
        expirationGeneration += 1
        cancelExpiration?()
        cancelExpiration = nil
    }

    private func armExpiration() {
        invalidateExpiration()
        guard let delay = remaining() else { return }
        let generation = expirationGeneration
        cancelExpiration = clock.schedule(after: max(.zero, delay)) { [weak self] in
            guard let self, generation == expirationGeneration else { return }
            if expireIfNeeded() { reconcile() } else { armExpiration() }
        }
    }

    private func reconcile(verify: Bool = false) {
        let base = reconcileAssertion(verify: verify)
        let needsLid = base == .active && closedLidRequested && power.source == .external
        if (!needsLid || state == .lidReleaseUnconfirmed) && !restoreLidIfNeeded() { return }
        if needsLid {
            let lidPosition = lid.lidPosition
            guard lid.prevent() else {
                if restoreLidIfNeeded() {
                    // With the lid open the override is not needed yet, so an
                    // unconfirmed prevent() is a normal retryable wait. A
                    // closed (or unknown) lid needs the override now.
                    publish(lidPosition == .open ? base : .lidActivationFailed)
                }
                return
            }
            lidEngaged = true
        }
        publish(base)
    }

    private func restoreLidIfNeeded() -> Bool {
        guard lidEngaged else { return true }
        guard lid.restore() else {
            publish(.lidReleaseUnconfirmed)
            return false
        }
        lidEngaged = false
        return true
    }

    private func reconcileAssertion(verify: Bool) -> SessionState {
        let wantsAssertion = request != nil && limits.isEmpty && !stopped
        if let id = assertionID {
            if verify || cleanupPending || verificationPending {
                switch assertions.inspect(id) {
                case .missing: clearAssertion()
                case .inactive: cleanupPending = true
                case .active: verificationPending = false
                case .unknown: verificationPending = true
                }
            }
            if assertionID != nil && (!wantsAssertion || cleanupPending) {
                if assertions.release(id) {
                    clearAssertion()
                } else {
                    cleanupPending = true
                    return .releaseUnconfirmed
                }
            }
        }

        guard wantsAssertion else {
            return request == nil ? idleState : .paused(limits)
        }
        if assertionID == nil {
            guard let id = assertions.acquire(), id != 0 else { return .acquireFailed }
            assertionID = id
            assertedSince = clock.now
            assertedAtElapsed = clock.elapsed
        }
        return verificationPending ? .assertionUnverified : .active
    }

    private func clearAssertion() {
        assertionID = nil
        assertedSince = nil
        assertedAtElapsed = nil
        cleanupPending = false
        verificationPending = false
    }

    private func publish(_ newState: SessionState) {
        if state != newState { state = newState }
    }
}

private extension Duration {
    var secondsValue: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
