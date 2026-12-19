import CryptoKit
import History
import XCTest
@testable import ClipboardModule

final class VaultMigrationTests: XCTestCase {
    func testStandaloneIgnoresUnrelatedArchives() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let other = root.appendingPathComponent("test.unrelated")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let archive = other.appendingPathComponent("history.bin")
        let original = try History().sealed(key: SymmetricKey(size: .bits256))
        try original.write(to: archive)
        let fresh = try Vault(root: root, bundle: BundleMigration.current) { service, canCreate in
            XCTAssertEqual(service, "com.thezensuite.ClipboardZen")
            XCTAssertTrue(canCreate)
            return SymmetricKey(size: .bits256)
        }
        XCTAssertEqual(fresh.location, root.appendingPathComponent("com.thezensuite.ClipboardZen/history.bin"))
        XCTAssertTrue(try fresh.load().items.isEmpty)
        XCTAssertEqual(try Data(contentsOf: archive), original)
    }

    func testEmbeddedHistoryUsesItsOwnKeyAndArchive() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let key = SymmetricKey(size: .bits256)
        let standalone = try Vault(root: root, bundle: BundleMigration.previous) { _, _ in key }
        var history = History()
        history.insert(Clip(.text, "Standalone", source: "Fixture"))
        let original = try history.sealed(key: key)
        try original.write(to: standalone.location)
        let storageID = "test.suite.modules." + BundleMigration.current
        let embeddedKey = SymmetricKey(size: .bits256)
        let embedded = try Vault(root: root, bundle: storageID) { service, canCreate in
            XCTAssertEqual(service, storageID)
            XCTAssertTrue(canCreate)
            return embeddedKey
        }
        XCTAssertNotEqual(embedded.location, standalone.location)
        XCTAssertTrue(try embedded.load().items.isEmpty)
        var other = History()
        other.insert(Clip(.text, "Embedded", source: "Fixture"))
        embedded.save(other) { XCTFail("Fixture write failed") }
        embedded.flush()
        XCTAssertEqual(try embedded.load().items.first?.id, other.items.first?.id)
        XCTAssertThrowsError(try History.open(Data(contentsOf: embedded.location), key: key))
        XCTAssertEqual(try Data(contentsOf: standalone.location), original)
    }

    func testStoppedSessionCannotChangeCapturePreference() throws {
        let name = "test.suite." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = Model(defaults: defaults, storageID: name)
        XCTAssertFalse(model.capture)
        model.history.insert(Clip(.text, "Synthetic", source: "Fixture"))
        model.finish()
        XCTAssertTrue(model.history.items.isEmpty)
        model.capture = true
        model.start()
        XCTAssertNil(defaults.object(forKey: "capture"))
    }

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
