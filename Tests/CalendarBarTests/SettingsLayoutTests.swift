import AppKit
import SwiftUI
import XCTest
@testable import CalendarBar

private actor SettingsLayoutRepository: CalendarRepository {
    func authorizationStatus() -> CalendarAccess { .granted }
    func requestAccess() -> CalendarAccess { .granted }
    func fetchTimeline(now: Date, selectedCalendarIDs: Set<String>, dayCount: Int) -> CalendarSnapshot {
        CalendarSnapshot(calendars: [], events: [])
    }
}

@MainActor
final class SettingsLayoutTests: XCTestCase {
    func testPanelExpansionDoesNotReplaceSettingsWithScrollContainer() async throws {
        try await checkLayout(maximumHeight: 900, expectsScrolling: false)
    }

    func testScreenOverflowRetainsScrollFallback() async throws {
        try await checkLayout(maximumHeight: 200, expectsScrolling: true)
    }

    func testHiddenSettingsCannotEnlargeCalendarViewport() async throws {
        _ = NSApplication.shared
        let suite = "CalendarBar.CalendarViewport.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TimelineStore(repository: SettingsLayoutRepository(), preferences: Preferences(defaults: defaults))
        store.refresh()
        while store.isRefreshing { try await Task.sleep(for: .milliseconds(10)) }
        let navigation = PopoverNavigationModel()
        let host = NSHostingView(rootView: CalendarPopoverView(
            service: store, navigation: navigation, onPreferredHeightChange: { _ in },
            onOpenCalendar: {}, onOpenEvent: { _ in }, onJoinMeeting: { _ in }
        ))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }

        for settings in [false, true, false] {
            navigation.showingSettings = settings
            let height: CGFloat = settings ? 700 : 200
            window.setContentSize(NSSize(width: 300, height: height))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            let scrollViews = descendants(of: host).compactMap { $0 as? NSScrollView }
            XCTAssertFalse(scrollViews.isEmpty)
            for scrollView in scrollViews {
                XCTAssertLessThanOrEqual(scrollView.bounds.height, height + 1)
            }
        }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    private func checkLayout(maximumHeight: CGFloat, expectsScrolling: Bool) async throws {
        _ = NSApplication.shared
        let suite = "CalendarBar.SettingsLayout.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TimelineStore(repository: SettingsLayoutRepository(), preferences: Preferences(defaults: defaults))
        let host = NSHostingView(rootView: SettingsView(
            service: store,
            maximumHeight: maximumHeight,
            onSelectCalendar: {},
            onContentHeightChange: { _ in }
        ))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }

        for height: CGFloat in [200, 350, 700] {
            window.setContentSize(NSSize(width: 300, height: height))
            host.layoutSubtreeIfNeeded()
            // Allow the intrinsic content-height preference to reach the view.
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(containsScrollView(host), expectsScrolling, "Panel height: \(height)")
        }
    }

    private func containsScrollView(_ view: NSView) -> Bool {
        view is NSScrollView || view.subviews.contains(where: containsScrollView)
    }
}
