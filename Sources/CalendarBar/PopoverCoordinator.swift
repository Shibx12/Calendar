import AppKit
import QuartzCore
import SwiftUI

@MainActor
private final class CalendarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PopoverCoordinator {
    private let store: TimelineStore
    private let navigation = PopoverNavigationModel()
    private let actions: EventActionHandler
    private let anchorButton: () -> NSStatusBarButton?
    private let panel = CalendarPanel(
        contentRect: NSRect(x: 0, y: 0, width: AppLayout.popoverWidth, height: 360),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private var globalClickMonitor: Any?
    private var localEventMonitor: Any?
    private var preferredPanelHeight: CGFloat = 360

    init(
        store: TimelineStore,
        actions: EventActionHandler,
        anchorButton: @escaping () -> NSStatusBarButton?
    ) {
        self.store = store
        self.actions = actions
        self.anchorButton = anchorButton
        configurePanel()
    }

    func toggle() {
        if panel.isVisible {
            close()
        } else {
            navigation.resetToCalendar()
            store.refreshIfStale()
            DispatchQueue.main.async { [weak self] in self?.present() }
        }
    }

    func close(animated: Bool = false) {
        closePanel(animated: animated)
    }

    func stop() {
        stopEventMonitoring()
        panel.orderOut(nil)
    }

    private func configurePanel() {
        panel.isReleasedWhenClosed = false
        // This transient menu-bar panel must never participate in macOS window
        // restoration.
        panel.isRestorable = false
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.becomesKeyOnlyIfNeeded = true
        panel.appearance = nil
        let hostingController = NSHostingController(
            rootView: CalendarPopoverView(
                service: store,
                navigation: navigation,
                onPreferredHeightChange: { [weak self] height in
                    self?.resizePanel(to: height)
                },
                onOpenCalendar: { [weak self] in
                    self?.closePanel(animated: false)
                    self?.actions.openCalendar()
                },
                onOpenEvent: { [weak self] event in
                    self?.closePanel(animated: false)
                    self?.actions.openEvent(event)
                },
                onJoinMeeting: { [weak self] url in
                    self?.closePanel(animated: false)
                    self?.actions.joinMeeting(url)
                }
            )
        )
        hostingController.sizingOptions = []
        panel.contentViewController = hostingController
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 18
        panel.contentView?.layer?.cornerCurve = .continuous
        panel.contentView?.layer?.masksToBounds = true
    }

    private func resizePanel(to requestedHeight: CGFloat) {
        guard requestedHeight.isFinite, requestedHeight > 0 else { return }
        let height = clampedToScreen(requestedHeight)
        // SwiftUI can report the same target while the window is between
        // frames. Do not restart an in-flight resize toward that same target.
        guard abs(preferredPanelHeight - height) >= 1 else { return }
        preferredPanelHeight = height
        let newSize = NSSize(width: AppLayout.popoverWidth, height: height)
        guard panel.contentLayoutRect.size != newSize else { return }
        if panel.isVisible {
            let currentFrame = panel.frame
            let targetFrame = NSRect(
                x: currentFrame.minX,
                y: currentFrame.maxY - height,
                width: currentFrame.width,
                height: height
            )
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.setFrame(targetFrame, display: true)
                return
            }
            NSAnimationContext.runAnimationGroup { context in
                let curve = AppMotion.pageControlPoints
                context.duration = AppMotion.pageDuration
                context.timingFunction = CAMediaTimingFunction(
                    controlPoints: curve.0,
                    curve.1,
                    curve.2,
                    curve.3
                )
                // Animate the window frame only. SwiftUI owns page content motion.
                context.allowsImplicitAnimation = false
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setContentSize(newSize)
        }
    }

    /// The panel never grows past the visible frame of the menu bar's screen.
    private func clampedToScreen(_ height: CGFloat) -> CGFloat {
        let screenHeight = anchorButton()?.window?.screen?.visibleFrame.height
            ?? NSScreen.main?.visibleFrame.height
            ?? 900
        return min(height, floor(screenHeight - 22))
    }

    private func present() {
        let height = clampedToScreen(preferredPanelHeight)
        let size = NSSize(width: AppLayout.popoverWidth, height: height)
        let finalFrame = targetPanelFrame(for: size)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let startFrame = reduceMotion ? finalFrame : finalFrame.offsetBy(dx: 0, dy: 8)
        panel.setFrame(startFrame, display: true)
        panel.alphaValue = 0
        panel.orderFront(nil)
        panel.makeKey()
        startEventMonitoring()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.32
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            panel.animator().alphaValue = 1
            panel.animator().setFrame(finalFrame, display: true)
        }
    }

    private func closePanel(animated: Bool = true) {
        guard panel.isVisible else { return }
        stopEventMonitoring()
        guard animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            finishHidingPanel()
            return
        }
        let endFrame = panel.frame.offsetBy(dx: 0, dy: 5)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in self?.finishHidingPanel() }
        }
    }

    private func finishHidingPanel() {
        panel.orderOut(nil)
        panel.alphaValue = 1
        navigation.resetToCalendar()
    }

    private func targetPanelFrame(for size: NSSize) -> NSRect {
        guard let button = anchorButton(), let window = button.window else {
            return NSRect(origin: panel.frame.origin, size: size)
        }
        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visibleFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let margin: CGFloat = 8
        let gap: CGFloat = 6
        let idealX = buttonRect.midX - size.width / 2
        let x = min(
            max(idealX, visibleFrame.minX + margin),
            visibleFrame.maxX - size.width - margin
        )
        let idealY = buttonRect.minY - size.height - gap
        let y = max(idealY, visibleFrame.minY + margin)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func startEventMonitoring() {
        stopEventMonitoring()
        let panelNumber = panel.windowNumber
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.closePanel() }
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            if event.type == .keyDown, event.keyCode == 53 {
                Task { @MainActor in self?.closePanel() }
                return nil
            }
            if event.type != .keyDown, event.windowNumber != panelNumber {
                Task { @MainActor in self?.closePanel() }
            }
            return event
        }
    }

    private func stopEventMonitoring() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
    }
}
