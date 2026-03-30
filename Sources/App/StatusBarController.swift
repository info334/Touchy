import AppKit
import os
import TouchyCore

// Menu bar icon and dropdown menu. Manages the LaunchAgent for autostart
// and shows live status of the Claude monitor.

private let logger = Logger(subsystem: "com.touchy", category: "statusbar")

class StatusBarController {

    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var revealMenuItem: NSMenuItem!
    private var loginMenuItem: NSMenuItem!
    private var accessibilityWarningItem: NSMenuItem!

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            if #available(macOS 11.0, *) {
                button.image = NSImage(systemSymbolName: "brain", accessibilityDescription: "Touchy")
                    ?? NSImage(systemSymbolName: "c.circle", accessibilityDescription: "Touchy")
            }
            if button.image == nil {
                button.title = "TC"
            }
            button.image?.isTemplate = true
        }

        let menu = NSMenu()

        // Live status menu item — updated via notifications
        let statusMI = NSMenuItem(
            title: "Monitoring Claude...",
            action: nil,
            keyEquivalent: ""
        )
        statusMI.isEnabled = false
        menu.addItem(statusMI)
        statusMenuItem = statusMI

        // Accessibility warning — hidden by default, shown when permission denied
        let accessibilityMI = NSMenuItem(
            title: "⚠️ Accesibilidad no concedida — Abre Ajustes del Sistema",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        )
        accessibilityMI.target = self
        accessibilityMI.isHidden = true
        menu.addItem(accessibilityMI)
        accessibilityWarningItem = accessibilityMI

        menu.addItem(.separator())

        // Reveal Terminal menu item
        let revealMI = NSMenuItem(
            title: "Reveal Terminal",
            action: #selector(revealTerminal),
            keyEquivalent: "r"
        )
        revealMI.target = self
        revealMI.isEnabled = false
        menu.addItem(revealMI)
        revealMenuItem = revealMI

        // Start at Login menu item
        let loginMI = NSMenuItem(
            title: "Start at Login",
            action: #selector(toggleStartAtLogin),
            keyEquivalent: ""
        )
        loginMI.target = self
        loginMI.state = LaunchAgentHelper.isInstalled() ? .on : .off
        menu.addItem(loginMI)
        loginMenuItem = loginMI

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Touchy",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quitItem)

        self.statusItem.menu = menu

        // Subscribe to live status notifications
        NotificationCenter.default.addObserver(
            self, selector: #selector(stateChanged(_:)),
            name: .claudeStateChanged, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(outputUpdated(_:)),
            name: .claudeOutputUpdated, object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Notification Handlers

    @objc private func stateChanged(_ notification: Notification) {
        guard let state = notification.object as? ClaudeState else { return }

        switch state {
        case .idle:
            revealMenuItem.isEnabled = true
        case .thinking:
            revealMenuItem.isEnabled = true
        }
    }

    @objc private func outputUpdated(_ notification: Notification) {
        guard let text = notification.object as? String else { return }
        statusMenuItem.title = text

        // Disable "Reveal Terminal" when no claude process is found
        if text.contains("No Claude process") {
            revealMenuItem.isEnabled = false
        } else {
            revealMenuItem.isEnabled = true
        }
    }

    // MARK: - Reveal Terminal

    @objc private func revealTerminal() {
        guard let app = ClaudeMonitor.shared.terminalApp() else {
            logger.warning("No terminal app found for claude process")
            return
        }
        app.activate(options: [.activateIgnoringOtherApps])
    }

    // MARK: - Accessibility Warning

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Updates the visibility of the accessibility warning menu item.
    /// Called from AppDelegate after checking AXIsProcessTrusted().
    func updateAccessibilityWarning(isDenied: Bool) {
        accessibilityWarningItem?.isHidden = !isDenied
    }

    // MARK: - Start at Login

    @objc private func toggleStartAtLogin() {
        if LaunchAgentHelper.isInstalled() {
            LaunchAgentHelper.uninstall()
            loginMenuItem.state = .off
        } else {
            do {
                try LaunchAgentHelper.install()
                loginMenuItem.state = .on
            } catch {
                logger.error("LaunchAgent install failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

private struct LaunchAgentHelper {
    static let plistPath: String = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Library/LaunchAgents/com.touchy.plist"
    }()

    static func isInstalled() -> Bool {
        FileManager.default.fileExists(atPath: plistPath)
    }

    static func install() throws {
        let execPath = ProcessInfo.processInfo.arguments[0]
        let plistDict: [String: Any] = [
            "Label": "com.touchy",
            "ProgramArguments": [execPath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]

        // Ensure LaunchAgents directory exists
        let dir = (plistPath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plistDict,
            format: .xml,
            options: 0
        )
        let plistURL = URL(fileURLWithPath: plistPath)
        try plistData.write(to: plistURL)
    }

    static func uninstall() {
        try? FileManager.default.removeItem(atPath: plistPath)
    }
}
