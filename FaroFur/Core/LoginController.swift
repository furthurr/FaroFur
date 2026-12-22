import Combine

enum LoginStatus: Equatable {
    case disabled, enabled, needsApproval, unavailable

    var requested: Bool { self == .enabled || self == .needsApproval }

    var guidance: String? {
        switch self {
        case .needsApproval: "Autoriza FaroFur en Ajustes del Sistema → General → Ítems de inicio."
        case .unavailable: "El inicio automático no está disponible. Abre FaroFur desde Aplicaciones."
        default: nil
        }
    }
}

@MainActor
protocol LoginService {
    var status: LoginStatus { get }
    func register() throws
    func unregister() throws
}

@MainActor
final class LoginController: ObservableObject {
    @Published private(set) var status: LoginStatus = .disabled
    @Published private(set) var operationError: String?

    private let service: LoginService

    init(service: LoginService) { self.service = service }

    func refresh() {
        let current = service.status
        if current != status {
            status = current
            operationError = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        operationError = nil
        let current = service.status
        if current != .unavailable, enabled != current.requested {
            do {
                if enabled { try service.register() } else { try service.unregister() }
            } catch {
                // Do not display arbitrary error details (which may include a local path).
                operationError = enabled
                    ? "macOS no confirmó el registro de FaroFur. Comprueba los Ítems de inicio y vuelve a intentar."
                    : "macOS no confirmó la retirada. Comprueba los Ítems de inicio y vuelve a intentar."
            }
        }
        status = service.status
    }
}
