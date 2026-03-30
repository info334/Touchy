import Foundation

/// Centralised configuration constants for the Touchy application.
/// Uses a caseless enum to prevent accidental instantiation.

// MARK: - Configuracion centralizada de constantes de Touchy

public enum TouchyConfig {

    /// CPU usage percentage above which a reading counts as "high".
    /// 5 % is well above idle noise yet low enough to catch the claude
    /// process the moment it starts doing real work (compilation, inference).
    public static let cpuThreshold: Double = 5.0

    /// Number of consecutive readings in the same direction required
    /// before the state machine transitions (idle <-> thinking).
    /// A value of 2 avoids single-poll spikes triggering false transitions.
    public static let consecutiveReadingsToTransition: Int = 2

    /// Maximum value for the consecutive-reading counters.
    /// Clamping prevents unbounded growth when the process stays in one
    /// state for a long time, and keeps the transition snappy on reversal.
    public static let maxConsecutiveReadings: Int = 3

    /// Interval in seconds between CPU polls of the claude process.
    public static let pollInterval: TimeInterval = 1.0

    /// Microseconds to sleep between individual characters when injecting
    /// text into the terminal via CGEvent.  Prevents characters from being
    /// swallowed when the terminal input buffer fills up.
    public static let sendTextCharacterDelay: UInt32 = 5_000
}
