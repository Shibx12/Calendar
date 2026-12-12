import AppKit
import Combine

@MainActor
final class StatusItemController {
    var onTogglePanel: ((NSStatusBarButton) -> Void)?
    var onRefresh: (() -> Void)?
    var onCheckForUpdates: (() -> Void)?
    var onQuit: (() -> Void)?
    var onShowContextMenu: (() -> Void)?
    var canCheckForUpdates: (() -> Bool)?

    private let store: TimelineStore
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var cancellables = Set<AnyCancellable>()

    init(store: TimelineStore) {
        self.store = store
        configure()
        observeStore()
    }

    var button: NSStatusBarButton? { statusItem.button }

    func stop() {
        cancellables.removeAll()
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func configure() {
        guard let button else { return }
        button.target = self
        button.action = #selector(handleClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.image = nil
        button.imagePosition = .noImage
        button.toolTip = "CalendarBar"
        update()
    }

    private func observeStore() {
        Publishers.CombineLatest3(store.$access, store.$menuEvents, store.$now)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        store.preferences.$lookAheadHours
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
    }

    private func update() {
        guard let button else { return }
        let text = store.statusText
        let toolTip: String
        if store.menuEvents.isEmpty && store.access == .granted {
            let days = store.preferences.displayRangeDays
            let key = days == 1 ? "status.free_tooltip_one_day" : "status.free_tooltip"
            toolTip = L10n.format(key, Int64(days))
        } else {
            toolTip = text
        }
        // Several publishers fire for one change. Touching the button only
        // when its text differs avoids repeated menu bar layout passes.
        if button.toolTip != toolTip {
            button.toolTip = toolTip
        }
        if button.title != text {
            button.title = text
            statusItem.length = NSStatusItem.variableLength
        }
    }

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu(from: sender)
        } else {
            onTogglePanel?(sender)
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        onShowContextMenu?()
        let menu = NSMenu()
        let refresh = NSMenuItem(
            title: L10n.text("action.refresh_calendar"),
            action: #selector(refresh),
            keyEquivalent: "r"
        )
        refresh.target = self
        menu.addItem(refresh)

        let updates = NSMenuItem(
            title: L10n.text("action.check_for_updates"),
            action: #selector(checkForUpdates),
            keyEquivalent: ""
        )
        updates.target = self
        updates.isEnabled = canCheckForUpdates?() == true
        menu.addItem(updates)

        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: L10n.text("action.quit"),
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refresh() { onRefresh?() }
    @objc private func checkForUpdates() { onCheckForUpdates?() }
    @objc private func quit() { onQuit?() }
}
