import XCTest
@testable import QuotaCore

final class ClaudeUsageClientTests: XCTestCase {
    func test401RenewsAndRetriesUsageOnce() async throws {
        let fixture = UsageFixture(statuses: [401, 200])
        let client = makeClient(fixture)
        let windows = try await client.fetch()
        XCTAssertEqual(windows.first?.remainingPercent, 75)
        let headers = await fixture.headers
        XCTAssertEqual(headers, ["Bearer old", "Bearer renewed"])
    }

    func testSecond401StopsAndBacksOffFollowingFetch() async {
        let fixture = UsageFixture(statuses: [401, 401, 200])
        let client = makeClient(fixture)
        for _ in 0..<2 {
            do { _ = try await client.fetch(); XCTFail("Expected authentication failure") }
            catch { XCTAssertTrue(error is QuotaError) }
        }
        let headers = await fixture.headers
        let renewals = await fixture.renewals
        XCTAssertEqual(headers.count, 2)
        XCTAssertEqual(renewals, 1)
    }

    func test403DoesNotRenewOrRetry() async {
        let fixture = UsageFixture(statuses: [403])
        do { _ = try await makeClient(fixture).fetch(); XCTFail("Expected HTTP failure") }
        catch { XCTAssertTrue(error.localizedDescription.contains("403")) }
        let renewals = await fixture.renewals
        let headers = await fixture.headers
        XCTAssertEqual(renewals, 0)
        XCTAssertEqual(headers.count, 1)
    }

    private func makeClient(_ fixture: UsageFixture) -> ClaudeUsageClient {
        let auth = ClaudeAuthentication(load: { await fixture.credential }, renew: { await fixture.renew() })
        return ClaudeUsageClient(authentication: auth, request: { await fixture.respond($0) })
    }
}

private actor UsageFixture {
    var credential = ClaudeCredential(accessToken: "old", expiresAt: Date().addingTimeInterval(3600))
    var headers: [String] = []
    var renewals = 0
    private var statuses: [Int]
    init(statuses: [Int]) { self.statuses = statuses }
    func renew() {
        renewals += 1
        credential = .init(accessToken: "renewed", expiresAt: Date().addingTimeInterval(3600))
    }
    func respond(_ request: URLRequest) -> (Data, HTTPURLResponse) {
        headers.append(request.value(forHTTPHeaderField: "Authorization") ?? "")
        let status = statuses.isEmpty ? 500 : statuses.removeFirst()
        return (Data(#"{"five_hour":{"utilization":25,"resets_at":null}}"#.utf8),
                HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}
