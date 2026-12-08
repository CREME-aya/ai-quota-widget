import XCTest
@testable import QuotaCore

final class MonitoringQuotaTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-08T18:00:00Z")!
    func fixture(_ series: String) -> Data { Data("{\"timeSeries\":[\(series)]}".utf8) }
    let limit = #"{"metric":{"labels":{"model":"gemini-test","limit_name":"GenerateRequestsPerDayPerProjectPerModel-FreeTier"}},"resource":{"labels":{"project_id":"sample-project","location":"global"}},"points":[{"value":{"int64Value":"20"}}]}"#
    let usage = #"{"metric":{"labels":{"model":"gemini-test","limit_name":"GenerateRequestsPerDayPerProjectPerModel-FreeTier","method":"GenerateContent"}},"resource":{"labels":{"project_id":"sample-project","location":"global"}},"points":[{"interval":{"startTime":"2026-12-08T09:00:00Z","endTime":"2026-12-08T09:01:00Z"},"value":{"int64Value":"3"}},{"interval":{"startTime":"2026-12-08T09:01:00Z","endTime":"2026-12-08T09:02:00Z"},"value":{"int64Value":"2"}}]}"#

    func testDailyRemainingUsesMatchingModelWindowAndResource() throws {
        let windows = try MonitoringQuota.daily(usage: fixture(usage), limits: fixture(limit), model: "gemini-test", now: now)
        XCTAssertEqual(windows.first?.used, 5)
        XCTAssertEqual(windows.first?.limit, 20)
        XCTAssertEqual(windows.first?.remainingPercent, 75)
        XCTAssertEqual(windows.first?.resetsAt, ISO8601DateFormatter().date(from: "2026-12-09T08:00:00Z"))
    }

    func testMissingUsageIsUnknownRatherThanUnused() throws {
        XCTAssertTrue(try MonitoringQuota.daily(usage: fixture(""), limits: fixture(limit), model: "gemini-test", now: now).isEmpty)
    }

    func testDifferentModelAndMinuteWindowAreNotCombined() throws {
        XCTAssertTrue(try MonitoringQuota.daily(usage: fixture(usage), limits: fixture(limit), model: "gemini-other", now: now).isEmpty)
        let minute = limit.replacingOccurrences(of: "PerDay", with: "PerMinute")
        XCTAssertTrue(try MonitoringQuota.daily(usage: fixture(usage), limits: fixture(minute), model: "gemini-test", now: now).isEmpty)
    }

    func testDifferentResourceCannotSupplyLimit() throws {
        let other = limit.replacingOccurrences(of: "sample-project", with: "other-project")
        XCTAssertTrue(try MonitoringQuota.daily(usage: fixture(usage), limits: fixture(other), model: "gemini-test", now: now).isEmpty)
    }

    func testDayBoundaryCrossingDeltaIsNotSilentlyDiscarded() throws {
        let crossing = usage.replacingOccurrences(of: "2026-12-08T09:00:00Z", with: "2026-12-08T07:59:00Z")
            .replacingOccurrences(of: "2026-12-08T09:01:00Z", with: "2026-12-08T08:01:00Z")
        XCTAssertTrue(try MonitoringQuota.daily(usage: fixture(crossing), limits: fixture(limit), model: "gemini-test", now: now).isEmpty)
    }
    func testEmptyModelAutomaticallyDiscoversMatchingModelQuotas() throws {
        let windows = try MonitoringQuota.daily(usage: fixture(usage), limits: fixture(limit), model: "", now: now)
        XCTAssertEqual(windows.count, 1)
        XCTAssertEqual(windows.first?.remainingPercent, 75)
        XCTAssertTrue(windows.first?.label.contains("gemini-test") == true)
    }
    func testProjectCanBeRegisteredWithoutKnowingModelID() {
        XCTAssertTrue(APIProject(projectID: "sample-project", model: "", name: "My API").canRegister)
        XCTAssertFalse(APIProject(projectID: "../bad", model: "", name: "My API").canRegister)
    }
}
