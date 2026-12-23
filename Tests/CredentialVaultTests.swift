import Foundation
import XCTest
@testable import Casita

final class CredentialVaultTests: XCTestCase {
    func testRoundTripReplacementAndRemoval() throws {
        let vault = CredentialVault(service: "com.casita.tests." + UUID().uuidString)
        defer { try? vault.remove() }
        XCTAssertNil(try vault.load())
        try vault.save(GatewayCredentials(address: "https://example.invalid", token: "fake-test-token"))
        XCTAssertEqual(try vault.load()?.address, "https://example.invalid")
        XCTAssertEqual(try vault.load()?.token, "fake-test-token")
        try vault.save(GatewayCredentials(address: "https://other.invalid", token: "replacement"))
        let replaced = try XCTUnwrap(vault.load())
        XCTAssertEqual(replaced.address, "https://other.invalid")
        XCTAssertEqual(replaced.token, "replacement")
        try vault.remove()
        XCTAssertNil(try vault.load())
        try vault.remove()
    }

    func testDifferentServicesDoNotShareCredentials() throws {
        let first = CredentialVault(service: "com.casita.tests." + UUID().uuidString)
        let second = CredentialVault(service: "com.casita.tests." + UUID().uuidString)
        defer { try? first.remove(); try? second.remove() }
        try first.save(GatewayCredentials(address: "https://example.invalid", token: "first"))
        XCTAssertNil(try second.load())
    }
}
