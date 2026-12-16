import CryptoKit
import History
import XCTest
@testable import App

final class VaultMigrationTests: XCTestCase {
    func testEncryptedArchiveStaysPairedWithItsKey() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let key = SymmetricKey(size: .bits256)
        let current = BundleMigration.current
        let previous = BundleMigration.previous
        let fresh = try Vault(root: root, bundle: current) { service, canCreate in
            XCTAssertEqual(service, current)
            XCTAssertTrue(canCreate)
            return key
        }
        let legacy = try Vault(root: root, bundle: previous) { _, _ in key }
        var history = History()
        history.insert(Clip(.text, "Synthetic test", source: "Fixture"))
        let encrypted = try history.sealed(key: key)
        try encrypted.write(to: legacy.location)
        let upgraded = try Vault(root: root, bundle: current) { service, canCreate in
            XCTAssertEqual(service, previous)
            XCTAssertFalse(canCreate)
            return key
        }
        XCTAssertEqual(upgraded.location, legacy.location)
        XCTAssertEqual(try upgraded.load().items.first?.id, history.items.first?.id)
        XCTAssertThrowsError(try Vault(root: root, bundle: current) { _, _ in
            throw CocoaError(.fileReadNoPermission)
        })
        XCTAssertThrowsError(try Vault(root: root, bundle: current) { _, _ in SymmetricKey(size: .bits256) }.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath: fresh.location.path))
        try encrypted.write(to: fresh.location)
        XCTAssertThrowsError(try Vault(root: root, bundle: current) { _, _ in
            XCTFail("Ambiguous archives must stop before Keychain access")
            return key
        })
        XCTAssertEqual(try Data(contentsOf: legacy.location), encrypted)
        XCTAssertEqual(try Data(contentsOf: fresh.location), encrypted)
    }
}
