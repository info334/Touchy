// ClaudeMonitor.swift — Touchy
//
// Thin orchestrator that coordinates process discovery, terminal resolution,
// and keystroke injection. Manages the polling timer and state machine.

import Foundation
import AppKit
import os
import TouchyCore

private let logger = Logger(subsystem: "com.touchy", category: "monitor")

// MARK: - ClaudeMonitor

/// Monitors the running `claude` process CPU and sends keystrokes to the terminal hosting it.
class ClaudeMonitor {

    static let shared = ClaudeMonitor()

    // MARK: - Components

    private let processDiscovery = ProcessDiscovery()
    private let terminalResolver = TerminalResolver()
    private let keystrokeInjector = KeystrokeInjector()

    // MARK: - State

    private(set) var state: ClaudeState = .idle {
        didSet {
            guard state != oldValue else { return }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .claudeStateChanged, object: self.state)
            }
        }
    }

    private var pollTimer: DispatchSourceTimer?
    private let monitorQueue = DispatchQueue(label: "com.touchy.monitor", qos: .utility)

    private var stateMachine = StateMachine()
    private var pidTracker = PIDTracker()
    private var lastDisplayedText: String = ""

    /// Public access to the current claude process PID.
    var claudePid: Int32 { pidTracker.lastKnownPid }

    private init() {}

    // MARK: - Start/Stop

    func start() {
        pollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: monitorQueue)
        timer.schedule(deadline: .now(), repeating: TouchyConfig.pollInterval)
        timer.setEventHandler { [weak self] in
            self?.poll()
        }
        timer.resume()
        pollTimer = timer
    }

    func stop() {
        pollTimer?.cancel()
        pollTimer = nil
    }

    // MARK: - Public Actions

    /// Sends Enter (accept) only when Claude is in the .thinking state.
    func sendAccept() {
        guard state == .thinking else {
            logger.info("sendAccept ignored — state is \(self.state, privacy: .public), not .thinking")
            return
        }
        keystrokeInjector.sendKeystroke(
            keyCode: 36, flags: [],
            terminalResolver: terminalResolver,
            claudePid: pidTracker.lastKnownPid
        )
    }

    /// Sends Escape (deny) only when Claude is in the .thinking state.
    func sendDeny() {
        guard state == .thinking else {
            logger.info("sendDeny ignored — state is \(self.state, privacy: .public), not .thinking")
            return
        }
        keystrokeInjector.sendKeystroke(
            keyCode: 53, flags: [],
            terminalResolver: terminalResolver,
            claudePid: pidTracker.lastKnownPid
        )
    }

    /// Sends text followed by Enter to the terminal hosting Claude.
    func sendText(_ text: String) {
        keystrokeInjector.sendText(
            text,
            terminalResolver: terminalResolver,
            claudePid: pidTracker.lastKnownPid
        )
    }

    /// Finds the terminal application hosting the claude process.
    func terminalApp() -> NSRunningApplication? {
        terminalResolver.resolve(fromPid: pidTracker.lastKnownPid)
    }

    // MARK: - Polling

    private func poll() {
        guard let info = processDiscovery.discover() else {
            let previousPid = pidTracker.lastKnownPid
            if pidTracker.update(pid: nil) {
                logger.info("Claude process disappeared (was PID \(previousPid, privacy: .public))")
                resetTracking()
            }
            updateState(.idle, text: "No Claude process found")
            return
        }

        let previousPid = pidTracker.lastKnownPid
        if pidTracker.update(pid: info.pid) {
            logger.info("Claude PID changed \(previousPid, privacy: .public) -> \(info.pid, privacy: .public) — resetting CPU tracking")
            resetTracking()
        }

        let cpu = info.cpu
        let newState = stateMachine.poll(cpu: cpu)

        let newText: String
        if newState == .thinking {
            let rounded = TouchyCore.roundedCPU(cpu)
            newText = "Claude working... (CPU ~\(rounded)%)"
        } else if newState == .idle {
            newText = "Claude idle (PID \(info.pid))"
        } else {
            newText = lastDisplayedText
        }

        updateState(newState, text: newText)
    }

    private func updateState(_ newState: ClaudeState, text: String) {
        state = newState
        if text != lastDisplayedText {
            lastDisplayedText = text
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .claudeOutputUpdated, object: text)
            }
        }
    }

    /// Resets all tracking state — called when claude PID changes or disappears.
    private func resetTracking() {
        processDiscovery.resetCPUTracking()
        stateMachine = StateMachine()
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let claudeStateChanged = Notification.Name("claudeStateChanged")
    static let claudeOutputUpdated = Notification.Name("claudeOutputUpdated")
}
