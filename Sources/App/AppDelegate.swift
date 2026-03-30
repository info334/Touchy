import AppKit
import ApplicationServices
import os
import TouchyCore

// Application entry point. Initialises the status bar controller, Touch Bar
// controller and starts the Claude process monitor.

private let logger = Logger(subsystem: "com.touchy", category: "app")
// Retains the AppDelegate instance to prevent ARC from deallocating it.
// Required when using @main with a struct entry point instead of @NSApplicationMain,
// since NSApplication.delegate is a weak reference.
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
        logger.info("Touchy launching")

        NSApplication.shared.isAutomaticCustomizeTouchBarMenuItemEnabled = true

        // Menu bar icon
        statusBarController = StatusBarController()

        // Touch Bar
        touchBarController = TouchBarController()
        touchBarController.presentInSystemTray()

        // Start monitoring the existing Claude process
        ClaudeMonitor.shared.start()

        // Verificar y solicitar permiso de Accessibility
        let accessibilityGranted = AXIsProcessTrusted()
        if !accessibilityGranted {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(options)
        }

        // Mostrar advertencia en menu si el permiso esta denegado
        statusBarController.updateAccessibilityWarning(isDenied: !accessibilityGranted)

        logger.info("Touchy ready — monitoring active Claude sessions (accessibility: \(accessibilityGranted ? "granted" : "denied", privacy: .public))")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
}
