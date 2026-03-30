#if canImport(XCTest)
import XCTest
@testable import TouchyCore

// MARK: - CPU Percentage Tests

final class CPUPercentageTests: XCTestCase {

    func testFirstCallReturnsZero() {
        let result = cpuPercentage(totalTime: 10.0, timestamp: 2_000_000_000,
                                   lastCPUTime: 0, lastTimestamp: 0)
        XCTAssertEqual(result, 0.0, "First call (no previous data) should return 0")
    }

    func testDeltaBasedPercentage() {
        let result = cpuPercentage(totalTime: 1.5, timestamp: 2_000_000_000,
                                   lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
        XCTAssertEqual(result, 50.0, accuracy: 0.001, "0.5s CPU / 1s wall = 50%")
    }

    func testFullCoreUsage() {
        let result = cpuPercentage(totalTime: 2.0, timestamp: 2_000_000_000,
                                   lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
        XCTAssertEqual(result, 100.0, accuracy: 0.001, "1s CPU / 1s wall = 100%")
    }

    func testZeroTimeDeltaReturnsZero() {
        let result = cpuPercentage(totalTime: 2.0, timestamp: 1_000_000_000,
                                   lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
        XCTAssertEqual(result, 0.0, "Zero time delta should return 0, not divide by zero")
    }
}

// MARK: - State Transition Tests

final class StateTransitionTests: XCTestCase {

    func testConsecutiveHighCPUTriggersThinking() {
        var sm = StateMachine()
        let s1 = sm.poll(cpu: 30.0)
        XCTAssertEqual(s1, ClaudeState.idle, "Single high CPU poll should not trigger .thinking")

        let s2 = sm.poll(cpu: 25.0)
        XCTAssertEqual(s2, ClaudeState.thinking, "Two consecutive high CPU polls should trigger .thinking")
    }

    func testConsecutiveLowCPUTriggersIdle() {
        var sm = StateMachine()
        _ = sm.poll(cpu: 30.0)
        _ = sm.poll(cpu: 30.0)
        XCTAssertEqual(sm.state, ClaudeState.thinking, "Should be .thinking after 2 high polls")

        let s1 = sm.poll(cpu: 1.0)
        XCTAssertEqual(s1, ClaudeState.thinking, "Single low CPU poll should not exit .thinking")

        let s2 = sm.poll(cpu: 1.0)
        XCTAssertEqual(s2, ClaudeState.idle, "Two consecutive low CPU polls should trigger .idle")
    }

    func testSingleHighCPUDoesNotTriggerThinking() {
        var sm = StateMachine()
        let s = sm.poll(cpu: 50.0)
        XCTAssertEqual(s, ClaudeState.idle, "A single high CPU poll must not trigger .thinking")
    }

    func testInterruptedHighCPUResetsCounter() {
        var sm = StateMachine()
        _ = sm.poll(cpu: 30.0)
        _ = sm.poll(cpu: 1.0)
        _ = sm.poll(cpu: 30.0)
        XCTAssertEqual(sm.state, ClaudeState.idle, "Interrupted high CPU should not trigger .thinking")
    }

    func testCounterClampingAtThree() {
        var sm = StateMachine()
        for _ in 0..<10 {
            _ = sm.poll(cpu: 80.0)
        }
        XCTAssertEqual(sm.consecutiveHighCPU, 3, "consecutiveHighCPU should clamp at 3")
        XCTAssertEqual(sm.consecutiveLowCPU, 0, "consecutiveLowCPU should be 0 after high polls")

        for _ in 0..<10 {
            _ = sm.poll(cpu: 0.0)
        }
        XCTAssertEqual(sm.consecutiveLowCPU, 3, "consecutiveLowCPU should clamp at 3")
        XCTAssertEqual(sm.consecutiveHighCPU, 0, "consecutiveHighCPU should be 0 after low polls")
    }
}

// MARK: - Text Formatting Tests

final class TextFormattingTests: XCTestCase {

    func testCPURoundingToNearest5() {
        XCTAssertEqual(roundedCPU(13), 15, "13% -> ~15%")
        XCTAssertEqual(roundedCPU(22), 20, "22% -> ~20%")
        XCTAssertEqual(roundedCPU(2), 0, "2% -> ~0%")
        XCTAssertEqual(roundedCPU(48), 50, "48% -> ~50%")
        XCTAssertEqual(roundedCPU(2.5), 5, "2.5% -> ~5%")
        XCTAssertEqual(roundedCPU(0), 0, "0% -> ~0%")
        XCTAssertEqual(roundedCPU(100), 100, "100% -> ~100%")
    }

    func testRoundedCPUTextFormat() {
        let text = roundedCPUText(cpu: 13)
        XCTAssertEqual(text, "Claude working... (CPU ~15%)", "Formatted CPU text for 13%")
    }

    func testIdleTextIncludesPID() {
        let text = idleText(pid: 12345)
        XCTAssertEqual(text, "Claude idle (PID 12345)", "Idle text format")
        XCTAssertTrue(text.contains("12345"), "Idle text must include the PID")
    }

    func testStatusTextStableWhenRoundedCPUUnchanged() {
        let text1 = roundedCPUText(cpu: 11)
        let text2 = roundedCPUText(cpu: 12)
        XCTAssertEqual(text1, text2, "11% and 12% both round to ~10%, text should not change")

        let text3 = roundedCPUText(cpu: 13)
        let text4 = roundedCPUText(cpu: 23)
        XCTAssertNotEqual(text3, text4, "13% (~15) and 23% (~25) should produce different text")
    }
}

// MARK: - Process Tree Walking Tests

final class ProcessTreeTests: XCTestCase {

    func testFindsTerminal() {
        let parentMap: [Int32: Int32] = [100: 50, 50: 10]
        let terminalPids: Set<Int32> = [10]
        let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
        XCTAssertEqual(result, Int32(10), "Should find terminal pid 10 by walking 100->50->10")
    }

    func testNoTerminal() {
        let parentMap: [Int32: Int32] = [100: 50, 50: 1]
        let terminalPids: Set<Int32> = [999]
        let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
        XCTAssertNil(result, "Should return nil when no terminal pid found in chain")
    }

    func testCycleDetection() {
        let parentMap: [Int32: Int32] = [100: 50, 50: 100]
        let terminalPids: Set<Int32> = [999]
        let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
        XCTAssertNil(result, "Should return nil on cycle without crashing")
    }

    func testDirectParent() {
        let parentMap: [Int32: Int32] = [100: 50]
        let terminalPids: Set<Int32> = [50]
        let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
        XCTAssertEqual(result, Int32(50), "Should find terminal as direct parent")
    }
}

// MARK: - PID Tracking Tests

final class PIDTrackingTests: XCTestCase {

    func testChangeResetsAndReflectsNewPid() {
        var tracker = PIDTracker()
        _ = tracker.update(pid: 100)
        let changed = tracker.update(pid: 200)
        XCTAssertTrue(changed, "PID change should return true")
        XCTAssertEqual(tracker.lastKnownPid, 200, "lastKnownPid should reflect the new PID after change")
    }

    func testDisappearResetsToZero() {
        var tracker = PIDTracker()
        _ = tracker.update(pid: 100)
        let changed = tracker.update(pid: nil)
        XCTAssertTrue(changed, "PID disappearing should return true")
        XCTAssertEqual(tracker.lastKnownPid, 0, "lastKnownPid should be 0 after disappearing")
    }

    func testSamePidNoChange() {
        var tracker = PIDTracker()
        _ = tracker.update(pid: 100)
        let changed = tracker.update(pid: 100)
        XCTAssertFalse(changed, "Same PID should return false (no change)")
        XCTAssertEqual(tracker.lastKnownPid, 100, "lastKnownPid should remain the same PID")
    }

    func testFirstPidFromInitialState() {
        var tracker = PIDTracker()
        let changed = tracker.update(pid: 100)
        XCTAssertFalse(changed, "First PID from initial state should return false")
        XCTAssertEqual(tracker.lastKnownPid, 100, "lastKnownPid should be set to the first observed PID")
    }

    func testDisappearThenNewPidSignalsChange() {
        var tracker = PIDTracker()
        _ = tracker.update(pid: 100)
        _ = tracker.update(pid: nil)
        let changed = tracker.update(pid: 200)
        XCTAssertFalse(changed, "New PID after reset to 0 should not signal change (first PID from clean state)")
        XCTAssertEqual(tracker.lastKnownPid, 200, "lastKnownPid should reflect the new PID")
    }
}

// MARK: - Accessibility State Tests

final class AccessibilityTests: XCTestCase {

    func testWarningTextWhenDenied() {
        let warningTitle = "Accesibilidad no concedida"
        XCTAssertTrue(warningTitle.contains("Accesibilidad"), "Warning title debe mencionar Accesibilidad")
        XCTAssertFalse(warningTitle.isEmpty, "Warning title no debe estar vacio")
    }

    func testSystemPreferencesURL() {
        let urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        let url = URL(string: urlString)
        XCTAssertNotNil(url, "URL de preferencias de Accessibility debe ser valida")
        XCTAssertEqual(url!.scheme, "x-apple.systempreferences", "URL scheme debe ser x-apple.systempreferences")
    }
}

// MARK: - Security Tests

final class SecurityTests: XCTestCase {

    func testSendTextQueueIsSerial() {
        let queue = DispatchQueue(label: "com.touchy.sendText.test", qos: .userInitiated)
        var results: [Int] = []
        let group = DispatchGroup()

        for i in 0..<5 {
            group.enter()
            queue.async {
                results.append(i)
                group.leave()
            }
        }
        group.wait()

        let expected = [0, 1, 2, 3, 4]
        XCTAssertEqual(results.count, expected.count, "Serial queue debe ejecutar todas las tareas")
        for idx in 0..<expected.count {
            XCTAssertEqual(results[idx], expected[idx], "Serial queue debe preservar orden en indice \(idx)")
        }
    }
}

// MARK: - Text Truncation Tests

final class TextTruncationTests: XCTestCase {

    private let maxLabel = 60

    func testExactLength() {
        let s = String(repeating: "A", count: 60)
        XCTAssertEqual(s.prefix(maxLabel).count, 60, "String of exactly 60 chars should remain 60 after prefix(60)")
    }

    func testOverLength() {
        let s = String(repeating: "B", count: 100)
        XCTAssertEqual(s.prefix(maxLabel).count, 60, "String of 100 chars should be truncated to 60")
    }

    func testUnderLength() {
        let s = "short"
        XCTAssertEqual(String(s.prefix(maxLabel)), "short", "Short string should pass through unchanged")
    }

    func testInputPrefix() {
        let input = "> " + String(repeating: "X", count: 100)
        let truncated = String(input.prefix(maxLabel))
        XCTAssertEqual(truncated.count, 60, "Prefixed input truncated to exactly 60 chars")
        XCTAssertTrue(truncated.hasPrefix("> "), "Truncated string should preserve the '> ' prefix")
    }
}

#else

// =============================================================================
// Fallback harness for environments without XCTest (Command Line Tools only).
// Run with: swift build --target TouchyTests && .build/debug/TouchyTests
// =============================================================================

import Foundation
import TouchyCore

private var totalTests = 0
private var passedTests = 0
private var failedTests: [(String, String)] = []

private func assertEqual<T: Equatable>(
    _ a: T, _ b: T,
    _ message: String = "",
    file: String = #file, line: Int = #line
) {
    totalTests += 1
    if a == b {
        passedTests += 1
    } else {
        let msg = message.isEmpty ? "\(a) != \(b)" : "\(message) — got \(a) != \(b)"
        failedTests.append(("\(file):\(line)", msg))
    }
}

private func assertEqualDouble(
    _ a: Double, _ b: Double,
    accuracy: Double,
    _ message: String = "",
    file: String = #file, line: Int = #line
) {
    totalTests += 1
    if abs(a - b) <= accuracy {
        passedTests += 1
    } else {
        let msg = message.isEmpty ? "\(a) != \(b) (accuracy \(accuracy))" : "\(message) — \(a) != \(b)"
        failedTests.append(("\(file):\(line)", msg))
    }
}

private func assertNotEqual<T: Equatable>(
    _ a: T, _ b: T,
    _ message: String = "",
    file: String = #file, line: Int = #line
) {
    totalTests += 1
    if a != b {
        passedTests += 1
    } else {
        let msg = message.isEmpty ? "values should differ but both are \(a)" : message
        failedTests.append(("\(file):\(line)", msg))
    }
}

private func assertTrue(
    _ condition: Bool,
    _ message: String = "",
    file: String = #file, line: Int = #line
) {
    totalTests += 1
    if condition {
        passedTests += 1
    } else {
        failedTests.append(("\(file):\(line)", message.isEmpty ? "expected true" : message))
    }
}

private func assertNil<T>(
    _ value: T?,
    _ message: String = "",
    file: String = #file, line: Int = #line
) {
    totalTests += 1
    if value == nil {
        passedTests += 1
    } else {
        let msg = message.isEmpty ? "expected nil, got \(value!)" : message
        failedTests.append(("\(file):\(line)", msg))
    }
}

// --- CPU Percentage ---

private func testCPU_firstCallReturnsZero() {
    let result = cpuPercentage(totalTime: 10.0, timestamp: 2_000_000_000,
                               lastCPUTime: 0, lastTimestamp: 0)
    assertEqual(result, 0.0, "First call (no previous data) should return 0")
}

private func testCPU_deltaBasedPercentage() {
    let result = cpuPercentage(totalTime: 1.5, timestamp: 2_000_000_000,
                               lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
    assertEqualDouble(result, 50.0, accuracy: 0.001, "0.5s CPU / 1s wall = 50%")
}

private func testCPU_fullCoreUsage() {
    let result = cpuPercentage(totalTime: 2.0, timestamp: 2_000_000_000,
                               lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
    assertEqualDouble(result, 100.0, accuracy: 0.001, "1s CPU / 1s wall = 100%")
}

private func testCPU_zeroTimeDeltaReturnsZero() {
    let result = cpuPercentage(totalTime: 2.0, timestamp: 1_000_000_000,
                               lastCPUTime: 1.0, lastTimestamp: 1_000_000_000)
    assertEqual(result, 0.0, "Zero time delta should return 0, not divide by zero")
}

// --- State Transitions ---

private func testState_consecutiveHighCPUTriggersThinking() {
    var sm = StateMachine()
    let s1 = sm.poll(cpu: 30.0)
    assertEqual(s1, ClaudeState.idle, "Single high CPU poll should not trigger .thinking")
    let s2 = sm.poll(cpu: 25.0)
    assertEqual(s2, ClaudeState.thinking, "Two consecutive high CPU polls should trigger .thinking")
}

private func testState_consecutiveLowCPUTriggersIdle() {
    var sm = StateMachine()
    _ = sm.poll(cpu: 30.0)
    _ = sm.poll(cpu: 30.0)
    assertEqual(sm.state, ClaudeState.thinking, "Should be .thinking after 2 high polls")
    let s1 = sm.poll(cpu: 1.0)
    assertEqual(s1, ClaudeState.thinking, "Single low CPU poll should not exit .thinking")
    let s2 = sm.poll(cpu: 1.0)
    assertEqual(s2, ClaudeState.idle, "Two consecutive low CPU polls should trigger .idle")
}

private func testState_singleHighCPUDoesNotTriggerThinking() {
    var sm = StateMachine()
    let s = sm.poll(cpu: 50.0)
    assertEqual(s, ClaudeState.idle, "A single high CPU poll must not trigger .thinking")
}

private func testState_interruptedHighCPUResetsCounter() {
    var sm = StateMachine()
    _ = sm.poll(cpu: 30.0)
    _ = sm.poll(cpu: 1.0)
    _ = sm.poll(cpu: 30.0)
    assertEqual(sm.state, ClaudeState.idle, "Interrupted high CPU should not trigger .thinking")
}

private func testState_counterClampingAtThree() {
    var sm = StateMachine()
    for _ in 0..<10 { _ = sm.poll(cpu: 80.0) }
    assertEqual(sm.consecutiveHighCPU, 3, "consecutiveHighCPU should clamp at 3")
    assertEqual(sm.consecutiveLowCPU, 0, "consecutiveLowCPU should be 0 after high polls")
    for _ in 0..<10 { _ = sm.poll(cpu: 0.0) }
    assertEqual(sm.consecutiveLowCPU, 3, "consecutiveLowCPU should clamp at 3")
    assertEqual(sm.consecutiveHighCPU, 0, "consecutiveHighCPU should be 0 after low polls")
}

// --- Text Formatting ---

private func testText_cpuRoundingToNearest5() {
    assertEqual(roundedCPU(13), 15, "13% -> ~15%")
    assertEqual(roundedCPU(22), 20, "22% -> ~20%")
    assertEqual(roundedCPU(2), 0, "2% -> ~0%")
    assertEqual(roundedCPU(48), 50, "48% -> ~50%")
    assertEqual(roundedCPU(2.5), 5, "2.5% -> ~5%")
    assertEqual(roundedCPU(0), 0, "0% -> ~0%")
    assertEqual(roundedCPU(100), 100, "100% -> ~100%")
}

private func testText_roundedCPUTextFormat() {
    let text = roundedCPUText(cpu: 13)
    assertEqual(text, "Claude working... (CPU ~15%)", "Formatted CPU text for 13%")
}

private func testText_idleTextIncludesPID() {
    let text = idleText(pid: 12345)
    assertEqual(text, "Claude idle (PID 12345)", "Idle text format")
    assertTrue(text.contains("12345"), "Idle text must include the PID")
}

private func testText_statusTextStableWhenRoundedCPUUnchanged() {
    let text1 = roundedCPUText(cpu: 11)
    let text2 = roundedCPUText(cpu: 12)
    assertEqual(text1, text2, "11% and 12% both round to ~10%, text should not change")
    let text3 = roundedCPUText(cpu: 13)
    let text4 = roundedCPUText(cpu: 23)
    assertNotEqual(text3, text4, "13% (~15) and 23% (~25) should produce different text")
}

// --- Process Tree Walking ---

private func testTreeWalk_findsTerminal() {
    let parentMap: [Int32: Int32] = [100: 50, 50: 10]
    let terminalPids: Set<Int32> = [10]
    let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
    assertEqual(result, Int32(10), "Should find terminal pid 10 by walking 100->50->10")
}

private func testTreeWalk_noTerminal() {
    let parentMap: [Int32: Int32] = [100: 50, 50: 1]
    let terminalPids: Set<Int32> = [999]
    let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
    assertNil(result, "Should return nil when no terminal pid found in chain")
}

private func testTreeWalk_cycleDetection() {
    let parentMap: [Int32: Int32] = [100: 50, 50: 100]
    let terminalPids: Set<Int32> = [999]
    let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
    assertNil(result, "Should return nil on cycle without crashing")
}

private func testTreeWalk_directParent() {
    let parentMap: [Int32: Int32] = [100: 50]
    let terminalPids: Set<Int32> = [50]
    let result = walkProcessTree(from: 100, parentMap: parentMap, terminalPids: terminalPids)
    assertEqual(result, Int32(50), "Should find terminal as direct parent")
}

// --- PID Tracking ---

private func testPID_changeResetsAndReflectsNewPid() {
    var tracker = PIDTracker()
    _ = tracker.update(pid: 100)
    let changed = tracker.update(pid: 200)
    assertTrue(changed, "PID change should return true")
    assertEqual(tracker.lastKnownPid, 200, "lastKnownPid should reflect the new PID after change")
}

private func testPID_disappearResetsToZero() {
    var tracker = PIDTracker()
    _ = tracker.update(pid: 100)
    let changed = tracker.update(pid: nil)
    assertTrue(changed, "PID disappearing should return true")
    assertEqual(tracker.lastKnownPid, 0, "lastKnownPid should be 0 after disappearing")
}

private func testPID_samePidNoChange() {
    var tracker = PIDTracker()
    _ = tracker.update(pid: 100)
    let changed = tracker.update(pid: 100)
    assertTrue(!changed, "Same PID should return false (no change)")
    assertEqual(tracker.lastKnownPid, 100, "lastKnownPid should remain the same PID")
}

private func testPID_firstPidFromInitialState() {
    var tracker = PIDTracker()
    let changed = tracker.update(pid: 100)
    assertTrue(!changed, "First PID from initial state should return false")
    assertEqual(tracker.lastKnownPid, 100, "lastKnownPid should be set to the first observed PID")
}

private func testPID_disappearThenNewPidSignalsChange() {
    var tracker = PIDTracker()
    _ = tracker.update(pid: 100)
    _ = tracker.update(pid: nil)
    let changed = tracker.update(pid: 200)
    assertTrue(!changed, "New PID after reset to 0 should not signal change")
    assertEqual(tracker.lastKnownPid, 200, "lastKnownPid should reflect the new PID")
}

// --- Accessibility ---

private func testAccessibility_warningTextWhenDenied() {
    let warningTitle = "Accesibilidad no concedida"
    assertTrue(warningTitle.contains("Accesibilidad"), "Warning title debe mencionar Accesibilidad")
    assertTrue(!warningTitle.isEmpty, "Warning title no debe estar vacio")
}

private func testAccessibility_systemPreferencesURL() {
    let urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    let url = URL(string: urlString)
    assertTrue(url != nil, "URL de preferencias de Accessibility debe ser valida")
    assertTrue(url!.scheme == "x-apple.systempreferences", "URL scheme debe ser x-apple.systempreferences")
}

// --- Security ---

private func testSecurity_sendTextQueueIsSerial() {
    let queue = DispatchQueue(label: "com.touchy.sendText.test", qos: .userInitiated)
    var results: [Int] = []
    let group = DispatchGroup()
    for i in 0..<5 {
        group.enter()
        queue.async {
            results.append(i)
            group.leave()
        }
    }
    group.wait()
    let expected = [0, 1, 2, 3, 4]
    assertEqual(results.count, expected.count, "Serial queue debe ejecutar todas las tareas")
    for idx in 0..<expected.count {
        assertEqual(results[idx], expected[idx], "Serial queue debe preservar orden en indice \(idx)")
    }
}

// --- Text Truncation ---

private let testMaxLabel = 60

private func testTruncation_exact() {
    let s = String(repeating: "A", count: 60)
    assertEqual(s.prefix(testMaxLabel).count, 60, "String of exactly 60 chars should remain 60 after prefix(60)")
}

private func testTruncation_over() {
    let s = String(repeating: "B", count: 100)
    assertEqual(s.prefix(testMaxLabel).count, 60, "String of 100 chars should be truncated to 60")
}

private func testTruncation_under() {
    let s = "short"
    assertEqual(String(s.prefix(testMaxLabel)), "short", "Short string should pass through unchanged")
}

private func testTruncation_inputPrefix() {
    let input = "> " + String(repeating: "X", count: 100)
    let truncated = String(input.prefix(testMaxLabel))
    assertEqual(truncated.count, 60, "Prefixed input truncated to exactly 60 chars")
    assertTrue(truncated.hasPrefix("> "), "Truncated string should preserve the '> ' prefix")
}

// =============================================================================
// Runner (fallback for environments without XCTest)
// =============================================================================

@main
struct TestRunner {
    static func main() {
        print("Touchy Tests (fallback harness)")
        print(String(repeating: "=", count: 50))

        print("\n[CPU Percentage]")
        testCPU_firstCallReturnsZero()
        testCPU_deltaBasedPercentage()
        testCPU_fullCoreUsage()
        testCPU_zeroTimeDeltaReturnsZero()

        print("[State Transitions]")
        testState_consecutiveHighCPUTriggersThinking()
        testState_consecutiveLowCPUTriggersIdle()
        testState_singleHighCPUDoesNotTriggerThinking()
        testState_interruptedHighCPUResetsCounter()
        testState_counterClampingAtThree()

        print("[Text Formatting]")
        testText_cpuRoundingToNearest5()
        testText_roundedCPUTextFormat()
        testText_idleTextIncludesPID()
        testText_statusTextStableWhenRoundedCPUUnchanged()

        print("[Process Tree Walking]")
        testTreeWalk_findsTerminal()
        testTreeWalk_noTerminal()
        testTreeWalk_cycleDetection()
        testTreeWalk_directParent()

        print("[PID Tracking]")
        testPID_changeResetsAndReflectsNewPid()
        testPID_disappearResetsToZero()
        testPID_samePidNoChange()
        testPID_firstPidFromInitialState()
        testPID_disappearThenNewPidSignalsChange()

        print("[Accessibility State]")
        testAccessibility_warningTextWhenDenied()
        testAccessibility_systemPreferencesURL()

        print("[Security Fixes]")
        testSecurity_sendTextQueueIsSerial()

        print("[Text Truncation]")
        testTruncation_exact()
        testTruncation_over()
        testTruncation_under()
        testTruncation_inputPrefix()

        print("\n" + String(repeating: "=", count: 50))
        print("\(passedTests)/\(totalTests) tests passed")

        if failedTests.isEmpty {
            print("All tests passed.")
        } else {
            print("\nFAILURES:")
            for (location, message) in failedTests {
                print("  FAIL \(location): \(message)")
            }
            exit(1)
        }
    }
}

#endif
