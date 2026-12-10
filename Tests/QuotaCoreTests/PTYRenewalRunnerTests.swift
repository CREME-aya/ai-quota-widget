import XCTest
import Darwin
@testable import QuotaCore

final class PTYRenewalRunnerTests: XCTestCase {
    func testDrainsTerminalAndStopsOwnedProcessAfterCredentialBecomesReady() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let ready = directory.appendingPathComponent("ready")
        let pidFile = directory.appendingPathComponent("pid")
        try PTYRenewalRunner.run(executable: "/bin/sh", arguments: ["-c", "echo $$ > \"$2\"; /bin/dd if=/dev/zero bs=8192 count=32 2>\"$2.err\"; /usr/bin/touch \"$1\"; sleep 20", "fixture", ready.path, pidFile.path], timeout: 12) {
            FileManager.default.fileExists(atPath: ready.path)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: ready.path))
        let pid = try XCTUnwrap(Int32(String(contentsOf: pidFile).trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(kill(pid, 0), -1)
        XCTAssertEqual(errno, ESRCH)
    }

    func testTransientCredentialReadFailureDoesNotAbortRenewal() throws {
        var checks = 0
        try PTYRenewalRunner.run(executable: "/bin/sleep", arguments: ["5"], timeout: 2) {
            checks += 1
            if checks == 1 { throw QuotaError.message("temporary read failure") }
            return true
        }
        XCTAssertGreaterThanOrEqual(checks, 2)
    }

    func testTimeoutStopsProcessInsteadOfHanging() {
        let started = Date()
        XCTAssertThrowsError(try PTYRenewalRunner.run(executable: "/bin/sleep", arguments: ["20"], timeout: 0.2, isReady: { false }))
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    func testExitingWithoutRenewalIsFailure() {
        XCTAssertThrowsError(try PTYRenewalRunner.run(executable: "/usr/bin/true", arguments: [], timeout: 2, isReady: { false }))
    }
}
