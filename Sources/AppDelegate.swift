import AppKit

private var _retainedDelegate: AppDelegate!

@main
struct TouchyApp {
    static func main() {
        let app = NSApplication.shared
        _retainedDelegate = AppDelegate()
        app.delegate = _retainedDelegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusBarController: StatusBarController!
    private var touchBarController: TouchBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("Touchy: launching")

        NSApplication.shared.isAutomaticCustomizeTouchBarMenuItemEnabled = true

        statusBarController = StatusBarController()

        touchBarController = TouchBarController()
        touchBarController.presentInSystemTray()

        ClaudeMonitor.shared.start()

        NSLog("Touchy: ready — monitoring active Claude sessions")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
}
