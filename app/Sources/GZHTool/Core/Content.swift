import Foundation

// MARK: - Save games

struct SaveGame: Identifiable, Hashable {
    let url: URL
    let title: String
    let size: Int
    let date: Date
    var id: String { url.path }
    /// "Hard", "Brutal", "Easy", "Normal" or "" (taken from the title the game shows)
    var level: String {
        let first = title.split(separator: " ").first.map(String.init) ?? ""
        return ["Easy", "Normal", "Hard", "Brutal"].contains(first) ? first : ""
    }
}

struct SavePack: Identifiable {
    let url: URL
    var name: String { url.deletingPathExtension().lastPathComponent }
    let counts: [Game: Int]
    var id: String { url.path }
}

enum Saves {
    /// The name shown in the game's Load menu (first UTF-16 text in the file).
    static func title(_ url: URL) -> String {
        guard let h = try? FileHandle(forReadingFrom: url), let d = try? h.read(upToCount: 4000) else { return url.lastPathComponent }
        try? h.close()
        let b = [UInt8](d)
        var i = 0
        while i + 8 < b.count {
            var j = i, s = ""
            while j + 1 < b.count, b[j + 1] == 0, b[j] >= 0x20, b[j] < 0x7f { s.append(Character(UnicodeScalar(b[j]))); j += 2 }
            if s.count >= 4 { return s.trimmingCharacters(in: .whitespaces) }
            i += 1
        }
        return url.deletingPathExtension().lastPathComponent
    }

