import AppKit
import Combine
import SwiftUI

@MainActor
final class FaroStatusItem: NSObject, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let badge = MenuBadge()
    private let session: SessionController
    private let login: LoginController
    private let updates: SparkleUpdates?
    private let retry: () -> Void
    private var observation: AnyCancellable?
    private var refreshQueued = false

    init(session: SessionController, login: LoginController, updates: SparkleUpdates?, retry: @escaping () -> Void) {
        self.session = session
        self.login = login
        self.updates = updates
        self.retry = retry
        super.init()

        popover.behavior = .transient
        popover.delegate = self
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if let button = item.button {
            button.image = Self.menuImage()
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePanel)
            button.setAccessibilityLabel("FaroFur")
            badge.translatesAutoresizingMaskIntoConstraints = false
            badge.setAccessibilityElement(false)
            button.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.centerXAnchor.constraint(equalTo: button.centerXAnchor, constant: 8),
                badge.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                badge.widthAnchor.constraint(equalToConstant: 12),
                badge.heightAnchor.constraint(equalToConstant: 12)
            ])
        }
        refresh()
        observation = session.objectWillChange.sink { [weak self] in
            // Combine publishes before assignment; render the final state of the event.
            guard let self, !refreshQueued else { return }
            refreshQueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                refreshQueued = false
                refresh()
            }
        }
    }

    func stop() {
        observation?.cancel()
        popover.close()
        NSStatusBar.system.removeStatusItem(item)
    }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = item.button else { return }
        session.prepareForPanel()
        login.refresh()
        let host = NSHostingController(rootView: ControlPanel(
            session: session,
            login: login,
            updates: updates,
            retry: retry,
            dismiss: { [weak self] in self?.popover.performClose(nil) },
            quit: { NSApp.terminate(nil) }
        ))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        if #available(macOS 14.0, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        host.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        // Tear down minute timelines and any unconfirmed editor changes.
        popover.contentViewController = nil
    }

    private func refresh() {
        badge.signal = Signal(session.state)
        let summary = StatusText.accessibilitySummary(session)
        item.button?.setAccessibilityValue(summary)
        item.button?.toolTip = "FaroFur · \(StatusText.title(session))"
    }

    private static func menuImage() -> NSImage {
        let lighthouse = NSImage(named: "Lighthouse")
        let image = NSImage(size: NSSize(width: 28, height: 18), flipped: false) { bounds in
            let rect = NSRect(x: bounds.minX, y: bounds.minY + 1, width: 16, height: 16)
            if let lighthouse {
                lighthouse.draw(in: rect)
            } else {
                NSImage(systemSymbolName: "light.beacon.max.fill", accessibilityDescription: nil)?.draw(in: rect)
            }
            return true
        }
        // Keep macOS's automatic menu-bar foreground, including when selected.
        image.isTemplate = true
        return image
    }
}

@MainActor
private final class MenuBadge: NSView {
    var signal: Signal = .off {
        didSet { if oldValue != signal { needsDisplay = true } }
    }

    // The decoration must not intercept the status button's mouse events.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 0.5, dy: 0.5))
        signal.color.setFill()
        circle.fill()
        NSColor.labelColor.withAlphaComponent(0.28).setStroke()
        circle.lineWidth = 0.7
        circle.stroke()
        let config = NSImage.SymbolConfiguration(pointSize: 6, weight: .bold)
            .applying(.init(paletteColors: [.black]))
        if let mark = NSImage(systemSymbolName: signal.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let rect = NSRect(x: bounds.midX - mark.size.width / 2, y: bounds.midY - mark.size.height / 2,
                              width: mark.size.width, height: mark.size.height)
            mark.draw(in: rect)
        }
    }
}
