import Foundation

// Text formatting helpers for the Touch Bar UI. Rounds CPU values
// to reduce label churn and formats status strings.

/// Rounds a CPU percentage to the nearest multiple of 5.
/// Used to reduce notification churn in the Touch Bar display.
public func roundedCPU(_ cpu: Double) -> Int {
    return Int(round(cpu / 5.0) * 5)
}

/// Formats CPU usage for display in the Touch Bar label.
public func roundedCPUText(cpu: Double) -> String {
    let rounded = roundedCPU(cpu)
    return "Claude working... (CPU ~\(rounded)%)"
}

/// Formats the idle status text including the process PID.
public func idleText(pid: Int32) -> String {
    return "Claude idle (PID \(pid))"
}
