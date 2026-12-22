import Foundation

@MainActor
protocol FaroClock {
    var now: Date { get }
    var elapsed: Duration { get }
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> () -> Void
}

@MainActor
final class SystemFaroClock: FaroClock {
    private let continuous = ContinuousClock()
    private let origin = ContinuousClock.now

    var now: Date { Date() }
    var elapsed: Duration { origin.duration(to: continuous.now) }

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> () -> Void {
        let deadline = continuous.now.advanced(by: delay)
        let task = Task { @MainActor [continuous] in
            do {
                try await continuous.sleep(until: deadline, tolerance: .milliseconds(200))
                try Task.checkCancellation()
                action()
            } catch {
                // Replacing or ending a request cancels its only scheduled expiration.
            }
        }
        return { task.cancel() }
    }
}

struct WallTimeResolver {
    struct Option: Equatable, Identifiable {
        let date: Date
        let occurrence: RepeatedTime
        var id: Date { date }
    }

    enum Resolution: Equatable {
        case available([Option])
        case nonexistent
    }

    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func resolve(_ time: CivilTime, after now: Date, calendar: Calendar) -> Resolution {
        let today = calendar.startOfDay(for: now)
        let todayOptions = options(time, on: today, calendar: calendar)
        let future = todayOptions.filter { $0.date > now }
        if !future.isEmpty { return .available(future) }

        let clock = calendar.dateComponents([.hour, .minute], from: now)
        let minuteOfDay = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        if todayOptions.isEmpty && time.hour * 60 + time.minute > minuteOfDay {
            return .nonexistent
        }
        guard let tomorrow = calendar.dateInterval(of: .day, for: now)?.end else {
            return .nonexistent
        }
        let next = options(time, on: tomorrow, calendar: calendar)
        return next.isEmpty ? .nonexistent : .available(next)
    }

    private static func options(_ time: CivilTime, on day: Date, calendar: Calendar) -> [Option] {
        let match = DateComponents(hour: time.hour, minute: time.minute, second: 0)
        func occurrence(_ policy: Calendar.RepeatedTimePolicy) -> Date? {
            guard let date = calendar.nextDate(after: day.addingTimeInterval(-1), matching: match,
                                               matchingPolicy: .strict, repeatedTimePolicy: policy),
                  calendar.isDate(date, inSameDayAs: day),
                  calendar.component(.hour, from: date) == time.hour,
                  calendar.component(.minute, from: date) == time.minute else { return nil }
            return date
        }
        guard let first = occurrence(.first) else { return [] }
        var results = [Option(date: first, occurrence: .first)]
        if let last = occurrence(.last), last > first {
            results.append(Option(date: last, occurrence: .last))
        }
        return results
    }
}
