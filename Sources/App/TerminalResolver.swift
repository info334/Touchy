// TerminalResolver.swift — Touchy
//
// Resolves which terminal application hosts the `claude` process by walking
// the process tree upward and matching against known terminal bundle IDs.

import Foundation
import AppKit
import Darwin

/// Resolves the host terminal application for a given process PID.
struct TerminalResolver {

    /// Known terminal app bundle identifiers for keystroke targeting.
    static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "dev.warp.Warp-Stable",
        "dev.warp.Warp",
        "com.googlecode.iterm2",
        "net.kovidgoyal.kitty",
        "co.zeit.hyper",
        "com.github.wez.wezterm"
    ]

    /// Finds the terminal application hosting the process identified by `fromPid`
    /// by walking up the parent PID chain and matching against known terminal bundles.
    /// Falls back to the frontmost (or any) running terminal if the tree walk fails.
    func resolve(fromPid pid: Int32) -> NSRunningApplication? {
        guard pid > 0 else { return nil }

        let terminalApps = NSWorkspace.shared.runningApplications.filter { app in
            guard let bundleID = app.bundleIdentifier else { return false }
            return TerminalResolver.terminalBundleIDs.contains(bundleID)
        }

        // Walk up the parent PID chain from claude to find which terminal owns it
        var currentPid = pid
        var visited = Set<Int32>()

        while currentPid > 1 && !visited.contains(currentPid) {
            visited.insert(currentPid)

            if let app = terminalApps.first(where: { $0.processIdentifier == currentPid }) {
                return app
            }

            // Get parent PID via sysctl
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, currentPid]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.size
            guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { break }
            let ppid = info.kp_eproc.e_ppid
            if ppid == currentPid { break }
            currentPid = ppid
        }

        // Fallback: return the frontmost terminal app if tree walk failed
        return terminalApps.first(where: { $0.isActive }) ?? terminalApps.first
    }
}