    static func list(_ g: Game) -> [SaveGame] {
        let dir = Paths.saveDir(g)
        guard let items = try? Paths.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return [] }
        return items.filter { $0.pathExtension.lowercased() == "sav" }.map { u in
            let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return SaveGame(url: u, title: title(u), size: v?.fileSize ?? 0, date: v?.contentModificationDate ?? .distantPast)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func packs() -> [SavePack] {
        let dir = Paths.assets.appending(path: "saves")
        let zips = (try? Paths.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "zip" } ?? []
        return zips.map { z in
            let names = Shell.zipEntries(z).map { $0.lowercased() }.filter { $0.hasSuffix(".sav") }
            var c: [Game: Int] = [:]
            for g in Game.allCases { c[g] = names.filter { $0.contains(g.packHint) }.count }
            return SavePack(url: z, counts: c)
        }
    }

    /// Copy saves (and bonus map folders) from a zip, folder or .sav files. Only .sav and map files are copied.
    /// Files with no game in their path go to `fallback`.
    static func importFrom(_ sources: [URL], fallback: Game, overwrite: Bool) throws -> (added: Int, skipped: Int) {
        let tmp = Paths.fm.temporaryDirectory.appending(path: "gzh-import-\(UUID().uuidString)")
        defer { try? Paths.fm.removeItem(at: tmp) }
        var files: [(URL, String)] = []   // (file, path inside the source)
        for (i, src) in sources.enumerated() {
            if src.pathExtension.lowercased() == "zip" {
                let out = tmp.appending(path: "\(i)")
                try Shell.unzip(src, to: out)
                files += walk(out)
            } else if Paths.isDir(src) {
                files += walk(src)
            } else {
                files.append((src, src.lastPathComponent))
            }
        }
        let mapExt: Set<String> = ["map", "ini", "str", "tga", "wak", "scb", "w3d", "dds"]
        var plan: [(URL, URL)] = []
        for (file, rel) in files {
            let low = rel.lowercased()
            let game = Game.allCases.first { low.contains($0.packHint) } ?? fallback
            let ext = file.pathExtension.lowercased()
            if ext == "sav" {
                plan.append((file, Paths.saveDir(game).appending(path: file.lastPathComponent)))
            } else if mapExt.contains(ext), let r = low.range(of: "maps/") {
                let sub = String(rel[r.upperBound...])
                if sub.contains("/") { plan.append((file, Paths.mapsDir(game).appending(path: sub))) }
            }
        }
        let todo = plan.filter { overwrite || !Paths.fm.fileExists(atPath: $0.1.path) }
        if !todo.isEmpty { Backups.create("Before save import", todo.map { $0.1 }) }
        for (src, dst) in todo {
            try Paths.fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Paths.fm.removeItem(at: dst)
            try Paths.fm.copyItem(at: src, to: dst)
        }
        return (todo.count, plan.count - todo.count)
    }

    static func delete(_ saves: [SaveGame], _ g: Game) throws {
        guard !saves.isEmpty else { return }
        Backups.create("\(g.short) saves before delete", saves.map { $0.url })
        for s in saves { try Paths.fm.removeItem(at: s.url) }
    }

    private static func walk(_ root: URL) -> [(URL, String)] {
        guard let e = Paths.fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var out: [(URL, String)] = []
        for case let f as URL in e where (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            out.append((f, String(f.path.dropFirst(root.path.count + 1))))
        }
        return out
    }
}

// MARK: - Map packs

struct MapPack: Identifiable {
    let url: URL
    var name: String {   // "Map Pack 01 (50 maps)" -> "Pack 01"
        let n = url.deletingPathExtension().lastPathComponent
        return n.replacingOccurrences(of: "Map Pack ", with: "Pack ").components(separatedBy: " (").first ?? n
    }
    let maps: Int
    let size: Int
    var id: String { url.lastPathComponent }
}

enum Maps {
    static func packs() -> [MapPack] {
        let dir = Paths.assets.appending(path: "maps")
        let zips = (try? Paths.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]))?.filter { $0.pathExtension == "zip" } ?? []
        return zips.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }.map { z in
            let n = z.lastPathComponent.range(of: "\\((\\d+) maps\\)", options: .regularExpression)
                .flatMap { Int(z.lastPathComponent[$0].filter(\.isNumber)) } ?? 0
            return MapPack(url: z, maps: n, size: (try? z.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    static func installedCount(_ g: Game) -> Int {
        ((try? Paths.fm.contentsOfDirectory(atPath: Paths.mapsDir(g).path)) ?? []).filter { !$0.hasPrefix(".") }.count
    }

    static func isInstalled(_ p: MapPack, _ g: Game) -> Bool {
        Config.shared.mapPacks[g.rawValue]?[p.id] != nil
    }

    static func install(_ p: MapPack, _ g: Game) throws {
        let tmp = Paths.fm.temporaryDirectory.appending(path: "gzh-maps-\(UUID().uuidString)")
        defer { try? Paths.fm.removeItem(at: tmp) }
        try Shell.unzip(p.url, to: tmp)
        let dest = Paths.mapsDir(g)
        try Paths.fm.createDirectory(at: dest, withIntermediateDirectories: true)
        var names: [String] = []
        for folder in (try? Paths.fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? [] where Paths.isDir(folder) {
            let target = dest.appending(path: folder.lastPathComponent)
            if Paths.fm.fileExists(atPath: target.path) { continue }   // keep the user's own copy
            try Paths.fm.moveItem(at: folder, to: target)
            names.append(folder.lastPathComponent)
        }
        var all = Config.shared.mapPacks
        all[g.rawValue, default: [:]][p.id] = names
        Config.shared.mapPacks = all
    }

    static func remove(_ p: MapPack, _ g: Game) {
        var all = Config.shared.mapPacks
        for name in all[g.rawValue]?[p.id] ?? [] {
            try? Paths.fm.removeItem(at: Paths.mapsDir(g).appending(path: name))
        }
        all[g.rawValue]?[p.id] = nil
        Config.shared.mapPacks = all
    }

    static func clearAll(_ g: Game) {
        let dir = Paths.mapsDir(g)
        guard Paths.fm.fileExists(atPath: dir.path) else { return }
        Backups.create("\(g.short) Maps folder before clearing", [dir])
        for item in (try? Paths.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? Paths.fm.removeItem(at: item) }
        var all = Config.shared.mapPacks
        all[g.rawValue] = [:]
        Config.shared.mapPacks = all
    }
}
