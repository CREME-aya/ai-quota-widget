import XCTest
@testable import QuotaCore

final class ClaudeAuthenticationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testValidCredentialDoesNotStartCLI() async throws {
        let state = AuthFixture(credential: .init(accessToken: "valid", expiresAt: now.addingTimeInterval(3600)))
        let auth = makeAuth(state)
        let token = try await auth.token()
        XCTAssertEqual(token, "valid")
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 0)
    }

    func testNearExpiryIsRenewedAndReloaded() async throws {
        let state = AuthFixture(credential: .init(accessToken: "old", expiresAt: now.addingTimeInterval(120)))
        let auth = makeAuth(state)
        let token = try await auth.token()
        XCTAssertEqual(token, "renewed")
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 1)
    }

    func testConcurrentRequestsShareOneRenewal() async throws {
        let state = AuthFixture(credential: .init(accessToken: "old", expiresAt: now.addingTimeInterval(-1)))
        let auth = makeAuth(state)
        async let first = auth.token()
        async let second = auth.token()
        let tokens = try await [first, second]
        XCTAssertEqual(tokens, ["renewed", "renewed"])
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 1)
    }

    func testRejectedTokenRenewsEvenBeforeExpiry() async throws {
        let state = AuthFixture(credential: .init(accessToken: "rejected", expiresAt: now.addingTimeInterval(3600)))
        let token = try await makeAuth(state).token(rejecting: "rejected")
        XCTAssertEqual(token, "renewed")
    }

    func testExternalRenewalAvoidsStartingCLIOn401() async throws {
        let state = AuthFixture(credential: .init(accessToken: "external", expiresAt: now.addingTimeInterval(3600)))
        let token = try await makeAuth(state).token(rejecting: "previous")
        XCTAssertEqual(token, "external")
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 0)
    }

    func testFailureBacksOffAndExternalChangeRecoversImmediately() async throws {
        let state = AuthFixture(credential: .init(accessToken: "old", expiresAt: now.addingTimeInterval(-1)), fails: true)
        let auth = makeAuth(state)
        do { _ = try await auth.token(); XCTFail("Expected renewal failure") } catch { XCTAssertTrue(error is QuotaError) }
        do { _ = try await auth.token(); XCTFail("Expected cooldown") } catch { XCTAssertTrue(error is QuotaError) }
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 1)
        await state.setCredential(.init(accessToken: "external", expiresAt: now.addingTimeInterval(3600)))
        let recovered = try await auth.token()
        XCTAssertEqual(recovered, "external")
    }

    func testUnchangedRejectedCredentialCannotBeRetriedIndefinitely() async throws {
        let state = AuthFixture(credential: .init(accessToken: "rejected", expiresAt: now.addingTimeInterval(3600)), changes: false)
        let auth = makeAuth(state)
        for _ in 0..<2 {
            do { _ = try await auth.token(rejecting: "rejected"); XCTFail("Expected rejection") } catch { XCTAssertTrue(error is QuotaError) }
        }
        let attempts = await state.attempts
        XCTAssertEqual(attempts, 1)
    }

    func testExternalUpdateDuringFailedRenewalIsAccepted() async throws {
        let state = AuthFixture(credential: .init(accessToken: "old", expiresAt: now.addingTimeInterval(-1)), fails: true, externalOnFailure: true)
        let token = try await makeAuth(state).token()
        XCTAssertEqual(token, "external")
    }

    func testCredentialParsingRejectsHeaderInjectionAndConvertsMilliseconds() throws {
        let valid = try ClaudeCredential(data: Data(#"{"claudeAiOauth":{"accessToken":"fixture","expiresAt":1800000000000}}"#.utf8))
        XCTAssertEqual(valid.expiresAt, now)
        XCTAssertThrowsError(try ClaudeCredential(data: Data(#"{"claudeAiOauth":{"accessToken":"bad\rvalue"}}"#.utf8)))
    }

    private func makeAuth(_ state: AuthFixture) -> ClaudeAuthentication {
        let date = now
        return ClaudeAuthentication(load: { await state.credential }, renew: { try await state.renew(at: date) }, now: { date })
    }
}

private actor AuthFixture {
    var credential: ClaudeCredential
    var attempts = 0
    let fails: Bool
    let changes: Bool
    let externalOnFailure: Bool
    init(credential: ClaudeCredential, fails: Bool = false, changes: Bool = true, externalOnFailure: Bool = false) {
        self.credential = credential; self.fails = fails; self.changes = changes; self.externalOnFailure = externalOnFailure
    }
    func setCredential(_ credential: ClaudeCredential) { self.credential = credential }
    func renew(at now: Date) async throws {
        attempts += 1
        try await Task.sleep(nanoseconds: 20_000_000)
        if fails {
            if externalOnFailure { credential = .init(accessToken: "external", expiresAt: now.addingTimeInterval(3600)) }
            throw QuotaError.message("fixture renewal failure")
        }
        if changes { credential = .init(accessToken: "renewed", expiresAt: now.addingTimeInterval(3600)) }
    }
}
