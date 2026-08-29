import AppKit
import Combine
import Foundation
import OSLog

protocol DateProvider: Sendable {
    func now() -> Date
}

struct SystemDateProvider: DateProvider {
    func now() -> Date { Date() }
}

@MainActor
final class TimelineStore: ObservableObject {
    @Published private(set) var access: CalendarAccess = .unknown
    @Published private(set) var calendars: [CalendarChoice] = []
    @Published private(set) var weekEvents: [CalendarEvent] = []
    @Published private(set) var menuEvents: [CalendarEvent] = []
    @Published private(set) var now = Date()
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastErrorMessage: String?

    let preferences: Preferences

    private let repository: any CalendarRepository
    private let dateProvider: any DateProvider
    private let logger = Logger(subsystem: "com.benjamin.CalendarBar", category: "timeline")
    private var statusUpdateTimer: Timer?
    private var eventStoreRefreshTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var isFetchInFlight = false
    private var needsRefreshAfterFetch = false
    private var lastSuccessfulRefresh: Date?
    private var cancellables = Set<AnyCancellable>()
    convenience init() {
        self.init(
            repository: EventKitCalendarRepository(),
            preferences: Preferences(),
            dateProvider: SystemDateProvider()
        )
    }

    init(
        repository: any CalendarRepository,
        preferences: Preferences,
        dateProvider: any DateProvider = SystemDateProvider()
    ) {
        self.repository = repository
        self.preferences = preferences
        self.dateProvider = dateProvider
        now = dateProvider.now()
        observePreferences()
    }

    isolated deinit {
        statusUpdateTimer?.invalidate()
        eventStoreRefreshTask?.cancel()
        refreshTask?.cancel()
    }

    var selectedCalendarIDs: Set<String> {
        let available = Set(calendars.map(\.id))
        let stored = preferences.selectedCalendarIDs.intersection(available)
        return stored.isEmpty ? available : stored
    }

    var groupedWeekEvents: [DayEvents] {
        let calendar = Calendar.autoupdatingCurrent
        return Dictionary(grouping: weekEvents) { calendar.startOfDay(for: $0.startDate) }
            .map { DayEvents(day: $0.key, events: $0.value.sorted { $0.startDate < $1.startDate }) }
            .sorted { $0.day < $1.day }
    }

    var statusText: String {
        guard access == .granted else { return L10n.text("status.calendar_access") }
        guard !menuEvents.isEmpty else { return L10n.text("status.free") }
        let titleLimit = TimelineFormatter.menuBarTitleLimit(
            eventCount: menuEvents.count
        )
        return menuEvents.map {
            TimelineFormatter.relativeLabel(
                for: $0,
                now: now,
                titleLimit: titleLimit
            )
        }
        .joined(separator: "  ·  ")
    }

    func requestAccess() {
        let repository = self.repository
        Task { [weak self] in
            let access = await repository.requestAccess()
            guard let self else { return }
            self.access = access
            self.logger.info("Calendar authorization changed to \(String(describing: access), privacy: .public)")
            if access == .granted {
                self.refresh()
            }
        }
    }

    func openCalendarPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }

    func refresh() {
        now = dateProvider.now()
        if isFetchInFlight {
            needsRefreshAfterFetch = true
            rebuildMenuEvents()
            return
        }

        isFetchInFlight = true
        isRefreshing = true
        let fetchDate = now
        let storedSelection = preferences.selectedCalendarIDs
        let repository = self.repository
        let started = ContinuousClock.now
        refreshTask = Task { [weak self] in
            let authorization = await repository.authorizationStatus()
            guard let self, !Task.isCancelled else { return }
            self.access = authorization
            guard authorization == .granted else {
                self.finishUnavailableRefresh()
                return
            }

            do {
                let snapshot = try await repository.fetchTimeline(
                    now: fetchDate,
                    selectedCalendarIDs: storedSelection,
                    dayCount: 7
                )
                guard !Task.isCancelled else { return }
                self.now = self.dateProvider.now()
                self.calendars = snapshot.calendars
                self.weekEvents = snapshot.events
                self.lastSuccessfulRefresh = self.now
                self.lastErrorMessage = nil
                self.logger.info(
                    "Timeline refreshed with \(snapshot.events.count, privacy: .public) events in \(started.duration(to: .now).description, privacy: .public)"
                )
                self.finishRefresh()
            } catch {
                self.lastErrorMessage = error.localizedDescription
                self.logger.error("Timeline refresh failed: \(error.localizedDescription, privacy: .public)")
                self.finishRefresh()
            }
        }
    }

    /// EventKit change notifications keep the cache current. Opening the panel
    /// only falls back to a fetch when the cache is genuinely old.
    func refreshIfStale(maxAge: TimeInterval = 30 * 60) {
        guard let lastSuccessfulRefresh,
              dateProvider.now().timeIntervalSince(lastSuccessfulRefresh) < maxAge else {
            refresh()
            return
        }

        now = dateProvider.now()
        rebuildMenuEvents()
    }

    func scheduleRepositoryRefresh() {
        eventStoreRefreshTask?.cancel()
        eventStoreRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func finishUnavailableRefresh() {
        calendars = []
        weekEvents = []
        menuEvents = []
        lastErrorMessage = nil
        needsRefreshAfterFetch = false
        isFetchInFlight = false
        isRefreshing = false
        refreshTask = nil
        scheduleNextStatusUpdate()
    }

    private func finishRefresh() {
        isFetchInFlight = false
        isRefreshing = false
        refreshTask = nil
        rebuildMenuEvents()
        if needsRefreshAfterFetch {
            needsRefreshAfterFetch = false
            refresh()
        }
    }

    private func rebuildMenuEvents() {
        let selection = MenuEventSelector.select(
            from: weekEvents,
            now: now,
            lookAheadHours: preferences.lookAheadHours,
            upcomingWhileCurrentHours: preferences.upcomingWhileCurrentHours,
            includesCurrentTimedEvent: preferences.showsCurrentEvent
        )
        if menuEvents != selection {
            menuEvents = selection
        }
        scheduleNextStatusUpdate()
    }

    private func scheduleNextStatusUpdate() {
        statusUpdateTimer?.invalidate()
        statusUpdateTimer = nil

        let currentDate = dateProvider.now()
        guard access == .granted,
              let nextDate = StatusUpdatePlanner.nextUpdateDate(
                events: weekEvents,
                menuEvents: menuEvents,
                now: currentDate,
                lookAheadHours: preferences.lookAheadHours,
                upcomingWhileCurrentHours: preferences.upcomingWhileCurrentHours
              ) else { return }

        let interval = max(0.5, nextDate.timeIntervalSince(currentDate))
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.now = self.dateProvider.now()
                self.rebuildMenuEvents()
            }
        }
        timer.tolerance = min(3, max(0.25, interval * 0.02))
        RunLoop.main.add(timer, forMode: .common)
        statusUpdateTimer = timer
    }

    private func observePreferences() {
        preferences.$selectedCalendarIDs
            .dropFirst()
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)

        preferences.$lookAheadHours
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildMenuEvents() }
            .store(in: &cancellables)

        preferences.$upcomingWhileCurrentHours
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildMenuEvents() }
            .store(in: &cancellables)

        preferences.$showsCurrentEvent
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildMenuEvents() }
            .store(in: &cancellables)

    }
}

