import AppKit
import OSLog

@MainActor
final class AppCoordinator {
    private let logger = Logger(subsystem: "com.benjamin.CalendarBar", category: "lifecycle")
    private let store: TimelineStore
    private let updates: UpdateController
    private let statusItem: StatusItemController
    private let popover: PopoverCoordinator
    private let reminders: ReminderCoordinator
    private let systemEvents: SystemEventMonitor

    init() {
        let store = TimelineStore()
        let actions = EventActionHandler()
        let updates = UpdateController()
        let statusItem = StatusItemController(store: store)
        let popover = PopoverCoordinator(
            store: store,
            actions: actions,
            anchorButton: { [weak statusItem] in statusItem?.button }
        )
        self.store = store
        self.updates = updates
        self.statusItem = statusItem
        self.popover = popover
        reminders = ReminderCoordinator(store: store, actions: actions)
        systemEvents = SystemEventMonitor()
        configureCallbacks()
    }

    func start() {
        reminders.start()
        systemEvents.start()
        store.refresh()
        logger.info("CalendarBar started")
    }

    func stop() {
        systemEvents.stop()
        reminders.stop()
        popover.stop()
        statusItem.stop()
        logger.info("CalendarBar stopped")
    }

    private func configureCallbacks() {
        statusItem.onTogglePanel = { [weak self] _ in self?.popover.toggle() }
        statusItem.onShowContextMenu = { [weak self] in self?.popover.close() }
        statusItem.onRefresh = { [weak self] in self?.store.refresh() }
        statusItem.onCheckForUpdates = { [weak self] in self?.updates.checkForUpdates() }
        statusItem.canCheckForUpdates = { [weak self] in self?.updates.canCheckForUpdates == true }
        statusItem.onQuit = { NSApp.terminate(nil) }

        systemEvents.onCalendarStoreChange = { [weak self] in
            self?.store.scheduleRepositoryRefresh()
        }
        systemEvents.onClockChange = { [weak self] in self?.handleTimeBoundary() }
        systemEvents.onDayChange = { [weak self] in self?.handleTimeBoundary() }
        systemEvents.onWake = { [weak self] in self?.handleTimeBoundary() }
    }

    private func handleTimeBoundary() {
        store.refresh()
        reminders.handleSystemTimeChange()
    }
}
