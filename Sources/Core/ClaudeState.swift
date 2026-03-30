import Foundation

// Enum of observable states for the Claude process monitor.

/// Represents the activity state of a monitored Claude process.
public enum ClaudeState: Equatable, CustomStringConvertible {
    case idle
    case thinking

    public var description: String {
        switch self {
        case .idle: return ".idle"
        case .thinking: return ".thinking"
        }
    }
}
