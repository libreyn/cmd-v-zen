import Foundation
import CryptoKit
import Security
import History

struct Vault {
    let location: URL
    let key: SymmetricKey
    private let writer = DispatchQueue(label: "com.thezensuite.ClipboardZen.history.writer", qos: .utility)

    // Viewing paused history must never provision a key for a first-time user.
    static func open(storageID: String?, create: Bool) throws -> Vault? {
        guard let id = storageID else { throw CocoaError(.fileReadUnknown) }
        if !create {
            let root = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: false)
            let ids = id == BundleMigration.current ? [id, BundleMigration.previous] : [id]
            guard try ids.contains(where: {
                try hasArchive(root.appendingPathComponent($0).appendingPathComponent("history.bin"))
            }) else { return nil }
        }
        return try Vault(storageID: id)
    }

    init(storageID: String? = Bundle.main.bundleIdentifier) throws {
        guard let id = storageID else { throw CocoaError(.fileReadUnknown) }
        let root = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        try self.init(root: root, bundle: id, resolveKey: Self.keychainKey)
    }

    init(root: URL, bundle: String, resolveKey: (String, Bool) throws -> SymmetricKey) throws {
        func archive(_ id: String) -> URL {
            root.appendingPathComponent(id).appendingPathComponent("history.bin")
        }
        // Never generate a different key for existing ciphertext, even on access errors.
        let existing = try Self.hasArchive(archive(bundle))
        var service = bundle
        if bundle == BundleMigration.current, try Self.hasArchive(archive(BundleMigration.previous)) {
            guard !existing else { throw CocoaError(.fileReadUnknown) }
            service = BundleMigration.previous
        }
        location = archive(service)
        if !existing && service == bundle {
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        key = try resolveKey(service, !existing && service == bundle)
    }

    private static func hasArchive(_ url: URL) throws -> Bool {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw CocoaError(.fileReadNoPermission)
            }
            return true
        } catch CocoaError.fileReadNoSuchFile {
            return false
        }
    }

    private static func keychainKey(service: String, canCreate: Bool) throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "History"]
        var search = query
        search[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(search as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 {
            return SymmetricKey(data: bytes)
        } else if status == errSecItemNotFound && canCreate {
            let key = SymmetricKey(size: .bits256)
            var entry = query
            entry[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
            return key
        } else {
            throw CocoaError(.fileReadNoPermission)
        }
    }

    func load() throws -> History {
        guard try Self.hasArchive(location) else { return History() }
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
