import XCTest
@testable import ClipboardModule

final class BundleMigrationTests: XCTestCase {
    func testImportIsScopedAndDoesNotUndoUserChanges() throws {
        let source = UUID().uuidString
        let target = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: target))
        defer {
            defaults.removePersistentDomain(forName: source)
            defaults.removePersistentDomain(forName: target)
        }
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertNil(defaults.object(forKey: "capture"))
        defaults.setPersistentDomain(["capture": true, "center": true, "unrelated": "skip",
                                      "excluded": "third.party,io.github.chanjeon-dev.BarZen,io.github.chanjeon-dev.AltTabZen",
                                      "SUEnableAutomaticChecks": false], forName: source)
        defaults.set(false, forKey: "center")
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertTrue(defaults.bool(forKey: "capture"))
        XCTAssertFalse(defaults.bool(forKey: "center"))
        XCTAssertEqual(defaults.object(forKey: "SUEnableAutomaticChecks") as? Bool, false)
        let ids = try XCTUnwrap(defaults.string(forKey: "excluded")).split(separator: ",")
        XCTAssertEqual(Set(ids), ["third.party", "io.github.chanjeon-dev.BarZen",
                                  "io.github.chanjeon-dev.AltTabZen", "com.thezensuite.BarZen",
                                  "com.thezensuite.SwitchZen"])
        XCTAssertEqual(ids.count, 5)
        XCTAssertNil(defaults.object(forKey: "unrelated"))
        defaults.removeObject(forKey: "capture")
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertNil(defaults.object(forKey: "capture"))
        XCTAssertEqual(defaults.persistentDomain(forName: source)?["capture"] as? Bool, true)
    }
}
