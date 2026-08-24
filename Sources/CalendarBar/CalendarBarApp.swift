import SwiftUI

@main
struct CalendarBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(L10n.text("action.settings")) {
                    appDelegate.openSettingsPanel()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
