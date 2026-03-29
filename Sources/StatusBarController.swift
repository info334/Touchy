import AppKit

class StatusBarController {

    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var revealMenuItem: NSMenuItem!
    private var loginMenuItem: NSMenuItem!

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

        let statusMI = NSMenuItem(title: "Monitoring Claude...", action: nil, keyEquivalent: "")
        statusMI.isEnabled = false
        menu.addItem(statusMI)
        statusMenuItem = statusMI

        menu.addItem(.separator())

        let revealMI = NSMenuItem(title: "Reveal Terminal", action: #selector(revealTerminal), keyEquivalent: "r")
        revealMI.target = self
        revealMI.isEnabled = false
        menu.addItem(revealMI)
        revealMenuItem = revealMI

        menu.addItem(.separator())

        let loginMI = NSMenuItem(title: "Start at Login", action: #selector(toggleStartAtLogin), keyEquivalent: "")
        loginMI.target = self
        loginMI.state = LaunchAgentHelper.isInstalled() ? .on : .off
        menu.addItem(loginMI)
        loginMenuItem = loginMI

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Touchy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        self.statusItem.menu = menu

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

    @objc private func stateChanged(_ notification: Notification) {
        guard notification.object is ClaudeState else { return }
        revealMenuItem.isEnabled = true
    }

    @objc private func outputUpdated(_ notification: Notification) {
        guard let text = notification.object as? String else { return }
        statusMenuItem.title = text
        revealMenuItem.isEnabled = !text.contains("No Claude process")
    }

    @objc private func revealTerminal() {
        guard let app = ClaudeMonitor.shared.terminalApp() else {
            NSLog("[StatusBar] No terminal app found")
            return
        }
        app.activate(options: [.activateIgnoringOtherApps])
    }

    @objc private func toggleStartAtLogin() {
        if LaunchAgentHelper.isInstalled() {
            LaunchAgentHelper.uninstall()
            loginMenuItem.state = .off
        } else {
            LaunchAgentHelper.install()
            loginMenuItem.state = .on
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

    static func install() {
        let execPath = ProcessInfo.processInfo.arguments[0]
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>com.touchy</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(execPath)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <false/>
        </dict>
        </plist>
        """
        let dir = (plistPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? plist.write(toFile: plistPath, atomically: true, encoding: .utf8)
    }

    static func uninstall() {
        try? FileManager.default.removeItem(atPath: plistPath)
    }
}
