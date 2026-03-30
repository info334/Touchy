import Foundation

// Pure function: calculates CPU usage percentage from delta-based time
// measurements. No side effects, no state.

/// Calculates CPU usage percentage from delta-based time measurements.
///
/// - Parameters:
///   - totalTime: Cumulative CPU time (user + system) in seconds.
///   - timestamp: Current timestamp in nanoseconds.
///   - lastCPUTime: Previous cumulative CPU time.
///   - lastTimestamp: Previous timestamp in nanoseconds.
/// - Returns: CPU usage as a percentage (0-100+). Returns 0 on first call.
public func cpuPercentage(
    totalTime: Double,
    timestamp: UInt64,
    lastCPUTime: Double,
    lastTimestamp: UInt64
) -> Double {
    guard lastTimestamp > 0 else { return 0 }
    let timeDelta = Double(timestamp - lastTimestamp) / 1_000_000_000.0
    guard timeDelta > 0 else { return 0 }
    let cpuDelta = totalTime - lastCPUTime
    return (cpuDelta / timeDelta) * 100.0
}
