import AppKit
@preconcurrency import EventKit
import Foundation

@MainActor
final class SystemEventMonitor {
    var onCalendarStoreChange: (() -> Void)?
    var onClockChange: (() -> Void)?
    var onDayChange: (() -> Void)?
    var onWake: (() -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty, workspaceObservers.isEmpty else { return }
        let center = NotificationCenter.default
        observers = [
            observe(.EKEventStoreChanged, on: center) { $0.onCalendarStoreChange?() },
            observe(.NSSystemClockDidChange, on: center) { $0.onClockChange?() },
            observe(.NSCalendarDayChanged, on: center) { $0.onDayChange?() }
        ]
        workspaceObservers = [
            observe(NSWorkspace.didWakeNotification, on: NSWorkspace.shared.notificationCenter) {
                $0.onWake?()
            }
        ]
    }

    /// Observers are delivered on the main queue, so the callback runs
    /// synchronously rather than through an extra Task hop.
    private func observe(
        _ name: Notification.Name,
        on center: NotificationCenter,
        handler: @escaping @MainActor (SystemEventMonitor) -> Void
    ) -> NSObjectProtocol {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self)
            }
        }
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        workspaceObservers.removeAll()
    }
}
