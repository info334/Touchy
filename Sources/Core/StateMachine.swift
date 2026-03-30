import Foundation

// State transition logic with hysteresis. Requires consecutive readings
// above/below the CPU threshold before changing state.

/// Determines Claude's activity state based on consecutive CPU readings.
///
/// Requires two consecutive high-CPU polls to transition to `.thinking`
/// and two consecutive low-CPU polls to transition back to `.idle`.
/// Counters are clamped at 3 to avoid unbounded growth.
public struct StateMachine {
    public var state: ClaudeState = .idle
    public var consecutiveHighCPU: Int = 0
    public var consecutiveLowCPU: Int = 0

    public init() {}

    @discardableResult
    public mutating func poll(cpu: Double) -> ClaudeState {
        if cpu > TouchyConfig.cpuThreshold {
            consecutiveHighCPU = min(consecutiveHighCPU + 1, TouchyConfig.maxConsecutiveReadings)
            consecutiveLowCPU = 0
        } else {
            consecutiveLowCPU = min(consecutiveLowCPU + 1, TouchyConfig.maxConsecutiveReadings)
            consecutiveHighCPU = 0
        }

        if consecutiveHighCPU >= TouchyConfig.consecutiveReadingsToTransition {
            state = .thinking
        } else if consecutiveLowCPU >= TouchyConfig.consecutiveReadingsToTransition {
            state = .idle
        }

        return state
    }
}
