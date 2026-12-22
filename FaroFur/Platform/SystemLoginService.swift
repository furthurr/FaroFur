import ServiceManagement

@MainActor
struct SystemLoginService: LoginService {
    private let service = SMAppService.mainApp

    var status: LoginStatus {
        switch service.status {
        case .notRegistered: .disabled
        case .enabled: .enabled
        case .requiresApproval: .needsApproval
        // A missing item can still be registered on explicit user request.
        case .notFound: .notFound
        @unknown default: .unavailable
        }
    }

    func register() throws { try service.register() }
    func unregister() throws { try service.unregister() }
}
