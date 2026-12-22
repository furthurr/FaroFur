import Foundation
import CoreFoundation

enum DurationChoice: String, CaseIterable, Identifiable {
    case indefinite, hour, until

    var id: Self { self }
    var title: String {
        switch self {
        case .indefinite: "Indefinida"
        case .hour: "1 hora"
        case .until: "Hasta…"
        }
    }
}

enum RepeatedTime: String {
    case first, last
}

struct CivilTime: Equatable {
    let hour: Int
    let minute: Int

    init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }
}

struct Preferences: Equatable {
    var duration: DurationChoice = .indefinite
    var time = CivilTime(hour: 18, minute: 0)!
    var repeatedTime: RepeatedTime = .first
    var acOnly = true
    var protectBattery = true

    init() {}

    init(stored: [String: Any]) {
        if let raw = stored["duration"] as? String, let choice = DurationChoice(rawValue: raw) {
            duration = choice
        }
        if let hour = Self.integer(stored["hour"]), let minute = Self.integer(stored["minute"]),
           let valid = CivilTime(hour: hour, minute: minute) {
            time = valid
        }
        if let raw = stored["repeatedTime"] as? String, let choice = RepeatedTime(rawValue: raw) {
            repeatedTime = choice
        }
        acOnly = Self.boolean(stored["acOnly"]) ?? acOnly
        protectBattery = Self.boolean(stored["protectBattery"]) ?? protectBattery
    }

    var stored: [String: Any] {
        ["duration": duration.rawValue, "hour": time.hour, "minute": time.minute,
         "repeatedTime": repeatedTime.rawValue, "acOnly": acOnly, "protectBattery": protectBattery]
    }

    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID()
        else { return nil }
        return Int(exactly: number.doubleValue)
    }

    private static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID()
        else { return nil }
        return number.boolValue
    }
}

@MainActor
protocol PreferencesStore {
    func load() -> Preferences
    func save(_ preferences: Preferences)
}

@MainActor
final class DefaultsPreferencesStore: PreferencesStore {
    private let defaults: UserDefaults
    private let key = "FaroFur.preferences.v1"

    init(defaults: UserDefaults) { self.defaults = defaults }

    func load() -> Preferences {
        Preferences(stored: defaults.dictionary(forKey: key) ?? [:])
    }

    func save(_ preferences: Preferences) {
        defaults.set(preferences.stored, forKey: key)
    }
}
