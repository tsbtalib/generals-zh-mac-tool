import Foundation

// MARK: - .big archives (read only)

enum BigFile {
    /// (name, offset, size) of every file in a BIGF/BIG4 archive.
    static func entries(_ url: URL) -> [(String, Int, Int)] {
        guard let h = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? h.close() }
        guard let head = try? h.read(upToCount: 16), head.count == 16,
              ["BIGF", "BIG4"].contains(String(decoding: head.prefix(4), as: UTF8.self)) else { return [] }
        let count = Int(be32(head, 8)), headerEnd = Int(be32(head, 12))
        guard let table = try? h.read(upToCount: max(0, headerEnd - 16)) else { return [] }
        var out: [(String, Int, Int)] = []
        var i = table.startIndex
        for _ in 0..<count {
            guard i + 8 <= table.endIndex else { break }
            let off = Int(be32(table, i - table.startIndex)), size = Int(be32(table, i - table.startIndex + 4))
            i += 8
            guard let end = table[i...].firstIndex(of: 0) else { break }
            out.append((String(decoding: table[i..<end], as: UTF8.self), off, size))
            i = end + 1
        }
        return out
    }

    static func read(_ url: URL, _ wanted: String) -> Data? {
        let w = wanted.replacingOccurrences(of: "/", with: "\\").lowercased()
        guard let e = entries(url).first(where: { $0.0.replacingOccurrences(of: "/", with: "\\").lowercased() == w }),
              let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        try? h.seek(toOffset: UInt64(e.1))
        return try? h.read(upToCount: e.2)
    }

    private static func be32(_ d: Data, _ o: Int) -> UInt32 {
        let b = [UInt8](d[(d.startIndex + o)..<(d.startIndex + o + 4)])
        return UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3])
    }
}

// MARK: - INI text (Options.ini, GameData.ini) - keeps everything it does not touch

enum Ini {
    static func read(_ url: URL) -> String {
        (try? Data(contentsOf: url)).flatMap { String(data: $0, encoding: .isoLatin1) } ?? ""
    }

    static func get(_ text: String, _ key: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(key) == .orderedSame {
                return parts[1].split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) }
            }
        }
        return nil
    }

    /// Set keys (Options.ini style "Key = value"), adding missing ones at the end.
    static func set(_ text: String, _ values: [(String, String)]) -> String {
        let nl = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.isEmpty ? [] : text.components(separatedBy: nl)
        if lines.last == "" { lines.removeLast() }
        for (k, v) in values {
            if let i = lines.firstIndex(where: { l in
                let p = l.split(separator: "=", maxSplits: 1)
                return p.count == 2 && p[0].trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(k) == .orderedSame
            }) {
                lines[i] = "\(k) = \(v)"
            } else {
                lines.append("\(k) = \(v)")
            }
        }
        return lines.joined(separator: nl) + nl
    }

    static func write(_ url: URL, _ text: String) throws {
        try Paths.fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (text.data(using: .isoLatin1) ?? Data(text.utf8)).write(to: url)
    }
}

// MARK: - Backups (same format as the first version, so old backups still restore)

struct Backup: Identifiable {
    let folder: URL
    let label: String
    let created: Date
    let size: Int
    let entries: [[String: String]]
    var id: String { folder.path }
}

enum Backups {
    @discardableResult
    static func create(_ label: String, _ items: [URL]) -> URL? {
        guard !items.isEmpty else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let slug = label.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression).prefix(40)
        var folder = Paths.backups.appending(path: "\(f.string(from: Date()))_\(slug)")
        var n = 1
        while Paths.fm.fileExists(atPath: folder.path) { n += 1; folder = Paths.backups.appending(path: "\(f.string(from: Date()))-\(n)_\(slug)") }
        let store = folder.appending(path: "files")
        try? Paths.fm.createDirectory(at: store, withIntermediateDirectories: true)
        var entries: [[String: Any]] = []
        var total = 0
        for (i, src) in items.enumerated() {
            let stored = String(format: "%05d_", i) + src.lastPathComponent
            var isDir: ObjCBool = false
            if Paths.fm.fileExists(atPath: src.path, isDirectory: &isDir) {
                try? Paths.fm.copyItem(at: src, to: store.appending(path: stored))
                total += size(of: src)
                entries.append(["original": src.path, "stored": stored, "kind": isDir.boolValue ? "dir" : "file"])
            } else {
                entries.append(["original": src.path, "stored": NSNull(), "kind": "absent"])
            }
        }
        let manifest: [String: Any] = ["label": label, "created": Date().timeIntervalSince1970, "size": total, "entries": entries]
        if let d = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) {
            try? d.write(to: folder.appending(path: "manifest.json"))
        }
        return folder
    }

    static func list() -> [Backup] {
        guard let items = try? Paths.fm.contentsOfDirectory(at: Paths.backups, includingPropertiesForKeys: nil) else { return [] }
        return items.compactMap { folder in
            guard let d = try? Data(contentsOf: folder.appending(path: "manifest.json")),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
            let entries = (j["entries"] as? [[String: Any]] ?? []).map { e in
                e.reduce(into: [String: String]()) { $0[$1.key] = $1.value as? String }
            }
            return Backup(folder: folder, label: j["label"] as? String ?? folder.lastPathComponent,
                          created: Date(timeIntervalSince1970: j["created"] as? Double ?? 0),
                          size: j["size"] as? Int ?? 0, entries: entries)
        }.sorted { $0.created > $1.created }
    }

    /// Put the backup's files back. Returns the safety backup of the state just before (nil if none made).
    @discardableResult
    static func restore(_ b: Backup, safety: Bool = true) throws -> URL? {
        let saved = safety ? create("Before restoring - \(b.label)", b.entries.compactMap { $0["original"].map { URL(filePath: $0) } }) : nil
        for e in b.entries {
            guard let orig = e["original"] else { continue }
            let dst = URL(filePath: orig)
            try? Paths.fm.removeItem(at: dst)
            if e["kind"] == "absent" { continue }
            guard let stored = e["stored"] else { continue }
            try Paths.fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Paths.fm.copyItem(at: b.folder.appending(path: "files/\(stored)"), to: dst)
        }
        return saved
    }

    static func load(_ folder: URL) -> Backup? { list().first { $0.folder.standardizedFileURL == folder.standardizedFileURL } }

    static func delete(_ b: Backup) throws {
        guard b.folder.path.hasPrefix(Paths.backups.path) else { return }
        try Paths.fm.removeItem(at: b.folder)
    }

    static func size(of url: URL) -> Int {
        if let a = try? Paths.fm.attributesOfItem(atPath: url.path), (a[.type] as? FileAttributeType) != .typeDirectory {
            return a[.size] as? Int ?? 0
        }
        guard let e = Paths.fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var t = 0
        for case let f as URL in e { t += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return t
    }
}

func humanSize(_ n: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
}
