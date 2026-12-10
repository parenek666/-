import Foundation

actor CloudBackup {
    static let shared = CloudBackup()
    static func selectFolder(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        try Vault.save(bookmark.base64EncodedString(), key: "backup-folder")
    }
    func write(_ data: AppData) throws {
        guard let value = Vault.read("backup-folder"), let bytes = Data(base64Encoded: value) else { throw SynapseError.message("Выбери папку для автокопии в iCloud Drive или На iPhone") }
        var stale = false
        let folder = try URL(resolvingBookmarkData: bytes, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale)
        let granted = folder.startAccessingSecurityScopedResource(); defer { if granted { folder.stopAccessingSecurityScopedResource() } }
        if stale { let new = try folder.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil); try Vault.save(new.base64EncodedString(), key: "backup-folder") }
        let destination = folder.appendingPathComponent("SYNAPSE-Auto", isDirectory: true)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: destination, options: .forMerging, error: &coordinationError) { coordinated in
            do {
                try FileManager.default.createDirectory(at: coordinated, withIntermediateDirectories: true)
                // Copy originals before committing the new database so a snapshot never references files not yet copied.
                for m in data.materials {
                    guard let source = Disk.materialURL(m), let filename = m.filename, FileManager.default.fileExists(atPath: source.path) else { continue }
                    let dest = coordinated.appendingPathComponent(filename)
                    if !FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.copyItem(at: source, to: dest) }
                }
                let json = try JSONEncoder().encode(data)
                try json.write(to: coordinated.appendingPathComponent("data.json"), options: .atomic)
            } catch { writeError = error }
        }
        if let e = coordinationError { throw e }; if let e = writeError { throw e }
    }
    static func restoreFolder(_ folder: URL) throws -> AppData {
        let granted = folder.startAccessingSecurityScopedResource(); defer { if granted { folder.stopAccessingSecurityScopedResource() } }
        let data = try JSONDecoder().decode(AppData.self, from: Data(contentsOf: folder.appendingPathComponent("data.json")))
        for m in data.materials {
            guard let filename = m.filename else { continue }
            // Backup filenames must be leaf UUID-style names, never paths provided by an imported file.
            guard filename == URL(fileURLWithPath: filename).lastPathComponent, !filename.contains("..") else { throw SynapseError.message("Недопустимое имя файла в резервной копии") }
            let source = folder.appendingPathComponent(filename), dest = Disk.root.appendingPathComponent(filename)
            if !FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.copyItem(at: source, to: dest) }
        }
        return data
    }
}
