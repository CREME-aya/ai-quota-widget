import XCTest
@testable import QuotaCore

final class QuotaParserTests: XCTestCase {
    func data(_ text: String) -> Data { Data(text.utf8) }

    func testAgyZeroIsARealExhaustedQuota() throws {
        let result = try QuotaParser.agy(data(#"{"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","window":"5h","remaining_fraction":0,"reset_time":"2026-12-08T10:00:00Z"}]}]}}}"#))
        XCTAssertEqual(result.first?.remainingPercent, 0)
        XCTAssertEqual(result.first?.label, "5時間")
        XCTAssertNotNil(result.first?.resetsAt)
    }

    func testAgyIgnoresThirdPartyContractAndEpochReset() throws {
        let result = try QuotaParser.agy(data(#"{"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.25,"reset_time":"1970-01-01T00:00:00Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-5h","window":"5h","remaining_fraction":0.99}]}]}}}"#))
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.remainingPercent, 25)
        XCTAssertNil(result.first?.resetsAt)
    }

    func testAgyRejectsMissingAndOutOfRangeFractions() throws {
        let result = try QuotaParser.agy(data(#"{"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"a","window":"5h"},{"id":"b","window":"weekly","remaining_fraction":1.5},{"id":"c","window":"5h","remaining_fraction":-0.1},{"id":"d","remaining_fraction":true}]}]}}}"#))
        XCTAssertTrue(result.isEmpty)
    }

    func testClaudeOnePercentUsedMeansNinetyNineRemaining() throws {
        let result = try QuotaParser.claude(data(#"{"rate_limits":{"five_hour":{"used_percentage":1,"resets_at":1800000000},"seven_day":{"used_percentage":100}}}"#))
        XCTAssertEqual(result.map(\.remainingPercent), [99, 0])
        XCTAssertNotNil(result.first?.resetsAt)
    }

    func testClaudeMissingRateLimitsDoesNotInventQuota() throws {
        XCTAssertTrue(try QuotaParser.claude(data(#"{"cost":{"total_cost_usd":1}}"#)).isEmpty)
        XCTAssertTrue(try QuotaParser.claude(data(#"{"rate_limits":{"five_hour":null}}"#)).isEmpty)
    }

    func testCodexParsesPrimaryAndSecondaryWithoutTreatingPercentAsFraction() throws {
        let result = try QuotaParser.codex(data(#"{"rateLimits":{"limitId":"codex","primary":{"usedPercent":1,"windowDurationMins":300,"resetsAt":1800000000},"secondary":{"usedPercent":75,"windowDurationMins":10080}}}"#))
        XCTAssertEqual(result.map(\.remainingPercent), [99, 25])
        XCTAssertEqual(result.map(\.label), ["5時間", "週間"])
    }

    func testCodexSelectsCodexBucketAndDeduplicatesLegacyView() throws {
        let result = try QuotaParser.codex(data(#"{"rateLimits":{"limitId":"codex","primary":{"usedPercent":10,"windowDurationMins":300}},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":10,"windowDurationMins":300}},"code_review":{"limitId":"code_review","primary":{"usedPercent":90,"windowDurationMins":10080}}}}"#))
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.remainingPercent, 90)
    }

    func testMalformedJSONThrowsRatherThanBecomingFullQuota() {
        XCTAssertThrowsError(try QuotaParser.agy(data("not json")))
    }
}
