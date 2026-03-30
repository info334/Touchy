import Foundation

// Walks the process parent chain to find the terminal application
// hosting the claude process. Used for targeted keystroke injection.

/// Walks up a process tree from a given PID looking for a terminal process.
///
/// - Parameters:
///   - startPid: The PID to start walking from.
///   - parentMap: Map of child PID to parent PID.
///   - terminalPids: Set of known terminal PIDs to match against.
/// - Returns: The terminal PID if found, or `nil` if the chain ends without a match.
public func walkProcessTree(from startPid: Int32, parentMap: [Int32: Int32], terminalPids: Set<Int32>) -> Int32? {
    var current = startPid
    var visited = Set<Int32>()
    while current > 1 && !visited.contains(current) {
        visited.insert(current)
        if terminalPids.contains(current) { return current }
        guard let parent = parentMap[current], parent != current else { return nil }
        current = parent
    }
    return nil
}
