import AppKit
import os
import TouchyCore

// Touch Bar UI presented in the system tray. Observes Claude monitor state
// and provides Accept / Deny / Type buttons for interacting with Claude.

private let logger = Logger(subsystem: "com.touchy", category: "touchbar")

extension NSTouchBarItem.Identifier {
    static let statusDot    = NSTouchBarItem.Identifier("com.touchy.statusDot")
    static let progressBar  = NSTouchBarItem.Identifier("com.touchy.progressBar")
    static let outputLabel  = NSTouchBarItem.Identifier("com.touchy.outputLabel")
    static let acceptButton = NSTouchBarItem.Identifier("com.touchy.accept")
    static let denyButton   = NSTouchBarItem.Identifier("com.touchy.deny")
    static let inputButton  = NSTouchBarItem.Identifier("com.touchy.inputButton")
    static let systemTray   = NSTouchBarItem.Identifier("com.touchy.systemTray")
}

private extension NSTouchBar.CustomizationIdentifier {
    static let touchClaude = NSTouchBar.CustomizationIdentifier("com.touchy.bar")
}

private let maxLabelLength = 60

class TouchBarController: NSObject, NSTouchBarDelegate {

    private var statusDotView: NSView!
    private var outputLabel: NSTextField!
    private var progressIndicator: NSProgressIndicator!
    private var progressContainer: NSView!
    private var inputPanel: NSPanel?

    private var pulseTimer: Timer?
    private var pulsePhase: Bool = false

    override init() {
        super.init()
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
        pulseTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - System Modal Presentation

    func presentInSystemTray() {
        let bar = makeTouchBar()
        let cls: AnyClass = NSTouchBar.self
        let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")

        guard cls.responds(to: sel) else {
            logger.error("Private API 'presentSystemModalTouchBar' not found — Touch Bar will not appear. macOS version may have removed this selector.")
            return
        }

        let method = unsafeBitCast(
            (cls as AnyObject).method(for: sel),
            to: (@convention(c) (AnyObject, Selector, NSTouchBar, NSTouchBarItem.Identifier) -> Void).self
        )
        method(cls as AnyObject, sel, bar, .systemTray)
    }

    func makeTouchBar() -> NSTouchBar {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.customizationIdentifier = .touchClaude
        bar.defaultItemIdentifiers = [
            .statusDot, .progressBar, .outputLabel,
            .acceptButton, .denyButton, .inputButton
        ]
        return bar
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        switch identifier {

        case .statusDot:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let dot = NSView(frame: NSRect(x: 0, y: 0, width: 12, height: 12))
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 6
            dot.layer?.backgroundColor = NSColor.gray.cgColor

            let container = NSView(frame: NSRect(x: 0, y: 0, width: 24, height: 30))
            dot.frame.origin = NSPoint(x: 6, y: 9)
            container.addSubview(dot)
            container.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                container.widthAnchor.constraint(equalToConstant: 24),
                container.heightAnchor.constraint(equalToConstant: 30)
            ])
            statusDotView = dot
            item.view = container
            return item

        case .progressBar:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let progress = NSProgressIndicator()
            progress.style = .bar
            progress.isIndeterminate = true
            progress.controlSize = .small

            let container = NSView()
            container.addSubview(progress)
            progress.translatesAutoresizingMaskIntoConstraints = false
            container.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                container.widthAnchor.constraint(equalToConstant: 80),
                container.heightAnchor.constraint(equalToConstant: 30),
                progress.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 4),
                progress.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -4),
                progress.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                progress.heightAnchor.constraint(equalToConstant: 6)
            ])
            progressIndicator = progress
            progressContainer = container
            container.isHidden = true
            item.view = container
            return item

        case .outputLabel:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let label = NSTextField(labelWithString: "Monitoring Claude...")
            label.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            label.textColor = .white
            label.backgroundColor = .black
            label.drawsBackground = true
            label.lineBreakMode = .byTruncatingHead
            label.maximumNumberOfLines = 1
            label.alignment = .left
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            outputLabel = label
            item.view = label
            return item

        case .acceptButton:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "Accept", target: self, action: #selector(acceptTapped))
            btn.bezelColor = NSColor.systemGreen
            item.view = btn
            return item

        case .denyButton:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "Deny", target: self, action: #selector(denyTapped))
            btn.bezelColor = NSColor.systemRed
            item.view = btn
            return item

        case .inputButton:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let button = NSButton(title: "Type...", target: self, action: #selector(showInputPanel))
            button.bezelColor = NSColor.systemBlue
            item.view = button
            return item

        default:
            return nil
        }
    }

    // MARK: - Actions

    @objc private func acceptTapped() {
        ClaudeMonitor.shared.sendAccept()
        flashDot(color: .systemGreen)
    }

    @objc private func denyTapped() {
        ClaudeMonitor.shared.sendDeny()
        flashDot(color: .systemRed)
    }

    // MARK: - State Updates

    @objc private func stateChanged(_ notification: Notification) {
        guard let state = notification.object as? ClaudeState else { return }
        updateUI(for: state)
    }

    @objc private func outputUpdated(_ notification: Notification) {
        guard let text = notification.object as? String else { return }
        outputLabel?.stringValue = String(text.prefix(maxLabelLength))
    }

    private func updateUI(for state: ClaudeState) {
        switch state {
        case .idle:
            statusDotView?.layer?.backgroundColor = NSColor.gray.cgColor
            progressContainer?.isHidden = true
            progressIndicator?.stopAnimation(nil)
            stopPulse()
        case .thinking:
            statusDotView?.layer?.backgroundColor = NSColor.systemYellow.cgColor
            progressContainer?.isHidden = false
            progressIndicator?.startAnimation(nil)
            startPulse()
        }
    }

    // MARK: - Pulse Animation (only active during .thinking)

    private func startPulse() {
        guard pulseTimer == nil else { return }
        pulseTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.pulsePhase.toggle()
            let alpha: CGFloat = self.pulsePhase ? 1.0 : 0.4
            self.statusDotView?.layer?.backgroundColor =
                NSColor.systemYellow.withAlphaComponent(alpha).cgColor
        }
    }

    private func flashDot(color: NSColor) {
        stopPulse()
        statusDotView?.layer?.backgroundColor = color.cgColor
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            self.updateUI(for: ClaudeMonitor.shared.state)
        }
    }

    private func stopPulse() {
        pulseTimer?.invalidate()
        pulseTimer = nil
        pulsePhase = false
    }

    // MARK: - Input Panel

    @objc private func showInputPanel() {
        if let existing = inputPanel, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let panelRect = NSRect(x: 0, y: 0, width: 400, height: 44)
        let panel = NSPanel(
            contentRect: panelRect,
            styleMask: [.titled, .closable, .nonactivatingPanel, .hudWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Touchy Input"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false

        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.midX - panelRect.width / 2
            let y = screenFrame.origin.y + 80
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        let textField = NSTextField(frame: NSRect(x: 8, y: 8, width: panelRect.width - 16, height: 28))
        textField.placeholderString = "Ask Claude..."
        textField.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        textField.focusRingType = .none
        textField.target = self
        textField.action = #selector(inputSubmitted(_:))

        panel.contentView?.addSubview(textField)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textField)

        inputPanel = panel
    }

    @objc private func inputSubmitted(_ sender: NSTextField) {
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        sender.stringValue = ""
        inputPanel?.close()
        inputPanel = nil

        outputLabel?.stringValue = "> \(String(text.prefix(maxLabelLength - 2)))"
        ClaudeMonitor.shared.sendText(text)
    }
}
