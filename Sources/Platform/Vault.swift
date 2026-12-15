import Foundation
import CryptoKit
import Security
import History

struct Vault {
    let location: URL
    let key: SymmetricKey
    private let writer = DispatchQueue(label: "com.thezensuite.CmdVZen.history.writer", qos: .utility)

    init() throws {
        let id = Bundle.main.bundleIdentifier!
        let directory = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent(id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        location = directory.appendingPathComponent("history.bin")
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: id, kSecAttrAccount as String: "History"]
        var search = query
        search[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(search as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 {
            key = SymmetricKey(data: bytes)
        } else if status == errSecItemNotFound && !FileManager.default.fileExists(atPath: location.path) {
            key = SymmetricKey(size: .bits256)
            var entry = query
            entry[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
        } else {
            throw CocoaError(.fileReadNoPermission)
        }
    }

    func load() throws -> History {
        guard FileManager.default.fileExists(atPath: location.path) else { return History() }
        return try History.open(Data(contentsOf: location), key: key)
    }

    func save(_ history: History, onError: @escaping () -> Void) {
        writer.async {
            do {
                if history.items.isEmpty {
                    if FileManager.default.fileExists(atPath: location.path) {
                        try FileManager.default.removeItem(at: location)
                    }
                } else {
                    try history.sealed(key: key).write(to: location, options: .atomic)
                }
            } catch { DispatchQueue.main.async(execute: onError) }
        }
    }
    func flush() { writer.sync {} }
}
