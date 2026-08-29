import AppKit

@main
enum CalendarBarApp {
    @MainActor
    static func main() {
        // A SwiftUI Settings scene creates a restorable standalone window even
        // when its content is empty. CalendarBar owns only AppKit panels, so
        // keep the application lifecycle in AppKit as well.
        let application = NSApplication.shared
        let appDelegate = AppDelegate()
        application.delegate = appDelegate
        application.run()
        withExtendedLifetime(appDelegate) {}
    }
}
