import XCTest
@testable import QuotaCore

final class AccountUsageTests: XCTestCase {
    func testClaudeAccountUsesPrecisePercentageAndAllowsUnusedWindowWithoutReset() throws {
        let data = Data(#"{"five_hour":{"utilization":0,"resets_at":null},"seven_day":{"utilization":10,"utilization_precise":9.9,"resets_at":"2026-12-14T22:59:59.899632+00:00"}}"#.utf8)
        let windows = try QuotaParser.claudeAccount(data)
        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows.first?.remainingPercent, 100)
        XCTAssertNil(windows.first?.resetsAt)
        XCTAssertEqual(windows.last?.remainingPercent ?? -1, 90.1, accuracy: 0.001)
        XCTAssertNotNil(windows.last?.resetsAt)
    }
}
