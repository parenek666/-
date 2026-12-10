import Foundation
import Security

enum Vault {
    static func save(_ value: String, key: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.synapse.personal", kSecAttrAccount as String: key]
        let data = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query; item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw SynapseError.message("Не удалось сохранить секрет в Keychain") }; return
        }
        guard status == errSecSuccess else { throw SynapseError.message("Keychain: \(status)") }
    }
    static func read(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.synapse.personal", kSecAttrAccount as String: key,
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let d = result as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete(_ key: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.synapse.personal", kSecAttrAccount as String: key] as CFDictionary)
    }
}
enum Disk {
    static var root: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Synapse", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }
    static var file: URL { root.appendingPathComponent("data.json") }
    static func load() throws -> AppData {
        guard FileManager.default.fileExists(atPath: file.path) else { return AppData() }
        return try JSONDecoder().decode(AppData.self, from: Data(contentsOf: file))
    }
    static func save(_ data: AppData) throws {
        let bytes = try JSONEncoder().encode(data)
        try bytes.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func importFile(_ from: URL) throws -> String {
        let ext = from.pathExtension.lowercased()
        let filename = UUID().uuidString + (ext.isEmpty ? "" : "." + ext)
        let dest = root.appendingPathComponent(filename)
        let access = from.startAccessingSecurityScopedResource(); defer { if access { from.stopAccessingSecurityScopedResource() } }
        let size = (try? from.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= 100 * 1024 * 1024 else { throw SynapseError.message("Файл больше 100 МБ. Раздели его на части.") }
        try FileManager.default.copyItem(at: from, to: dest)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: dest.path)
        return filename
    }
    static func materialURL(_ m: Material) -> URL? {
        guard let filename = m.filename, !filename.isEmpty, !filename.contains(".."), !filename.contains("/"), !filename.contains("\\") else { return nil }
        return root.appendingPathComponent(filename)
    }
    static func export(_ data: AppData) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("SYNAPSE-backup.json")
        try JSONEncoder().encode(data).write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]); return u
    }
}
