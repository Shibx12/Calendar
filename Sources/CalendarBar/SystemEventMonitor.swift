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
        observers.append(
            NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.onCalendarStoreChange?() }
            }
        )
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name.NSSystemClockDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.onClockChange?() }
            }
        )
        observers.append(
            NotificationCenter.default.addObserver(
                forName: .NSCalendarDayChanged,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.onDayChange?() }
            }
        )
        workspaceObservers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.onWake?() }
            }
        )
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        workspaceObservers.removeAll()
    }
}
