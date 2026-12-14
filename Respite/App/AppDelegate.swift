import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: AppCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests use the app as host; don't put up windows or timers then.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        Typeface.register()
        let coordinator = AppCoordinator()
        self.coordinator = coordinator
        coordinator.launch()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        coordinator?.openSettings()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { coordinator?.handle(url: $0) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.engine.stop()
    }
}
