import Foundation

// Tracks PID changes of the claude process so the monitor can reset
// CPU tracking state when the process restarts or disappears.

/// Tracks changes in the monitored Claude process PID.
///
/// Returns `true` from `update(pid:)` when the PID changes or disappears,
/// signalling that CPU tracking state should be reset.
public struct PIDTracker {
    public private(set) var lastKnownPid: Int32 = 0

    public init() {}

    /// Updates the tracker with a new PID observation.
    /// - Returns: `true` if the PID changed or disappeared (reset needed).
    public mutating func update(pid: Int32?) -> Bool {
        guard let pid = pid else {
            if lastKnownPid != 0 { reset(); return true }
            return false
        }
        if pid != lastKnownPid && lastKnownPid != 0 {
            reset()
            lastKnownPid = pid
            return true
        }
        lastKnownPid = pid
        return false
    }

    public mutating func reset() {
        lastKnownPid = 0
    }
}
