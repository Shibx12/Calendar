import Foundation
import OSLog

struct ScheduledReminder: Identifiable, Equatable, Sendable {
    let event: CalendarEvent
    let fireDate: Date

    var id: String {
        "\(event.id)|\(Int(event.startDate.timeIntervalSince1970))|\(Int(fireDate.timeIntervalSince1970))"
    }

    var eventInstanceID: String {
        "\(event.id)|\(Int(event.startDate.timeIntervalSince1970))"
    }
}

protocol ReminderPolicy: Sendable {
    func moments(events: [CalendarEvent], calendar: Calendar) -> [ScheduledReminder]
}

struct DefaultReminderPolicy: ReminderPolicy {
    func moments(
        events: [CalendarEvent],
        calendar: Calendar = .autoupdatingCurrent
    ) -> [ScheduledReminder] {
        events.flatMap { event -> [ScheduledReminder] in
            let automaticDates: [Date]
            if event.isAllDay {
                let previousDay = calendar.date(
                    byAdding: .day,
                    value: -1,
                    to: event.startDate
                ) ?? event.startDate.addingTimeInterval(-86_400)
                automaticDates = calendar.date(
                    bySettingHour: 21,
                    minute: 0,
                    second: 0,
                    of: previousDay
                ).map { [$0] } ?? []
            } else {
                automaticDates = [
                    event.startDate.addingTimeInterval(-10 * 60),
                    event.startDate.addingTimeInterval(-5 * 60)
                ]
            }
            let allDates = event.calendarAlarmDates + automaticDates
            var seenSeconds = Set<Int64>()
            return allDates.compactMap { date in
                let second = Int64(date.timeIntervalSince1970.rounded())
                guard seenSeconds.insert(second).inserted else { return nil }
                return ScheduledReminder(event: event, fireDate: date)
            }
        }
        .sorted { lhs, rhs in
            lhs.fireDate == rhs.fireDate
                ? lhs.event.startDate < rhs.event.startDate
                : lhs.fireDate < rhs.fireDate
        }
    }
}

@MainActor
protocol ReminderHistoryStore: AnyObject {
    func load() -> [String: TimeInterval]
    func save(_ history: [String: TimeInterval])
}

@MainActor
final class UserDefaultsReminderHistoryStore: ReminderHistoryStore {
    private let defaults: UserDefaults
    private let key = "firedReminderDates.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> [String: TimeInterval] {
        defaults.dictionary(forKey: key)?.compactMapValues { $0 as? TimeInterval } ?? [:]
    }

    func save(_ history: [String: TimeInterval]) {
        defaults.set(history, forKey: key)
    }
}

@MainActor
protocol ReminderTimer: AnyObject {
    func schedule(
        after interval: TimeInterval,
        action: @escaping @MainActor @Sendable () -> Void
    )
    func cancel()
}

@MainActor
final class RunLoopReminderTimer: ReminderTimer {
    private var timer: Timer?

    func schedule(
        after interval: TimeInterval,
        action: @escaping @MainActor @Sendable () -> Void
    ) {
        cancel()
        let timer = Timer(timeInterval: interval, repeats: false) { _ in
            Task { @MainActor in action() }
        }
        timer.tolerance = min(5, max(0.25, interval * 0.01))
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
    }
}

@MainActor
protocol ReminderDelivery: AnyObject {
    func deliver(_ reminder: ScheduledReminder)
}

@MainActor
final class ClosureReminderDelivery: ReminderDelivery {
    var handler: ((ScheduledReminder) -> Void)?

    func deliver(_ reminder: ScheduledReminder) {
        handler?(reminder)
    }
}

@MainActor
final class ReminderScheduler {
    private let policy: any ReminderPolicy
    private let historyStore: any ReminderHistoryStore
    private let reminderTimer: any ReminderTimer
    private let delivery: any ReminderDelivery
    private let dateProvider: any DateProvider
    private let logger = Logger.app("reminders")
    private var moments: [ScheduledReminder] = []
    private var firedReminderDates: [String: TimeInterval]

    init(
        policy: any ReminderPolicy,
        historyStore: any ReminderHistoryStore,
        reminderTimer: any ReminderTimer,
        delivery: any ReminderDelivery,
        dateProvider: any DateProvider
    ) {
        self.policy = policy
        self.historyStore = historyStore
        self.reminderTimer = reminderTimer
        self.delivery = delivery
        self.dateProvider = dateProvider
        firedReminderDates = historyStore.load()
    }

    func update(events: [CalendarEvent]) {
        moments = policy.moments(events: events, calendar: .autoupdatingCurrent)
        let now = dateProvider.now()
        pruneHistory(now: now)
        checkDueReminders(now: now)
    }

    func handleSystemTimeChange() {
        checkDueReminders(now: dateProvider.now())
    }

    func stop() {
        reminderTimer.cancel()
    }

    static func makeMoments(
        events: [CalendarEvent],
        calendar: Calendar = .autoupdatingCurrent
    ) -> [ScheduledReminder] {
        DefaultReminderPolicy().moments(events: events, calendar: calendar)
    }

    static func nextCheckInterval(nextDate: Date, now: Date) -> TimeInterval {
        max(1, nextDate.timeIntervalSince(now))
    }

    private func checkDueReminders(now: Date) {
        let due = moments.filter {
            $0.fireDate <= now && firedReminderDates[$0.id] == nil
        }
        let grouped = Dictionary(grouping: due, by: \.eventInstanceID)
        var remindersToShow: [ScheduledReminder] = []

        for group in grouped.values {
            let sorted = group.sorted { $0.fireDate < $1.fireDate }
            sorted.forEach { firedReminderDates[$0.id] = $0.fireDate.timeIntervalSince1970 }
            guard let latest = sorted.last else { continue }
            let lateness = now.timeIntervalSince(latest.fireDate)
            if lateness <= 5 * 60, latest.event.endDate > now {
                remindersToShow.append(latest)
            }
        }

        if !due.isEmpty {
            historyStore.save(firedReminderDates)
            logger.info("Handled \(due.count, privacy: .public) due reminder moments")
        }
        remindersToShow
            .sorted { $0.fireDate < $1.fireDate }
            .forEach(delivery.deliver)
        scheduleNextCheck(now: now)
    }

    private func scheduleNextCheck(now: Date) {
        reminderTimer.cancel()
        let nextDate = moments
            .filter { $0.fireDate > now && firedReminderDates[$0.id] == nil }
            .map(\.fireDate)
            .min()
        guard let nextDate else { return }
        let interval = Self.nextCheckInterval(nextDate: nextDate, now: now)
        logger.debug("Next reminder check in \(interval, privacy: .public) seconds")
        reminderTimer.schedule(after: interval) { [weak self] in
            guard let self else { return }
            self.checkDueReminders(now: self.dateProvider.now())
        }
    }

    private func pruneHistory(now: Date) {
        let cutoff = now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970
        let retained = firedReminderDates.filter { $0.value >= cutoff }
        guard retained.count != firedReminderDates.count else { return }
        firedReminderDates = retained
        historyStore.save(retained)
    }
}
