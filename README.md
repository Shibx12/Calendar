# CalendarBar

> A local-first macOS menu bar calendar built around event-driven synchronization, deterministic scheduling, and native AppKit–SwiftUI integration.

[![CI](https://github.com/Shibx12/Calendar/actions/workflows/ci.yml/badge.svg)](https://github.com/Shibx12/Calendar/actions/workflows/ci.yml)
![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-111111?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![Updates](https://img.shields.io/badge/updates-Sparkle%202-2ea44f)

CalendarBar keeps the most relevant part of a calendar—the event that needs attention now—visible in the macOS menu bar. It reads Apple Calendar data through EventKit, computes a live timeline locally, and presents upcoming events in a compact native interface without an account, server, or analytics SDK. Sparkle is used only for signed application updates.

The project explores a deceptively rich systems problem: keeping time-sensitive UI correct while events change, the Mac sleeps and wakes, the system clock moves, permissions change, multiple events overlap, and SwiftUI content is hosted inside AppKit-managed windows.

![CalendarBar running on the macOS desktop](docs/images/calendarbar-overview.webp)

## At a glance

- Live menu bar summaries for all-day, ongoing, and upcoming events
- Color-coded 48-hour schedule sourced from Apple Calendar
- Configurable calendar selection and menu bar look-ahead window
- Direct deep links to an event in Apple Calendar
- One-click meeting links for Zoom, Teams, Meet, Webex, and other supported providers
- Automatic reminders 10 and 5 minutes before timed events
- Previous-day 9:00 PM reminders for all-day events
- Support for alarm times already attached to calendar events
- A notch-aware Reminder Island with queued presentation and swipe dismissal
- Focus-aware reminder suppression
- Recovery from sleep, day changes, clock changes, and EventKit updates
- English and Simplified Chinese localization
- System, light, and dark appearance modes
- Launch-at-login support through `SMAppService`
- Developer ID signing, notarization, and signed automatic updates

## Product experience

The status item is designed to answer one question without opening another app: **what should I be doing next?** Depending on the current timeline, it can show an all-day event, overlapping events in progress, and the nearest upcoming event. Relative times are updated at the next meaningful boundary rather than by repeatedly polling.

Clicking the status item opens a borderless, adaptive-height schedule panel. Events are grouped by day, retain their Apple Calendar colors, and open directly in Calendar when selected. The settings page shares the same panel and can also be opened with <kbd>⌘</kbd><kbd>,</kbd>.

![CalendarBar's color-coded event timeline](docs/images/calendarbar-popover.webp)

## Architecture

CalendarBar uses AppKit for system-level window and menu bar behavior, SwiftUI for declarative interface composition, EventKit for calendar access, Combine for state propagation, and small deterministic types for the scheduling logic.

```mermaid
flowchart LR
    EK[EventKit / EKEventStore] --> REPO[EventKitCalendarRepository actor]
    REPO -->|Event snapshots| CS[TimelineStore / MainActor]
    SYS[SystemEventMonitor] --> CS
    PREFS[Versioned settings] --> CS
    CS --> CACHE[In-memory timeline]
    CACHE --> MES[MenuEventSelector]
    MES --> STATUS[NSStatusItem]
    CACHE --> POPOVER[SwiftUI schedule in NSPanel]
    CACHE --> RS[ReminderScheduler]
    RS --> FOCUS{Focus active?}
    FOCUS -->|no| ISLAND[ReminderIslandController]
    FOCUS -->|yes| SUPPRESS[Suppress or dismiss]
    ISLAND --> PANEL[Notch-aware NSPanel]
```

### Component responsibilities

| Component | Responsibility |
| --- | --- |
| `EventKitCalendarRepository` | Actor-isolated ownership of EventKit authorization, queries, and conversion into Foundation-only snapshots. |
| `TimelineStore` | Publishes application state, coalesces refreshes, and applies deterministic timeline policies on the main actor. |
| `MenuEventSelector` | Pure selection logic for all-day, current, overlapping, and nearest upcoming events. |
| `StatusUpdatePlanner` | Computes the next semantic time boundary so the status item stays correct without minute-by-minute polling. |
| `ReminderScheduler` | Coordinates separate reminder policy, history, timer, and delivery interfaces. |
| `ReminderIslandController` | Queues reminders and coordinates geometry, animations, Spaces, timeout behavior, and gesture dismissal. |
| `AppCoordinator` | Composes dedicated status-item, popover, reminder, lifecycle, event-action, and update coordinators. |
| `Preferences` | Persists versioned settings and migrates legacy `UserDefaults` keys. |
| `UpdateController` | Starts Sparkle only in production builds containing the release EdDSA public key. |
| `FocusModeMonitor` | Uses `INFocusStatusCenter` to prevent reminders from interrupting an active Focus when access is available. |

## Technical highlights

### 1. Event-driven synchronization with bounded work

`EKEventStore` is owned exclusively by an actor conforming to `CalendarRepository`. Observable UI state remains isolated to `@MainActor`, and the repository returns immutable, `Sendable`, Foundation-only snapshots. Tests inject a repository without requiring EventKit access.

Refreshes are triggered by:

- `EKEventStoreChanged` notifications
- calendar selection changes
- system clock changes
- calendar day changes
- wake-from-sleep notifications
- an explicit user refresh
- stale-cache detection when the panel opens

EventKit can emit several change notifications for one logical edit, so refresh requests are debounced. If a fetch is already running, CalendarBar records one pending refresh rather than starting concurrent queries. This coalescing prevents stale completions and unnecessary work.

### 2. Semantic timers instead of periodic polling

The menu bar text changes only at meaningful boundaries: the next displayed minute, an event start or end, or the point where an event enters a configured look-ahead window. `StatusUpdatePlanner` collects those candidate dates and schedules one timer for the earliest candidate.

This approach provides live countdowns while avoiding a permanent once-per-minute wakeup. Timer tolerance is set proportionally so macOS can coalesce work when exact subsecond precision is unnecessary.

### 3. Deterministic event selection

`MenuEventSelector` is deliberately implemented as a pure function. Given events, the current time, and preferences, it deterministically returns:

1. The active all-day event, if any
2. Every overlapping timed event currently in progress, when enabled
3. The nearest upcoming timed event inside the relevant look-ahead window

Separating policy from EventKit and UI code makes overlap handling, boundaries, and preferences directly testable with synthetic timelines.

### 4. Reminder scheduling and deduplication

For each timed event, CalendarBar combines its existing EventKit alarm dates with automatic reminders at **T−10 minutes** and **T−5 minutes**. All-day events receive a reminder at **9:00 PM on the previous day**.

Reminder identities include the EventKit event identifier, occurrence start time, and fire time. Including the occurrence start prevents recurring events that share an identifier from suppressing one another. Dates are deduplicated at one-second precision, and fired identities are persisted for two days so a refresh or relaunch does not replay the same reminder.

The scheduler sleeps directly until the next reminder. After sleep or a clock change, it reevaluates overdue work, displays only a recent reminder for an event that is still relevant, and marks older due reminders as handled.

### 5. Native Reminder Island geometry

The Reminder Island is a borderless `NSPanel` positioned at the top center of the primary display. On notched Macs, its minimum width is derived from `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`, and safe-area insets. On other displays, it falls back to a compact top-center surface.

Its expanded width is computed from measured text, fixed outer margins, the physical notch width, and available screen width. Width, height, and content opacity animate on separate curves so the panel unfolds from the camera area instead of scaling like a conventional window. Concurrent reminders are queued, automatically dismissed, and can be dismissed with an upward gesture.

### 6. AppKit and SwiftUI coordination

The application is a menu bar accessory rather than a Dock app. AppKit owns the status item and two custom panels; SwiftUI supplies the schedule, settings, and reminder content.

The popover's height is measured from SwiftUI content but applied by a single AppKit owner. Disabling automatic `NSHostingController` sizing prevents transient SwiftUI fitting sizes from racing the explicit panel animation during page transitions. Global and local event monitors handle outside-click dismissal without forcing normal application activation behavior.

## Reliability and edge cases

CalendarBar explicitly handles several cases that commonly break time-based desktop applications:

- Multiple timed events overlapping at the current time
- All-day events crossing midnight
- Recurring events with shared EventKit identifiers
- Calendar edits arriving while a previous fetch is in flight
- Duplicate automatic and user-defined alarm times
- Events entering or leaving a configurable look-ahead window
- Mac sleep and wake around a reminder boundary
- Manual or network-driven system clock changes
- Midnight rollover
- Revoked or restricted Calendar permission
- Focus activation while a reminder is visible
- Long event titles and screens without a hardware notch
- Reopening the panel during an in-progress size transition

## Privacy and security model

CalendarBar is intentionally local-first:

- Calendar data is read through Apple's permission-controlled EventKit API.
- Events are cached only in memory; there is no separate persistent calendar database.
- Only preferences, selected calendar identifiers, and fired reminder timestamps are stored in `UserDefaults`.
- The app does not modify calendar events.
- The app contains no account system, analytics SDK, or advertising SDK.
- Calendar event data is never sent over the network. Sparkle contacts the project's GitHub Releases feed only to check for signed application updates.
- Focus status is used only to decide whether a reminder should be shown.
- Calendar and Focus access can be revoked at any time in System Settings.

Repository hygiene is enforced with ignore rules for build output, local IDE state, environment files, signing material, and generated app bundles. CI builds from source and runs the complete test suite on macOS.

## Test strategy

The test target currently contains **41 deterministic tests** across ten suites:

| Suite | Coverage |
| --- | --- |
| `AppleCalendarLinkTests` | Event occurrence links and Calendar deep-link construction |
| `LocalizationTests` | English resources and runtime Simplified Chinese overrides |
| `MeetingLinkParserTests` | Supported meeting providers, native schemes, and deceptive-host rejection |
| `MenuEventSelectorTests` | All-day events, hidden current events, overlap ordering, and concurrent look-ahead behavior |
| `PopoverEventSelectorTests` | Ended events, day boundaries, current all-day events, and the 48-hour limit |
| `PreferencesTests` | Defaults and persistence for display, language, and appearance settings |
| `ReminderIslandLayoutTests` | Notch minimums, fixed margins, and screen-width clamping |
| `ReminderSchedulerTests` | Automatic alarms, all-day policy, recurring-event identities, and direct timer intervals |
| `TimelineFormatterTests` | Rounding, duration wording, negative intervals, and update-boundary planning |
| `TimelineStoreTests` | Repository injection and actor-to-main-actor snapshot publication |

Run the same validation locally with:

```bash
make test
make app
codesign --verify --deep --strict --verbose=2 dist/CalendarBar.app
```

## Project structure

```text
Calendar/
├── Package.swift
├── Makefile
├── Resources/                  # App icon and bundle metadata
├── Sources/CalendarBar/
│   ├── AppDelegate.swift       # Minimal application lifecycle entry point
│   ├── AppCoordinator.swift    # Composition root for application subsystems
│   ├── CalendarRepository.swift # Actor-isolated EventKit adapter
│   ├── TimelineStore.swift     # Main-actor timeline state and selection logic
│   ├── CalendarPopoverView.swift
│   ├── PopoverCoordinator.swift
│   ├── ReminderScheduler.swift
│   ├── ReminderCoordinator.swift
│   ├── ReminderIsland.swift
│   ├── StatusItemController.swift
│   ├── SystemEventMonitor.swift
│   ├── UpdateController.swift
│   ├── Preferences.swift
│   ├── FocusModeMonitor.swift
│   └── Resources/              # English and Simplified Chinese strings
├── Tests/CalendarBarTests/     # Deterministic unit tests
├── docs/images/                # Repository screenshots
└── scripts/package.sh          # Release bundle assembly and local signing
```

## Build from source

### Requirements

- macOS 13 Ventura or later
- Apple Silicon or Intel Mac
- Xcode 26 or later with the macOS SDK
- Swift 6.2 or later (the package remains in Swift 5 language mode)

### Build and run

```bash
git clone https://github.com/Shibx12/Calendar.git
cd Calendar
make test
make app
open dist/CalendarBar.app
```

The packaging script performs a release build, assembles `dist/CalendarBar.app`, copies localized resources and the application icon, strips local symbols, and applies an ad hoc signature for local execution. The first launch asks for Calendar access; Focus access is optional and is used only for reminder suppression.

Local source builds are ad-hoc signed and intentionally disable automatic updates. Tagged releases use the signing, notarization, stapling, and Sparkle appcast workflow documented in [`docs/RELEASING.md`](docs/RELEASING.md); the workflow requires the repository owner's Apple and Sparkle signing secrets.

## Configuration

From CalendarBar's settings page, users can:

- Include or exclude individual calendars
- Choose a 1–72 hour menu bar look-ahead range
- Control how early the next event appears while another event is in progress
- Show or hide ongoing timed events
- Follow the system appearance or force light/dark mode
- Follow the system language or choose English/Simplified Chinese
- Register or unregister the app as a login item

The expanded schedule intentionally uses a fixed rolling 48-hour horizon; the configurable look-ahead range affects the concise menu bar summary.

## Current scope

CalendarBar is a read-only companion to Apple Calendar, not a calendar editor. Reminders are scheduled by the running menu bar process, so launch-at-login is recommended for consistent delivery. Distribution signing, notarization, additional localizations, accessibility UI tests, and performance instrumentation are natural next steps for a production release.

## Contributing

Issues and pull requests are welcome. For bug reports, include the macOS version, whether the display has a notch, relevant calendar/event characteristics, and reproducible steps. Before submitting a change, run `make test` and `make app`.