enum StatusUpdatePlanner {
    static func nextUpdateDate(
        events: [CalendarEvent],
        menuEvents: [CalendarEvent],
        now: Date,
        lookAheadHours: Int,
        upcomingWhileCurrentHours: Int
    ) -> Date? {
        var candidates: [Date] = []
        let minimumDelay: TimeInterval = 0.25

        for event in menuEvents where !event.isAllDay {
            let target = event.startDate > now ? event.startDate : event.endDate
            guard target > now else { continue }

            let interval = target.timeIntervalSince(now)
            let displayedMinutes = TimelineFormatter.minutes(from: interval)
            let nextMinuteDelay = interval - TimeInterval(max(0, displayedMinutes - 1) * 60)
            if nextMinuteDelay > minimumDelay {
                candidates.append(now.addingTimeInterval(nextMinuteDelay))
            }
            candidates.append(target)
        }

        for event in events {
            if event.startDate.timeIntervalSince(now) > minimumDelay {
                candidates.append(event.startDate)
            }
            if event.endDate.timeIntervalSince(now) > minimumDelay {
                candidates.append(event.endDate)
            }

            guard !event.isAllDay else { continue }
            let lookAheadEntry = event.startDate.addingTimeInterval(
                -TimeInterval(lookAheadHours * 3_600)
            )
            if lookAheadEntry.timeIntervalSince(now) > minimumDelay {
                candidates.append(lookAheadEntry)
            }

            let concurrentEntry = event.startDate.addingTimeInterval(
                -TimeInterval(upcomingWhileCurrentHours * 3_600)
            )
            if concurrentEntry.timeIntervalSince(now) > minimumDelay {
                candidates.append(concurrentEntry)
            }
        }

        return candidates.min()
    }
}

enum MenuEventSelector {
    static func select(
        from events: [CalendarEvent],
        now: Date,
        lookAheadHours: Int,
        upcomingWhileCurrentHours: Int,
        includesCurrentTimedEvent: Bool
    ) -> [CalendarEvent] {
        let limit = now.addingTimeInterval(TimeInterval(lookAheadHours * 3_600))

        let allDay = events
            .filter { $0.isAllDay && $0.startDate <= now && $0.endDate > now }
            .min { lhs, rhs in
                if lhs.startDate == rhs.startDate { return lhs.endDate < rhs.endDate }
                return lhs.startDate < rhs.startDate
            }

        let timed = events.filter {
            !$0.isAllDay && $0.endDate > now && $0.startDate <= limit
        }
        let currentEvents = includesCurrentTimedEvent
            ? timed
                .filter { $0.startDate <= now && $0.endDate > now }
                .sorted { lhs, rhs in
                    if lhs.startDate == rhs.startDate { return lhs.endDate < rhs.endDate }
                    return lhs.startDate < rhs.startDate
                }
            : []
        let nearestUpcoming = timed
            .filter { $0.startDate > now }
            .min { $0.startDate < $1.startDate }
        let upcoming: CalendarEvent?
        if !currentEvents.isEmpty {
            let concurrentLimit = now.addingTimeInterval(
                TimeInterval(upcomingWhileCurrentHours * 3_600)
            )
            upcoming = nearestUpcoming.flatMap { $0.startDate <= concurrentLimit ? $0 : nil }
        } else {
            upcoming = nearestUpcoming
        }

        return [allDay].compactMap { $0 } + currentEvents + [upcoming].compactMap { $0 }
    }
}
