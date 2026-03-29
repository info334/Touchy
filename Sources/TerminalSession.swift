import Foundation
import AppKit
import Darwin

// MARK: - Claude State

enum ClaudeState: Equatable {
    case idle
    case thinking
}

// MARK: - ClaudeMonitor

class ClaudeMonitor {

    static let shared = ClaudeMonitor()

    private(set) var state: ClaudeState = .idle {
        didSet {
            guard state != oldValue else { return }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .claudeStateChanged, object: self.state)
            }
        }
    }

    var claudePid: Int32 { lastKnownPid }

    private var pollTimer: DispatchSourceTimer?
    private var costTimer: DispatchSourceTimer?
    private let monitorQueue = DispatchQueue(label: "com.touchy.monitor", qos: .utility)

    private let thinkingCPUThreshold: Double = 5.0
    private var consecutiveHighCPU = 0
    private var consecutiveLowCPU = 0
    private var lastDisplayedText: String = ""

    private var lastKnownPid: Int32 = 0

    private static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "dev.warp.Warp-Stable",
        "dev.warp.Warp",
        "com.googlecode.iterm2",
        "net.kovidgoyal.kitty",
        "co.zeit.hyper",
        "com.github.wez.wezterm"
    ]

    // Cost tracking via DispatchSource file watcher
    private var sessionJsonlPath: String?
    private var fileWatcherSource: DispatchSourceFileSystemObject?
    private var fileWatcherFD: Int32 = -1
    private var lastJsonlOffset: UInt64 = 0
    private var sessionCheckTimer: DispatchSourceTimer?
    private var totalInputTokens: Int = 0
    private var totalOutputTokens: Int = 0
    private var totalCacheReadTokens: Int = 0
    private var totalCacheCreateTokens: Int = 0

    private(set) var isExtraUsage: Bool = false

    private init() {}

    // MARK: - Start/Stop

    func start() {
        // CPU polling
        pollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: monitorQueue)
        timer.schedule(deadline: .now(), repeating: 1.0)
        timer.setEventHandler { [weak self] in
            self?.poll()
        }
        timer.resume()
        pollTimer = timer

        // Session check timer — every 30s, detect new sessions + initial connect
        sessionCheckTimer?.cancel()
        let st = DispatchSource.makeTimerSource(queue: monitorQueue)
        st.schedule(deadline: .now() + 3.0, repeating: 30.0)
        st.setEventHandler { [weak self] in
            self?.connectToSessionIfNeeded()
        }
        st.resume()
        sessionCheckTimer = st
    }

    func stop() {
        pollTimer?.cancel()
        pollTimer = nil
        stopFileWatcher()
        sessionCheckTimer?.cancel()
        sessionCheckTimer = nil
    }

    // MARK: - Send Keystrokes

    func sendAccept() {
        guard state == .thinking else {
            NSLog("[ClaudeMonitor] sendAccept ignored — state is \(state), not .thinking")
            return
        }
        sendKeystroke(keyCode: 36, flags: [])
    }

    func sendDeny() {
        guard state == .thinking else {
            NSLog("[ClaudeMonitor] sendDeny ignored — state is \(state), not .thinking")
            return
        }
        sendKeystroke(keyCode: 53, flags: [])
    }

    /// Sends Escape without state guard — user may want to interrupt anytime.
    func sendInterrupt() {
        sendKeystroke(keyCode: 53, flags: [])
    }

    func sendText(_ text: String) {
        DispatchQueue(label: "com.touchy.sendText", qos: .userInitiated).async { [self] in
            let source = CGEventSource(stateID: .hidSystemState)
            for char in text {
                self.sendCharacter(char, source: source)
                usleep(5000)
            }
            self.sendKeystroke(keyCode: 36, flags: [])
        }
    }

    // MARK: - Process Monitoring

    private var pollCount = 0
    private func poll() {
        pollCount += 1
        if pollCount <= 3 { NSLog("[ClaudeMonitor] poll #%d", pollCount) }
        guard let info = claudeProcessInfo() else {
            if pollCount <= 5 { NSLog("[ClaudeMonitor] poll #%d — no claude process", pollCount) }
            if lastKnownPid != 0 {
                resetCPUTracking()
            }
            updateState(.idle, text: "No Claude process found")
            return
        }

        if info.pid != lastKnownPid {
            if lastKnownPid != 0 {
                resetCPUTracking()
            }
            lastKnownPid = info.pid
        }

        let cpu = info.cpu

        if cpu > thinkingCPUThreshold {
            consecutiveHighCPU = min(consecutiveHighCPU + 1, 3)
            consecutiveLowCPU = 0
        } else {
            consecutiveLowCPU = min(consecutiveLowCPU + 1, 3)
            consecutiveHighCPU = 0
        }

        let newState: ClaudeState
        let newText: String

        if consecutiveHighCPU >= 2 {
            newState = .thinking
            let roundedCPU = Int(round(cpu / 5.0) * 5)
            newText = "Working ~\(roundedCPU)%"
        } else if consecutiveLowCPU >= 2 {
            newState = .idle
            newText = "Idle"
        } else {
            newState = state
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

    private func resetCPUTracking() {
        lastCPUTime = 0
        lastTimestamp = 0
        consecutiveHighCPU = 0
        consecutiveLowCPU = 0
        lastKnownPid = 0
        // Reset cost tracking + reconnect file watcher on next session check
        stopFileWatcher()
        sessionJsonlPath = nil
        lastJsonlOffset = 0
        totalInputTokens = 0
        totalOutputTokens = 0
        totalCacheReadTokens = 0
        totalCacheCreateTokens = 0
        isExtraUsage = false
    }

    // MARK: - Process Info via ps (sysctl is sandboxed on macOS)

    private struct ProcInfo {
        let pid: Int32
        let cpu: Double
    }

    /// Uses `ps` to find the claude process — sysctl cannot see other users' processes on modern macOS.
    private func claudeProcessInfo() -> ProcInfo? {
        let pipe = Pipe()
        let process = Foundation.Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "ps -eo pid,%cpu,comm | grep -w claude | grep -v grep | grep -v Touchy | head -1"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        // Read BEFORE waitUntilExit to prevent pipe deadlock
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !output.isEmpty else { return nil }

        let parts = output.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2,
              let pid = Int32(parts[0]),
              let cpu = Double(String(parts[1]).replacingOccurrences(of: ",", with: ".")) else {
            return nil
        }

        return ProcInfo(pid: pid, cpu: cpu)
    }

    private var lastCPUTime: Double = 0
    private var lastTimestamp: UInt64 = 0

    private func cpuPercentage(pid: Int32, totalTime: Double, timestamp: UInt64) -> Double {
        defer {
            lastCPUTime = totalTime
            lastTimestamp = timestamp
        }

        guard lastTimestamp > 0 else { return 0 }

        let timeDelta = Double(timestamp - lastTimestamp) / 1_000_000_000.0
        guard timeDelta > 0 else { return 0 }

        let cpuDelta = totalTime - lastCPUTime
        return (cpuDelta / timeDelta) * 100.0
    }

    // MARK: - Terminal App Resolution

    func terminalApp() -> NSRunningApplication? {
        let claudePid = lastKnownPid
        guard claudePid > 0 else { return nil }

        let terminalApps = NSWorkspace.shared.runningApplications.filter { app in
            guard let bundleID = app.bundleIdentifier else { return false }
            return ClaudeMonitor.terminalBundleIDs.contains(bundleID)
        }

        var currentPid = claudePid
        var visited = Set<Int32>()

        while currentPid > 1 && !visited.contains(currentPid) {
            visited.insert(currentPid)

            if let app = terminalApps.first(where: { $0.processIdentifier == currentPid }) {
                return app
            }

            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, currentPid]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.size
            guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { break }
            let ppid = info.kp_eproc.e_ppid
            if ppid == currentPid { break }
            currentPid = ppid
        }

        return terminalApps.first(where: { $0.isActive }) ?? terminalApps.first
    }

    // MARK: - Cost Monitoring (DispatchSource file watcher)

    /// Find the active session JSONL — most recently modified .jsonl in ~/.claude/projects/
    private func findActiveSessionJsonl() -> String? {
        let claudeDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        guard let enumerator = FileManager.default.enumerator(
            at: claudeDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var newest: (path: String, date: Date)?

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl" else { continue }
            guard let date = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
            if newest == nil || date > newest!.date {
                newest = (fileURL.path, date)
            }
        }

        return newest?.path
    }

    /// Connect to the active session JSONL if not already connected (or if session changed)
    private func connectToSessionIfNeeded() {
        guard let path = findActiveSessionJsonl() else { return }

        if path == sessionJsonlPath && fileWatcherSource != nil {
            return // already watching this file
        }

        // New session or first connect
        stopFileWatcher()
        sessionJsonlPath = path
        lastJsonlOffset = 0
        totalInputTokens = 0
        totalOutputTokens = 0
        totalCacheReadTokens = 0
        totalCacheCreateTokens = 0

        // Preload existing tokens from the file
        preloadTokens(from: path)

        // Start file watcher
        startFileWatcher(path: path)

        NSLog("[CostMonitor] watching %@", (path as NSString).lastPathComponent)
    }

    /// Preload all token usage from the existing file content
    private func preloadTokens(from path: String) {
        guard let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { handle.closeFile() }

        let data = handle.readDataToEndOfFile()
        lastJsonlOffset = handle.offsetInFile

        guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
        processJsonlLines(text)
    }

    /// Start a DispatchSource that fires on every write to the JSONL file
    private func startFileWatcher(path: String) {
        let fd = open(path, O_RDONLY | O_EVTONLY)
        guard fd >= 0 else { return }
        fileWatcherFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend],
            queue: monitorQueue
        )

        source.setEventHandler { [weak self] in
            self?.readNewJsonlData()
        }

        source.setCancelHandler {
            close(fd)
        }

        source.resume()
        fileWatcherSource = source
    }

    private func stopFileWatcher() {
        fileWatcherSource?.cancel()
        fileWatcherSource = nil
        fileWatcherFD = -1
    }

    /// Read only new bytes since lastJsonlOffset
    private func readNewJsonlData() {
        guard let path = sessionJsonlPath else { return }
        guard let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { handle.closeFile() }

        handle.seek(toFileOffset: lastJsonlOffset)
        let data = handle.readDataToEndOfFile()
        let newOffset = handle.offsetInFile
        guard newOffset > lastJsonlOffset else { return }
        lastJsonlOffset = newOffset

        guard let text = String(data: data, encoding: .utf8) else { return }
        processJsonlLines(text)
    }

    /// Parse JSONL lines and accumulate token usage
    private func processJsonlLines(_ text: String) {
        for line in text.split(separator: "\n") where !line.isEmpty {
            // Detect "extra usage" mode from raw line text
            if !isExtraUsage && line.localizedCaseInsensitiveContains("extra usage") {
                isExtraUsage = true
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .claudeExtraUsage, object: nil)
                }
            }

            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let message = json["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else { continue }

            if let v = usage["input_tokens"] as? Int { totalInputTokens += v }
            if let v = usage["output_tokens"] as? Int { totalOutputTokens += v }
            if let v = usage["cache_read_input_tokens"] as? Int { totalCacheReadTokens += v }
            if let v = usage["cache_creation_input_tokens"] as? Int { totalCacheCreateTokens += v }
        }

        emitCostNotification()
    }

    private func emitCostNotification() {
        let totalK = (totalInputTokens + totalOutputTokens + totalCacheReadTokens + totalCacheCreateTokens) / 1000

        let costText: String
        if totalK < 1000 {
            costText = "\(totalK)K"
        } else {
            let totalM = Double(totalK) / 1000.0
            costText = String(format: "%.1fM", totalM)
        }

        let color: NSColor = .white

        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .claudeCostUpdated,
                object: ["text": costText, "color": color] as [String: Any]
            )
        }
    }

    // MARK: - Keystroke Injection

    private func sendKeystroke(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        keyDown.flags = flags
        keyUp.flags = flags

        if let terminalApp = terminalApp() {
            let pid = terminalApp.processIdentifier
            keyDown.postToPid(pid)
            keyUp.postToPid(pid)
        } else {
            keyDown.post(tap: .cghidEventTap)
            keyUp.post(tap: .cghidEventTap)
        }
    }

    private func sendCharacter(_ char: Character, source: CGEventSource?) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) else { return }
        let utf16 = Array(String(char).utf16)
        event.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)

        if let terminalApp = terminalApp() {
            let pid = terminalApp.processIdentifier
            event.postToPid(pid)
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                up.postToPid(pid)
            }
        } else {
            event.post(tap: .cghidEventTap)
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                up.post(tap: .cghidEventTap)
            }
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let claudeStateChanged = Notification.Name("claudeStateChanged")
    static let claudeOutputUpdated = Notification.Name("claudeOutputUpdated")
    static let claudeCostUpdated = Notification.Name("claudeCostUpdated")
    static let claudeExtraUsage = Notification.Name("claudeExtraUsage")
}
