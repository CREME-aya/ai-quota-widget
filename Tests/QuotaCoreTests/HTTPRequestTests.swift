import XCTest
@testable import QuotaCore

final class HTTPRequestTests: XCTestCase {
    func testWaitsForWholeBodyThenExtractsOnlyBody() throws {
        let header = "POST /claude HTTP/1.1\r\nContent-Type: application/json\r\nContent-Length: 2\r\nX-AIQuota-Client: claude-status\r\n\r\n"
        XCTAssertNil(try LocalHTTPRequest.parse(Data((header + "{").utf8)))
        let parsed = try LocalHTTPRequest.parse(Data((header + "{}").utf8))
        XCTAssertEqual(parsed?.body, Data("{}".utf8))
    }
    func testBrowserCannotPostUsage() {
        let request = "POST /claude HTTP/1.1\r\nOrigin: http://example.test\r\nContent-Type: application/json\r\nContent-Length: 2\r\nX-AIQuota-Client: claude-status\r\n\r\n{}"
        XCTAssertThrowsError(try LocalHTTPRequest.parse(Data(request.utf8)))
    }
    func testOversizedAndAmbiguousRequestsAreRejected() {
        XCTAssertThrowsError(try LocalHTTPRequest.parse(Data(repeating: 65, count: 65537)))
        let request = "POST /claude HTTP/1.1\r\nContent-Length: 2\r\nContent-Length: 0\r\n\r\n{}"
        XCTAssertThrowsError(try LocalHTTPRequest.parse(Data(request.utf8)))
    }
    func testSnapshotGETDoesNotRequireBody() throws {
        let parsed = try LocalHTTPRequest.parse(Data("GET /snapshot HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8))
        XCTAssertEqual(parsed?.path, "/snapshot")
    }
}
