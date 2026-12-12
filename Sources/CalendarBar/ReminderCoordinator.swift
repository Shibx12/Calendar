import Combine
import Foundation

@MainActor
final class ReminderCoordinator {
    private let store: TimelineStore
    private let focusMonitor = FocusModeMonitor()
    private let island: ReminderIslandController
    private let delivery: ClosureReminderDelivery
    private let scheduler: ReminderScheduler
    private var cancellables = Set<AnyCancellable>()

    init(store: TimelineStore, actions: EventActionHandler) {
        self.store = store
        island = ReminderIslandController(onJoinMeeting: actions.joinMeeting)
        let delivery = ClosureReminderDelivery()
        self.delivery = delivery
        scheduler = ReminderScheduler(
            policy: DefaultReminderPolicy(),
            historyStore: UserDefaultsReminderHistoryStore(),
            reminderTimer: RunLoopReminderTimer(),
            delivery: delivery,
            dateProvider: SystemDateProvider()
        )
    }

    func start() {
        delivery.handler = { [weak self] reminder in
            guard let self else { return }
            self.focusMonitor.refresh()
            guard !self.focusMonitor.isFocusActive else { return }
            self.island.enqueue(reminder)
        }
        focusMonitor.onFocusChange = { [weak self] isActive in
            if isActive { self?.island.dismissImmediately() }
        }
        focusMonitor.start()

        store.$weekEvents
            .sink { [weak self] in self?.scheduler.update(events: $0) }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.island.dismissImmediately() }
            .store(in: &cancellables)
    }

    func handleSystemTimeChange() {
        scheduler.handleSystemTimeChange()
    }

    func stop() {
        cancellables.removeAll()
        delivery.handler = nil
        scheduler.stop()
        focusMonitor.stop()
        island.dismissImmediately()
    }
}
