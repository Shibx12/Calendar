import AppKit
import SwiftUI

@MainActor
final class PopoverNavigationModel: ObservableObject {
    @Published var showingSettings = false

    func resetToCalendar() {
        showingSettings = false
    }
}

struct CalendarPopoverView: View {
    @ObservedObject var service: TimelineStore
    @ObservedObject var navigation: PopoverNavigationModel
    @ObservedObject private var preferences: Preferences
    let onPreferredHeightChange: (CGFloat) -> Void
    let onOpenCalendar: () -> Void
    let onOpenEvent: (CalendarEvent) -> Void
    let onJoinMeeting: (URL) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scheduleContentHeight: CGFloat = 0
    @State private var settingsContentHeight: CGFloat = 0

    private var pageAnimation: Animation? {
        reduceMotion ? nil : AppMotion.page
    }

    init(
        service: TimelineStore,
        navigation: PopoverNavigationModel,
        onPreferredHeightChange: @escaping (CGFloat) -> Void,
        onOpenCalendar: @escaping () -> Void,
        onOpenEvent: @escaping (CalendarEvent) -> Void,
        onJoinMeeting: @escaping (URL) -> Void
    ) {
        self.service = service
        self.navigation = navigation
        preferences = service.preferences
        self.onPreferredHeightChange = onPreferredHeightChange
        self.onOpenCalendar = onOpenCalendar
        self.onOpenEvent = onOpenEvent
        self.onJoinMeeting = onJoinMeeting
    }

    var body: some View {
        ZStack(alignment: .top) {
            PopoverBackground().ignoresSafeArea()

            // A hidden page must not contribute its intrinsic height to the
            // visible page. Both pages use the panel's actual viewport bounds.
            GeometryReader { geometry in
                ZStack(alignment: .top) {
                    SettingsView(
                        service: service,
                        maximumHeight: maximumSettingsHeight,
                        onSelectCalendar: hideSettings,
                        onContentHeightChange: { height in
                            guard abs(settingsContentHeight - height) >= 1 else { return }
                            settingsContentHeight = height
                        }
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                    .offset(x: navigation.showingSettings ? 0 : AppLayout.popoverWidth)
                    .allowsHitTesting(navigation.showingSettings)
                    .accessibilityHidden(!navigation.showingSettings)

                    content
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .offset(x: navigation.showingSettings ? -AppLayout.popoverWidth : 0)
                        .allowsHitTesting(!navigation.showingSettings)
                        .accessibilityHidden(navigation.showingSettings)
                }
                .clipped()
            }
        }
        // The AppKit panel owns height animation. Filling its current bounds
        // avoids a second, competing SwiftUI size animation during page swaps.
        .frame(maxHeight: .infinity, alignment: .top)
        .frame(width: AppLayout.popoverWidth)
        .background(
            TrackpadSwipeMonitor(
                onSwipeLeft: hideSettings,
                onSwipeRight: showSettings
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .transaction { transaction in
            if reduceMotion { transaction.disablesAnimations = true }
        }
        .onAppear { reportPreferredHeight() }
        .onChange(of: preferredHeight) { _ in reportPreferredHeight() }
    }

    @ViewBuilder
    private var content: some View {
        switch service.access {
        case .unknown:
            PermissionView(
                symbol: "calendar.badge.exclamationmark",
                title: L10n.text("permission.title"),
                detail: L10n.text("permission.detail"),
                buttonTitle: L10n.text("permission.allow"),
                action: service.requestAccess
            )
        case .denied:
            PermissionView(
                symbol: "lock.fill",
                title: L10n.text("permission.denied_title"),
                detail: L10n.text("permission.denied_detail"),
                buttonTitle: L10n.text("permission.open_settings"),
                action: service.openCalendarPrivacySettings
            )
        case .granted:
            schedule
        }
    }

    private var schedule: some View {
        // Group once per render; every row below reads from this result.
        let sections = daySections
        return ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 16) {
                    if sections.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 22, weight: .light))
                                .symbolRenderingMode(.hierarchical)
                                .accessibilityHidden(true)
                            Text(L10n.text("schedule.no_upcoming_events"))
                                .font(.body)
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                    } else {
                        ForEach(sections) { section in
                            DaySection(
                                day: section.day,
                                events: section.events,
                                now: service.now,
                                onOpenEvent: onOpenEvent,
                                onJoinMeeting: onJoinMeeting
                            )
                        }
                    }
                }

