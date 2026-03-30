// ProcessDiscovery.swift — Touchy
//
// Encapsulates sysctl-based process discovery and CPU delta tracking
// for the `claude` process. No AppKit dependency — pure Darwin calls.

import Foundation
import Darwin
import TouchyCore

/// Information about a discovered `claude` process.
struct ProcInfo {
    let pid: Int32
    let parentPid: Int32
    let cpu: Double
}

/// Discovers the running `claude` process via a single sysctl(KERN_PROC_ALL)
/// call and tracks CPU usage deltas between polls.
final class ProcessDiscovery {

    // CPU delta tracking state
    private var lastCPUTime: Double = 0
    private var lastTimestamp: UInt64 = 0

    /// Resets CPU tracking — call when the claude PID changes or disappears.
    func resetCPUTracking() {
        lastCPUTime = 0
        lastTimestamp = 0
    }

    /// Finds the `claude` process using sysctl and computes its CPU percentage
    /// based on the delta since the last call.
    func discover() -> ProcInfo? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size: Int = 0

        // First call: get buffer size
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }

        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)

        guard sysctl(&mib, UInt32(mib.count), &procs, &size, nil, 0) == 0 else {
            return nil
        }

        let actualCount = size / MemoryLayout<kinfo_proc>.stride

        // Find the claude process with highest CPU time.
        // NOTE: bestCPU is total accumulated CPU time, not instantaneous percentage.
        // With multiple concurrent 'claude' processes, this selects the one with the
        // most historical CPU time (typically the longest-running instance), not
        // necessarily the most currently active one.
        var bestPid: Int32 = 0
        var bestParentPid: Int32 = 0
        var bestCPU: Double = 0

        for i in 0..<actualCount {
            let proc = procs[i]
            let pid = proc.kp_proc.p_pid
            let ppid = proc.kp_eproc.e_ppid
            let name = withUnsafePointer(to: proc.kp_proc.p_comm) { ptr in
                String(cString: UnsafeRawPointer(ptr).assumingMemoryBound(to: CChar.self))
            }

            guard name == "claude" else { continue }

            // Get CPU usage via proc_pidinfo
            var taskInfo = proc_taskinfo()
            let infoSize = Int32(MemoryLayout<proc_taskinfo>.size)
            let ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, infoSize)

            if ret == infoSize {
                let totalTime = Double(taskInfo.pti_total_user + taskInfo.pti_total_system) / 1_000_000_000.0
                if totalTime > bestCPU {
                    bestCPU = totalTime
                    bestPid = pid
                    bestParentPid = ppid
                }
            }
        }

        guard bestPid > 0 else { return nil }

        // Compute CPU % from delta between polls
        let now = DispatchTime.now().uptimeNanoseconds
        let cpuPercent = computeCPUPercentage(totalTime: bestCPU, timestamp: now)

        return ProcInfo(pid: bestPid, parentPid: bestParentPid, cpu: cpuPercent)
    }

    // MARK: - Private

    private func computeCPUPercentage(totalTime: Double, timestamp: UInt64) -> Double {
        let result = TouchyCore.cpuPercentage(
            totalTime: totalTime,
            timestamp: timestamp,
            lastCPUTime: lastCPUTime,
            lastTimestamp: lastTimestamp
        )
        lastCPUTime = totalTime
        lastTimestamp = timestamp
        return result
    }
}
