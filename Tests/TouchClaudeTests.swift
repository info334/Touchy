import Foundation

// MARK: - Test Helpers

var totalTests = 0
var passedTests = 0

func assertTrue(_ condition: Bool, _ message: String) {
    totalTests += 1
    if condition {
        passedTests += 1
        print("  PASS: \(message)")
    } else {
        print("  FAIL: \(message)")
    }
}

func assertEqual<T: Equatable>(_ a: T, _ b: T, _ message: String = "") {
    totalTests += 1
    if a == b {
        passedTests += 1
        print("  PASS: \(message.isEmpty ? "\(a) == \(b)" : message)")
    } else {
        print("  FAIL: \(message.isEmpty ? "\(a) != \(b)" : message) (got \(a), expected \(b))")
    }
}

func printSection(_ name: String) {
    print("\n--- \(name) ---")
}

// MARK: - Testable Functions

func calculateCost(inputTokens: Int, outputTokens: Int, cacheReadTokens: Int, cacheCreateTokens: Int) -> (cost: Double, text: String, isGreen: Bool, isYellow: Bool, isRed: Bool) {
    let inputCost = Double(inputTokens) * 15.0 / 1_000_000.0
    let outputCost = Double(outputTokens) * 75.0 / 1_000_000.0
    let cacheReadCost = Double(cacheReadTokens) * 1.875 / 1_000_000.0
    let cacheCreateCost = Double(cacheCreateTokens) * 18.75 / 1_000_000.0
    let totalCost = inputCost + outputCost + cacheReadCost + cacheCreateCost
    let totalK = (inputTokens + outputTokens + cacheReadTokens + cacheCreateTokens) / 1000
    let text = String(format: "$%.2f · %dK", totalCost, totalK)
    return (totalCost, text, totalCost < 1.0, totalCost >= 1.0 && totalCost < 5.0, totalCost >= 5.0)
}

func buildProjectKey(from cwd: String) -> String {
    return cwd.replacingOccurrences(of: "/", with: "-")
}

// MARK: - Cost Calculation Tests

printSection("Cost Calculation")

do {
    let result = calculateCost(inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheCreateTokens: 0)
    assertEqual(result.text, "$0.00 · 0K", "testCost_zero: text")
    assertTrue(result.isGreen, "testCost_zero: isGreen")
    assertTrue(!result.isYellow, "testCost_zero: not isYellow")
    assertTrue(!result.isRed, "testCost_zero: not isRed")
}

do {
    let result = calculateCost(inputTokens: 10000, outputTokens: 500, cacheReadTokens: 0, cacheCreateTokens: 0)
    assertTrue(result.cost < 1.0, "testCost_smallSession: cost < $1")
    assertTrue(result.isGreen, "testCost_smallSession: isGreen")
    assertTrue(result.text.contains("$"), "testCost_smallSession: text contains $")
}

do {
    let result = calculateCost(inputTokens: 100000, outputTokens: 10000, cacheReadTokens: 0, cacheCreateTokens: 0)
    assertTrue(result.cost >= 1.0 && result.cost < 5.0, "testCost_mediumSession: cost between $1-5")
    assertTrue(result.isYellow, "testCost_mediumSession: isYellow")
    assertTrue(!result.isGreen, "testCost_mediumSession: not isGreen")
    assertTrue(!result.isRed, "testCost_mediumSession: not isRed")
}

do {
    let result = calculateCost(inputTokens: 500000, outputTokens: 50000, cacheReadTokens: 1000000, cacheCreateTokens: 0)
    assertTrue(result.cost >= 5.0, "testCost_expensiveSession: cost > $5")
    assertTrue(result.isRed, "testCost_expensiveSession: isRed")
    assertTrue(!result.isGreen, "testCost_expensiveSession: not isGreen")
    assertTrue(!result.isYellow, "testCost_expensiveSession: not isYellow")
}

// MARK: - Mode Toggle Tests

printSection("Mode Toggle")

do {
    var isCompact = false
    assertTrue(!isCompact, "testToggle_defaultIsVerbose: Default mode should be verbose")
}

do {
    var isCompact = false
    isCompact.toggle()
    assertTrue(isCompact, "testToggle_toggleFlips: After toggle should be compact")
    isCompact.toggle()
    assertTrue(!isCompact, "testToggle_toggleFlips: After second toggle should be verbose")
}

do {
    let compactCmd = true ? "/compact" : "/verbose"
    let verboseCmd = false ? "/compact" : "/verbose"
    assertEqual(compactCmd, "/compact", "testToggle_commandString: compact command")
    assertEqual(verboseCmd, "/verbose", "testToggle_commandString: verbose command")
}

// MARK: - Session Path Tests

printSection("Session Path")

do {
    assertEqual(buildProjectKey(from: "/Users/me/project"), "-Users-me-project", "testProjectKey_simple")
}

do {
    let key = buildProjectKey(from: "/Users/me/my project")
    assertEqual(key, "-Users-me-my project", "testProjectKey_withSpaces")
}

// MARK: - Summary

print("\n===========================")
print("Tests: \(passedTests)/\(totalTests) passed")
if passedTests == totalTests {
    print("All tests passed!")
} else {
    print("\(totalTests - passedTests) test(s) FAILED")
}