                PagePositionIndicator(
                    showingSettings: false,
                    onSwitchPage: showSettings
                )
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 10)
            .onContentHeightChange { height in
                guard abs(scheduleContentHeight - height) >= 1 else { return }
                scheduleContentHeight = height
            }
        }
        .scrollIndicators(.hidden)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpenCalendar)
    }

    private var preferredHeight: CGFloat {
        min(rawContentHeight, maximumPopoverHeight)
    }

    private var rawContentHeight: CGFloat {
        if navigation.showingSettings {
            if settingsContentHeight > 0 { return settingsContentHeight }
            return 383 + CGFloat(service.calendars.count) * 34.5
        }

        switch service.access {
        case .unknown, .denied:
            return 360
        case .granted:
            if scheduleContentHeight > 0 { return scheduleContentHeight }
            let sections = daySections
            let dayHeights = sections.reduce(CGFloat.zero) { total, section in
                let count = section.events.count
                let rows = CGFloat(count) * 51
                let rowSpacing = CGFloat(max(0, count - 1)) * 5
                return total + 25 + rows + rowSpacing
            }
            let sectionSpacing = CGFloat(sections.count) * 16
            return 38 + dayHeights + sectionSpacing + 40
        }
    }

    private var availableScreenHeight: CGFloat {
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first {
            NSMouseInRect(mouseLocation, $0.frame, false)
        } ?? NSScreen.main
        return activeScreen?.visibleFrame.height ?? 900
    }

    private var maximumSettingsHeight: CGFloat {
        floor(availableScreenHeight - 22)
    }

    private var maximumPopoverHeight: CGFloat {
        navigation.showingSettings ? maximumSettingsHeight : floor(availableScreenHeight / 2)
    }

    private func reportPreferredHeight() {
        onPreferredHeightChange(preferredHeight)
    }

    private func showSettings() {
        setShowingSettings(true)
    }

    private func hideSettings() {
        setShowingSettings(false)
    }

    private func setShowingSettings(_ showingSettings: Bool) {
        guard navigation.showingSettings != showingSettings else { return }
        withAnimation(pageAnimation) {
            navigation.showingSettings = showingSettings
            // Start the AppKit resize in the same turn as the page slide.
            reportPreferredHeight()
        }
    }

    /// The dropdown and menu bar share the same rolling display range.
    private var daySections: [DayEvents] {
        PopoverEventSelector.sections(
            from: service.weekEvents,
            now: service.now,
            until: service.displayRangeEnd
        )
    }
}

struct PagePositionIndicator: View {
    let showingSettings: Bool
    let onSwitchPage: () -> Void

    private let trackWidth: CGFloat = 42
    private let thumbWidth: CGFloat = 18
    private let inset: CGFloat = 2

    var body: some View {
        Button(action: onSwitchPage) {
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.04), lineWidth: 0.5)
                    )
                    .frame(width: trackWidth, height: 7)

                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.16))
                    .frame(width: thumbWidth, height: 3.5)
                    .offset(
                        x: showingSettings
                            ? trackWidth - thumbWidth - inset
                            : inset
                    )
            }
            .frame(width: 58, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(AppMotion.page, value: showingSettings)
        .help(L10n.text("navigation.swipe_hint"))
        .accessibilityLabel(L10n.text("navigation.page_control"))
        .accessibilityValue(
            L10n.text(
                showingSettings
                    ? "navigation.settings_page"
                    : "navigation.calendar_page"
            )
        )
        .accessibilityHint(L10n.text("navigation.swipe_hint"))
    }
}

enum PopoverEventSelector {
    /// Groups the unfinished events inside the display range by day in a
    /// single pass. An event that began on an earlier day and is still running
    /// is listed under today, matching what the menu bar shows.
    static func sections(
        from events: [CalendarEvent],
        now: Date,
        until end: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [DayEvents] {
        let today = calendar.startOfDay(for: now)
        var eventsByDay: [Date: [CalendarEvent]] = [:]
        for event in events where event.endDate > now && event.startDate < end {
            let day = max(today, calendar.startOfDay(for: event.startDate))
            eventsByDay[day, default: []].append(event)
        }
        return eventsByDay.keys.sorted().map { day in
            DayEvents(day: day, events: eventsByDay[day] ?? [])
        }
    }

    static func events(
        on day: Date,
        from events: [CalendarEvent],
        now: Date,
        until end: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [CalendarEvent] {
        let targetDay = calendar.startOfDay(for: day)
        return sections(from: events, now: now, until: end, calendar: calendar)
            .first { $0.day == targetDay }?
            .events ?? []
    }
}

private struct DaySection: View {
    let day: Date
    let events: [CalendarEvent]
    let now: Date
    let onOpenEvent: (CalendarEvent) -> Void
    let onJoinMeeting: (URL) -> Void

    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayTitle)
                    .font(.headline)
                Text(
                    day,
                    format: .dateTime
                        .month(.abbreviated)
                        .day()
                        .locale(L10n.locale)
                )
                    .font(.headline)
                    .foregroundStyle(.tertiary)
                Spacer()
            }

