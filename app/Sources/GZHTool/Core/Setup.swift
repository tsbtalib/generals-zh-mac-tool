import AppKit
import Foundation

/// First-run setup: finds the player's own copy of the game (Steam, EA app, CrossOver / Whisky
/// bottle, a folder copied from a Windows PC) and copies it into ~/GeneralsX, where the game app looks.
enum GameSetup {
    static let storeURL = URL(string: "https://store.steampowered.com/search/?term=Command%20%26%20Conquer%20Generals%20Zero%20Hour")!

    static func target(_ g: Game) -> URL { Paths.home.appending(path: "GeneralsX/\(g.leaf)") }

    /// Places worth looking in, most likely first.
    static var searchRoots: [URL] {
        let h = Paths.home, fm = Paths.fm
        var roots = [h.appending(path: "Library/Application Support/Steam/steamapps/common")]
        for bottles in [h.appending(path: "Library/Application Support/CrossOver/Bottles"),
                        h.appending(path: "Library/Containers/com.isaacmarovitz.Whisky/Bottles")] {
            for b in (try? fm.contentsOfDirectory(atPath: bottles.path)) ?? [] where !b.hasPrefix(".") {
                roots.append(bottles.appending(path: "\(b)/drive_c"))
            }
        }
        roots += ["Games", "Downloads", "Desktop", "Documents"].map { h.appending(path: $0) }
        for v in (try? fm.contentsOfDirectory(atPath: "/Volumes")) ?? [] where !v.hasPrefix(".") {
            let u = URL(filePath: "/Volumes/\(v)")
            if u.resolvingSymlinksInPath().path != "/" { roots.append(u) }   // skip the Mac's own disk
        }
        return roots.filter { Paths.isDir($0) }
    }

    /// Look for INIZH.big / INI.big under the given folders (a few levels deep).
    static func scan(_ roots: [URL], depth: Int = 6) -> [Game: URL] {
        var found: [Game: URL] = [:]
        let skip = Paths.home.appending(path: "GeneralsX").standardizedFileURL.path
        for root in roots {
            if found.count == 2 { break }
            if let g = Paths.classify(root), found[g] == nil, !root.standardizedFileURL.path.hasPrefix(skip) { found[g] = root }
            guard let it = Paths.fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                               options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in it {
                if it.level > depth { it.skipDescendants(); continue }
                let name = url.lastPathComponent.lowercased()
                guard name == "inizh.big" || name == "ini.big" else { continue }
                var dir = url.deletingLastPathComponent()
                if dir.lastPathComponent.lowercased() == "ini", dir.deletingLastPathComponent().lastPathComponent.lowercased() == "data" {
                    dir = dir.deletingLastPathComponent().deletingLastPathComponent()
                }
                if dir.standardizedFileURL.path.hasPrefix(skip) { continue }
                if let g = Paths.classify(dir), found[g] == nil { found[g] = dir }
                if found.count == 2 { break }
            }
        }
        return found
    }

    /// Copy a found game folder into ~/GeneralsX. Existing files there are updated, extras are kept.
    static func importGame(_ g: Game, from src: URL) throws {
        let dest = target(g)
        if src.standardizedFileURL.path == dest.standardizedFileURL.path { return }
        try Paths.fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let r = Shell.run("/usr/bin/ditto", [src.path, dest.path])
        guard r.status == 0, Paths.classify(dest) == g else {
            throw ToolError("Couldn't copy \(g.short) from \(Paths.short(src)). Is there enough free space?")
        }
        var saved = Config.shared.gamePaths
        saved[g.rawValue] = dest.path
        Config.shared.gamePaths = saved
    }

    /// Ask for a folder (the game folder itself, or any folder that holds it).
    @MainActor static func pickFolder() -> URL? {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = false
        p.prompt = "Use this folder"
        p.message = "Choose your Generals / Zero Hour game folder (or a folder that contains it)"
        return p.runModal() == .OK ? p.url : nil
    }
}
