enum PowerSource: Equatable {
    case external, battery, unknown
}

enum InternalBattery: Equatable {
    case absent, percent(Int), unknown
}

struct PowerSnapshot: Equatable {
    let source: PowerSource
    let battery: InternalBattery

    static let unknown = Self(source: .unknown, battery: .unknown)
}

enum PowerLimit: Equatable {
    case needsExternalPower, lowBattery, unknownPower

    var title: String {
        switch self {
        case .needsExternalPower: "En pausa: sin corriente"
        case .lowBattery: "En pausa por batería baja"
        case .unknownPower: "Alimentación desconocida"
        }
    }

    var advice: String {
        switch self {
        case .needsExternalPower: "Conecta la corriente o desactiva «Solo con corriente»."
        case .lowBattery: "Conecta la corriente o espera a que la batería alcance el 25 %."
        case .unknownPower: "Comprueba la alimentación de la Mac y vuelve a intentar."
        }
    }
}

struct PowerPolicy {
    private var lowBatteryLatched = false

    mutating func limits(for power: PowerSnapshot, preferences: Preferences) -> [PowerLimit] {
        var limits: [PowerLimit] = []
        if preferences.acOnly && power.source == .battery { limits.append(.needsExternalPower) }

        if !preferences.protectBattery || power.source == .external {
            lowBatteryLatched = false
        } else if power.source == .battery {
            switch power.battery {
            case .absent:
                lowBatteryLatched = false
            case let .percent(level) where (0...100).contains(level):
                if level <= 20 { lowBatteryLatched = true }
                if level >= 25 { lowBatteryLatched = false }
                if lowBatteryLatched { limits.append(.lowBattery) }
            default:
                limits.append(.unknownPower)
            }
        }

        if power.source == .unknown && (preferences.acOnly || preferences.protectBattery) {
            limits.append(.unknownPower)
        }
        return limits
    }
}

protocol PowerAssertion {
    func acquire() -> UInt32?
    func inspect(_ id: UInt32) -> AssertionPresence
    func release(_ id: UInt32) -> Bool
}

enum AssertionPresence: Equatable {
    case active, inactive, missing, unknown
}

enum LidPosition: Equatable {
    case open, closed, unknown
}

@MainActor
protocol LidSleepControl: AnyObject {
    var hasLid: Bool { get }
    var lidPosition: LidPosition { get }
    func prevent() -> Bool
    func restore() -> Bool
}