            VStack(spacing: 5) {
                ForEach(events) { event in
                    EventRow(
                        event: event,
                        now: now,
                        onOpen: { onOpenEvent(event) },
                        onJoinMeeting: onJoinMeeting
                    )
                }
            }
        }
    }

    private var dayTitle: String {
        if calendar.isDateInToday(day) { return L10n.text("day.today") }
        if calendar.isDateInTomorrow(day) { return L10n.text("day.tomorrow") }
        return day.formatted(.dateTime.weekday(.wide).locale(L10n.locale))
    }
}

private struct EventRow: View {
    let event: CalendarEvent
    let now: Date
    let onOpen: () -> Void
    let onJoinMeeting: (URL) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(spacing: 11) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(calendarColor)
                        .frame(width: 3.5)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)

                        HStack(spacing: 6) {
                            Text(timeLabel)
                            if let location = event.location {
                                Text("•")
                                Text(location).lineLimit(1)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 6)
                }
                .padding(.vertical, 9)
                .padding(.leading, 11)
                .padding(.trailing, event.meetingURL == nil ? 11 : 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(L10n.text("action.open_in_calendar"))

            if let meetingURL = event.meetingURL {
                Button {
                    onJoinMeeting(meetingURL)
                } label: {
                    Image(systemName: "video.fill")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .padding(.trailing, 7)
                .help(L10n.text("action.join_meeting"))
                .accessibilityLabel(L10n.text("action.join_meeting"))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(rowFill)
        )
        .overlay(alignment: .bottom) {
            if let progress {
                ElapsedBar(progress: progress, color: calendarColor)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 3)
            }
        }
        .onHover { isHovered = $0 }
    }

    private var calendarColor: Color {
        Color(nsColor: event.calendarColor.nsColor)
    }

    /// How far an in-progress timed event has run, from 0 to 1.
    private var progress: Double? {
        guard isActive else { return nil }
        let duration = event.endDate.timeIntervalSince(event.startDate)
        guard duration > 0 else { return nil }
        return min(1, max(0, now.timeIntervalSince(event.startDate) / duration))
    }

    /// Rows are clickable, so they respond to the pointer like menu items.
    private var rowFill: Color {
        if isActive {
            return Color.accentColor.opacity(isHovered ? 0.15 : 0.09)
        }
        return Color.primary.opacity(isHovered ? 0.075 : 0.035)
    }

    private var isActive: Bool {
        !event.isAllDay && event.startDate <= now && event.endDate > now
    }

    private var timeLabel: String {
        if event.isAllDay { return L10n.text("event.all_day") }
        let style = Date.FormatStyle(date: .omitted, time: .shortened)
            .locale(L10n.locale)
        // An overnight event names its end day, so 22:00 – 02:00 is not
        // mistaken for an event that ends before it starts.
        let endsSameDay = Calendar.autoupdatingCurrent.isDate(
            event.endDate,
            inSameDayAs: event.startDate
        )
        let endStyle = endsSameDay ? style : style.weekday(.abbreviated)
        return "\(event.startDate.formatted(style)) – \(event.endDate.formatted(endStyle))"
    }

    private var accessibilityLabel: String {
        let state = isActive
            ? L10n.text("event.active_suffix") + ", " + L10n.format(
                "reminder.remaining_format",
                TimelineFormatter.compactDuration(event.endDate.timeIntervalSince(now))
            )
            : ""
        let location = event.location.map { L10n.format("event.location_suffix", $0) } ?? ""
        return L10n.format(
            "event.accessibility_format",
            event.title,
            state,
            timeLabel,
            location
        )
    }
}

/// A hairline showing how much of an in-progress event has elapsed.
private struct ElapsedBar: View {
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                Capsule(style: .continuous)
                    .fill(color.opacity(0.7))
                    .frame(width: max(2, proxy.size.width * progress))
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

private struct PermissionView: View {
    let symbol: String
    let title: String
    let detail: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 15) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.accentColor)
                .frame(width: 68, height: 68)
                .background(Circle().fill(.white.opacity(0.08)))
            Text(title)
                .font(.title3.weight(.semibold))
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 280)
            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
