import AppKit

@main
enum FaroFurApp {
    @MainActor
    static func main() {
        if CommandLine.arguments.dropFirst() == [LidSleepGuard.argument] {
            LidSleepGuard.run()
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let power = PowerMonitor()
    private lazy var session = SessionController(
        clock: SystemFaroClock(),
        store: DefaultsPreferencesStore(defaults: .standard),
        assertions: IOKitAssertion(),
        lid: NativeLidSleep(),
        readPower: { [power] in power.read() }
    )
    private let login = LoginController(service: SystemLoginService())
    private var statusItem: FaroStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        power.onChange = { [weak self] in self?.session.refreshPower() }
        power.start()
        session.refreshPower()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(civilTimeChanged), name: name, object: nil)
        }
        statusItem = FaroStatusItem(session: session, login: login, updates: SparkleUpdates()) { [weak self] in
            self?.power.start()
            self?.session.retry()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        login.refresh()
    }

    @objc nonisolated private func didWake(_ notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, statusItem != nil else { return }
            power.start()
            session.woke()
        }
    }

    @objc private func displaysChanged(_ notification: Notification) {
        if session.closedLidRequested { session.refreshPower() }
    }

    @objc nonisolated private func civilTimeChanged(_ notification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, statusItem != nil else { return }
            session.civilTimeChanged()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        power.stop()
        statusItem?.stop()
        statusItem = nil
    }
}
