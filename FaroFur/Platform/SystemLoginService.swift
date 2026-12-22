import ServiceManagement

@MainActor
struct SystemLoginService: LoginService {
    private let service = SMAppService.mainApp

    var status: LoginStatus {
        switch service.status {
        case .notRegistered: .disabled
        case .enabled: .enabled
        case .requiresApproval: .needsApproval
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    func register() throws { try service.register() }
    func unregister() throws { try service.unregister() }
}
