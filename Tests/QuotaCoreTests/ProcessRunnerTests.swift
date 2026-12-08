import XCTest
@testable import QuotaCore

final class ProcessRunnerTests: XCTestCase {
    func testPreservesArgumentsWithoutShellExpansion() throws {
        let output = try ProcessRunner.run(executable: "/usr/bin/printf", arguments: ["%s", "$(false); hello"])
        XCTAssertEqual(String(data: output.stdout, encoding: .utf8), "$(false); hello")
        XCTAssertEqual(output.status, 0)
    }

    func testReportsFailureInsteadOfParsingItAsQuota() {
        XCTAssertThrowsError(try ProcessRunner.run(executable: "/usr/bin/false", arguments: []))
    }

    func testStopsCommandAtDeadline() {
        let start = Date()
        XCTAssertThrowsError(try ProcessRunner.run(executable: "/bin/sleep", arguments: ["20"], timeout: 0.15))
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testStopsJSONRPCServerOnceRequestedResponseArrives() throws {
        let output = try ProcessRunner.run(executable: "/bin/cat", arguments: [], input: Data("{\"id\":2,\"result\":{}}\n".utf8), timeout: 1, responseID: 2)
        XCTAssertTrue(String(data: output.stdout, encoding: .utf8)!.contains("result"))
    }

    func testTimeoutDoesNotWaitForDescendantHoldingOutputPipe() {
        let command = "/bin/sh -c 'trap \"\" TERM; /bin/sleep 4' & wait"
        let start = Date()
        XCTAssertThrowsError(try ProcessRunner.run(executable: "/bin/sh", arguments: ["-c", command], timeout: 0.3))
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
