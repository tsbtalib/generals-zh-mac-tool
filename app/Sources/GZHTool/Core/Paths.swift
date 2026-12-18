import AppKit
import Foundation

/// The two games the tool manages.
enum Game: String, CaseIterable, Identifiable, Codable {
    case zerohour, generals
    var id: String { rawValue }
    var short: String { self == .zerohour ? "Zero Hour" : "Generals" }
    var name: String { self == .zerohour ? "Generals – Zero Hour" : "Command & Conquer: Generals" }
    /// Folder name inside ~/GeneralsX and ~/Library/Application Support/GeneralsX
    var leaf: String { self == .zerohour ? "GeneralsZH" : "Generals" }
    /// Archives that hold the stock GameData.ini
    var iniBigs: [String] { self == .zerohour ? ["INIZH.big", "Data/INI/INIZH.big"] : ["INI.big"] }
    var windowBig: String { self == .zerohour ? "WindowZH.big" : "Window.big" }
    /// GeneralsX app bundles that start this game
    var apps: [String] { self == .zerohour ? ["Generals Zero Hour.app", "GeneralsXZH.app"] : ["GeneralsX.app", "Generals.app"] }
    /// Words in a save-pack path that say which game a file belongs to
    var packHint: String { self == .zerohour ? "zero hour data" : "generals data" }
}

enum Paths {
    static let fm = FileManager.default
    static let home = fm.homeDirectoryForCurrentUser
    static let gxData = home.appending(path: "Library/Application Support/GeneralsX")
    static let toolData = home.appending(path: "Library/Application Support/Generals ZeroHour Tool")
    static var backups: URL { toolData.appending(path: "backups") }
    static var liveSocket: URL { toolData.appending(path: "live.sock") }

    static func dataDir(_ g: Game) -> URL { gxData.appending(path: g.leaf) }
    static func saveDir(_ g: Game) -> URL { dataDir(g).appending(path: "Save") }
    static func mapsDir(_ g: Game) -> URL { dataDir(g).appending(path: "Maps") }
    static func optionsFile(_ g: Game) -> URL { dataDir(g).appending(path: "Options.ini") }

    /// Bundled map and save packs: inside the app, or the build folder while developing.
    static var assets: URL {
        if let r = Bundle.main.resourceURL?.appending(path: "assets"), fm.fileExists(atPath: r.path) { return r }
        return home.appending(path: "Desktop/Generals Mac Build/tool/assets")
    }

    static func short(_ url: URL?) -> String {
        guard let p = url?.path else { return "–" }
        return p.hasPrefix(home.path) ? "~" + p.dropFirst(home.path.count) : p
    }

    /// Case-insensitive path lookup (Data/Ini vs Data/INI), also on case-sensitive disks.
    static func find(_ base: URL, _ rel: String) -> URL? {
        var cur = base
        for part in rel.split(separator: "/").map(String.init) {
            let direct = cur.appending(path: part)
            if fm.fileExists(atPath: direct.path) { cur = direct; continue }
            guard let items = try? fm.contentsOfDirectory(atPath: cur.path),
                  let hit = items.first(where: { $0.lowercased() == part.lowercased() }) else { return nil }
            cur = cur.appending(path: hit)
        }
        return cur
    }

    static func classify(_ dir: URL?) -> Game? {
        guard let dir, isDir(dir) else { return nil }
        if find(dir, "INIZH.big") != nil || find(dir, "Data/INI/INIZH.big") != nil { return .zerohour }
        if find(dir, "INI.big") != nil { return .generals }
        return nil
    }

    static func isDir(_ u: URL) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
    }

    // MARK: detection

    static func detect() -> [Game: URL] {
        var saved = Config.shared.gamePaths
        var found: [Game: URL] = [:]
        for g in Game.allCases {
            if let p = saved[g.rawValue], classify(URL(filePath: p)) == g { found[g] = URL(filePath: p); continue }
            let candidates = [home.appending(path: "GeneralsX/\(g.leaf)"),
                              URL(filePath: "/Users/Shared/GeneralsX/\(g.leaf)"),
                              home.appending(path: "GeneralsX/data/\(g.leaf)")]
            if let hit = candidates.first(where: { classify($0) == g }) { found[g] = hit }
        }
        for (g, u) in found { saved[g.rawValue] = u.path }
        Config.shared.gamePaths = saved
        return found
    }

    static func gameApp(_ g: Game) -> URL? {
        for base in [URL(filePath: "/Applications"), home.appending(path: "Applications")] {
            for name in g.apps where isDir(base.appending(path: name)) { return base.appending(path: name) }
        }
        return nil
    }

    static func launch(_ g: Game) -> Bool {
        guard let app = gameApp(g) else { return false }
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
        return true
    }

    static func reveal(_ url: URL) {
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    static func isGameRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.generalsx.generalsxzh" || ($0.localizedName ?? "").hasPrefix("Generals Zero Hour")
        } || Shell.run("/usr/bin/pgrep", ["-f", "Resources/bin/GeneralsX"]).status == 0
    }
}

/// Small JSON settings file.
final class Config {
    static let shared = Config()
    private let file = Paths.toolData.appending(path: "config.json")
    private var data: [String: Any] = [:]

    init() {
        if let d = try? Data(contentsOf: file), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { data = j }
    }

    private func save() {
        try? Paths.fm.createDirectory(at: Paths.toolData, withIntermediateDirectories: true)
        if let d = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted]) { try? d.write(to: file) }
    }

    var gamePaths: [String: String] {
        get { data["game_paths"] as? [String: String] ?? [:] }
        set { data["game_paths"] = newValue; save() }
    }

    /// pack file name -> installed map folder names, per game
    var mapPacks: [String: [String: [String]]] {
        get { data["map_packs"] as? [String: [String: [String]]] ?? [:] }
        set { data["map_packs"] = newValue; save() }
    }

    var palette: Int {
        get { data["palette"] as? Int ?? 5 }   // 5 = Auto
        set { data["palette"] = newValue; save() }
    }
}

/// Runs command-line tools (ditto, zipinfo, pgrep).
enum Shell {
    @discardableResult
    static func run(_ exe: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(filePath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Unzip with the system tool (keeps the folder structure).
    static func unzip(_ zip: URL, to dir: URL) throws {
        try Paths.fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let r = run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
        if r.status != 0 { throw ToolError("Could not open \(zip.lastPathComponent).") }
    }

    static func zipEntries(_ zip: URL) -> [String] {
        run("/usr/bin/zipinfo", ["-1", zip.path]).out.split(separator: "\n").map(String.init)
    }
}

struct ToolError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
