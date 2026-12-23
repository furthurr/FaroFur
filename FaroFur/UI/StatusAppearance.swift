import AppKit
import SwiftUI

enum Signal {
    case active, attention, off

    init(_ state: SessionState) {
        switch state {
        case .active: self = .active
        case .off, .expired: self = .off
        default: self = .attention
        }
    }

    var color: NSColor {
        switch self {
        case .active: .systemGreen
        case .attention: .systemYellow
        case .off: .systemGray
        }
    }

    var symbol: String {
        switch self {
        case .active: "checkmark"
        case .attention: "exclamationmark"
        case .off: "minus"
        }
    }
}

@MainActor
enum StatusText {
    private static let locale = Locale(identifier: "es_ES")

    static func title(_ session: SessionController) -> String {
        guard session.state == .active else { return session.state.label }
        if let end = session.estimatedEnd() {
            return "Activa hasta las \(shortTime(end))"
        }
        if let start = session.assertedSince { return "Activa desde las \(shortTime(start))" }
        return session.state.label
    }

    static func detail(_ session: SessionController) -> String? {
        guard let request = session.request else { return nil }
        if let end = session.estimatedEnd(), let minutes = session.remainingMinutes() {
            let count = minutes == 1 ? "Queda 1 minuto" : "Quedan \(minutes) minutos"
            return "\(count) · \(dateAndZone(end))"
        }
        if let minutes = session.activeMinutes() {
            return minutes == 1 ? "1 minuto de actividad · Indefinida" : "\(minutes) minutos de actividad · Indefinida"
        }
        return "Solicitud indefinida desde las \(shortTime(request.startedAt))"
    }

    static func accessibilitySummary(_ session: SessionController) -> String {
        let deadline = session.estimatedEnd().map { "Vence el \(dateAndZone($0))" }
        return [title(session), session.state.advice, session.lidStatus, deadline].compactMap { $0 }.joined(separator: ". ")
    }

    static func shortTime(_ date: Date, zone: TimeZone = .current) -> String {
        format(date, zone: zone, pattern: "HH:mm")
    }

    static func dateAndZone(_ date: Date, zone: TimeZone = .current) -> String {
        let civil = format(date, zone: zone, pattern: "d MMM yyyy, HH:mm")
        let offset = format(date, zone: zone, pattern: "xxx")
        return "\(civil) · UTC\(offset)"
    }

    private static func format(_ date: Date, zone: TimeZone, pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = zone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
