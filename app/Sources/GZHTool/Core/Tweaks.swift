import AppKit
import CoreGraphics
import Foundation

// MARK: - Resolution (Options.ini "Resolution = W H"), in real screen PIXELS

struct Res: Hashable, Comparable {
    let w: Int, h: Int
    var text: String { "\(w) × \(h)" }
    var aspect: String {
        let known: [(Double, String)] = [(16 / 9, "16:9"), (16 / 10, "16:10"), (4 / 3, "4:3"), (21 / 9, "21:9"), (3 / 2, "3:2")]
        let r = Double(w) / Double(h)
        return known.first { abs($0.0 - r) < 0.02 }?.1 ?? "\(w):\(h)"
    }
    static func < (a: Res, b: Res) -> Bool { a.w * a.h < b.w * b.h }
}

enum Display {
    /// The screen's real pixels (e.g. 2880 × 1800 on a MacBook "looks like 1440 × 900").
    static var native: Res {
        guard let s = NSScreen.main else { return Res(w: 1920, h: 1080) }
        let f = s.frame.size, k = s.backingScaleFactor
        return Res(w: Int(f.width * k), h: Int(f.height * k))
    }

    /// Sizes this Mac's screen supports, same shape (aspect) as the screen, biggest first.
    static var supported: [Res] {
        let n = native
        var out: Set<Res> = [n]
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        if let modes = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), opts) as? [CGDisplayMode] {
            for m in modes where m.isUsableForDesktopGUI() {
                let r = Res(w: m.pixelWidth, h: m.pixelHeight)
                if r.aspect == n.aspect && r.w >= 1024 && r.w <= n.w { out.insert(r) }
            }
        }
        return out.sorted(by: >)
    }

    /// Three simple choices: Sharp (all pixels), Balanced, Fast.
    static var choices: [(String, Res)] {
        let all = supported, n = native
        let half = Res(w: n.w / 2, h: n.h / 2)
        let mid = all.min { abs($0.w - n.w * 3 / 4) < abs($1.w - n.w * 3 / 4) } ?? n
        let low = all.min { abs($0.w - half.w) < abs($1.w - half.w) } ?? half
        var out = [("Sharp", n)]
        if mid != n { out.append(("Balanced", mid)) }
        if low != n && low != mid { out.append(("Fast", low)) }
        return out
    }

    static func get(_ g: Game) -> Res? {
        guard let v = Ini.get(Ini.read(Paths.optionsFile(g)), "Resolution") else { return nil }
        let p = v.split(separator: " ").compactMap { Int($0) }
        return p.count == 2 ? Res(w: p[0], h: p[1]) : nil
    }

    static func set(_ g: Game, _ r: Res) throws {
        let f = Paths.optionsFile(g)
        Backups.create("\(g.short) resolution before \(r.w)x\(r.h)", [f])
        try Ini.write(f, Ini.set(Ini.read(f), [("Resolution", "\(r.w) \(r.h)")]))
    }
}

// MARK: - Camera zoom (loose Data/INI/GameData.ini, made from the mod/stock one)

enum Zoom {
    static let presets: [(String, Double?)] = [("Stock", nil), ("450", 450), ("600", 600), ("800", 800)]
    static let recommended = 600.0

    static func looseFile(_ dir: URL) -> URL {
        (Paths.find(dir, "Data/INI") ?? dir.appending(path: "Data/INI")).appending(path: "GameData.ini")
    }

    /// Mod archives in Data/INI first (Agent.big), then the stock ones.
    static func stockText(_ g: Game, _ dir: URL) -> String? {
        var archives: [URL] = []
        if let ini = Paths.find(dir, "Data/INI"), let items = try? Paths.fm.contentsOfDirectory(at: ini, includingPropertiesForKeys: nil) {
            archives += items.filter { $0.pathExtension.lowercased() == "big" && !["ini.big", "inizh.big"].contains($0.lastPathComponent.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        archives += g.iniBigs.compactMap { Paths.find(dir, $0) }
        for a in archives {
            if let d = BigFile.read(a, "Data\\INI\\GameData.ini") { return String(data: d, encoding: .isoLatin1) }
        }
        return nil
    }

    /// Current max camera height and whether the fix is on.
    static func status(_ g: Game, _ dir: URL?) -> (custom: Bool, max: Double?) {
        guard let dir else { return (false, nil) }
        let loose = looseFile(dir)
        let custom = Paths.fm.fileExists(atPath: loose.path)
        let text = custom ? Ini.read(loose) : stockText(g, dir)
        return (custom, text.flatMap { Ini.get($0, "MaxCameraHeight") }.flatMap(Double.init))
    }

    static func apply(_ g: Game, _ dir: URL, _ height: Double?) throws {
        let target = looseFile(dir)
        guard let height else {
            if Paths.fm.fileExists(atPath: target.path) {
                Backups.create("\(g.short) zoom before stock", [target])
                try Paths.fm.removeItem(at: target)
            }
            return
        }
        guard let stock = stockText(g, dir) else { throw ToolError("Could not read GameData.ini from the game files.") }
        var text = replace(stock, "MaxCameraHeight", String(format: "%.1f", height))
        text = replace(text, "MinCameraHeight", "20.0")
        text = replace(text, "DrawEntireTerrain", "Yes")
        Backups.create("\(g.short) zoom before \(Int(height))", [target])
        try Ini.write(target, text)
    }

    /// Replace the first "Field = value" in a GameData block, keeping indentation and comments.
    private static func replace(_ text: String, _ field: String, _ value: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "(?mi)^(\\s*\(field)\\s*=\\s*)[^\\s;]+") else { return text }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return text }
        return ns.replacingCharacters(in: m.range, with: ns.substring(with: m.range(at: 1)) + value)
    }
}

// MARK: - Performance presets (detail keys apply only when StaticGameLOD = Custom)

struct PerfPreset: Identifiable {
    let id: String, label: String, about: String
    let values: [(String, String)]
}

enum Performance {
    static let presets: [PerfPreset] = [
        PerfPreset(id: "quality", label: "Quality", about: "The game's own High detail. Best look, slowest in big battles.",
                   values: [("StaticGameLOD", "High")]),
        PerfPreset(id: "battle", label: "Big battles",
                   about: "Best for 6–8 players: no 3D shadow volumes, cloud shadows or heat haze, fewer particles.",
                   values: [("StaticGameLOD", "Custom"), ("MaxParticleCount", "1500"), ("TextureReduction", "0"),
                            ("UseShadowVolumes", "no"), ("UseShadowDecals", "yes"), ("UseCloudMap", "no"),
                            ("UseLightMap", "yes"), ("ShowSoftWaterEdge", "yes"), ("ShowTrees", "yes"),
                            ("ExtraAnimations", "no"), ("HeatEffects", "no"), ("BuildingOcclusion", "yes"), ("DynamicLOD", "yes")]),
        PerfPreset(id: "speed", label: "Max speed",
                   about: "Huge maps with 8 hard AIs: all shadows and light maps off, 800 particles. Plainer, smoothest.",
                   values: [("StaticGameLOD", "Custom"), ("MaxParticleCount", "800"), ("TextureReduction", "0"),
                            ("UseShadowVolumes", "no"), ("UseShadowDecals", "no"), ("UseCloudMap", "no"),
                            ("UseLightMap", "no"), ("ShowSoftWaterEdge", "no"), ("ShowTrees", "yes"),
                            ("ExtraAnimations", "no"), ("HeatEffects", "no"), ("BuildingOcclusion", "no"), ("DynamicLOD", "yes")]),
    ]
    static let recommended = "battle"

    static func current(_ g: Game) -> PerfPreset? {
        let text = Ini.read(Paths.optionsFile(g))
        return presets.first { p in p.values.allSatisfy { Ini.get(text, $0.0)?.lowercased() == $0.1.lowercased() } }
    }

    static func apply(_ g: Game, _ p: PerfPreset) throws {
        let f = Paths.optionsFile(g)
        Backups.create("\(g.short) performance before \(p.label)", [f])
        try Ini.write(f, Ini.set(Ini.read(f), p.values))
    }
}

// MARK: - Map list limit (the game's map lists hold only 100 entries in LAN / online)

enum MapLimit {
    static let menus = ["SkirmishMapSelectMenu", "LanMapSelectMenu", "MapSelectMenu", "WOLMapSelectMenu"]
    static let length = 1000

    private static func loose(_ dir: URL, _ menu: String) -> URL {
        (Paths.find(dir, "Window/Menus") ?? dir.appending(path: "Window/Menus")).appending(path: "\(menu).wnd")
    }

    static func isOn(_ g: Game, _ dir: URL?) -> Bool {
        guard let dir else { return false }
        return menus.allSatisfy { Paths.fm.fileExists(atPath: loose(dir, $0).path) }
    }

    static func apply(_ g: Game, _ dir: URL) throws {
        guard let big = Paths.find(dir, g.windowBig) else { throw ToolError("\(g.windowBig) not found.") }
        var done = 0
        for m in menus {
            guard let d = BigFile.read(big, "Window\\Menus\\\(m).wnd"), var t = String(data: d, encoding: .isoLatin1) else { continue }
            t = t.replacingOccurrences(of: "LISTBOXDATA = LENGTH: [0-9]+", with: "LISTBOXDATA = LENGTH: \(length)", options: .regularExpression)
            try Ini.write(loose(dir, m), t)
            done += 1
        }
        if done == 0 { throw ToolError("The map menus were not found in \(g.windowBig).") }
    }

    static func remove(_ dir: URL) {
        for m in menus { try? Paths.fm.removeItem(at: loose(dir, m)) }
    }
}

// MARK: - Live game (talks to gzh_live.dylib inside the running game)

enum Live {
    struct Status { let money: Int; let online: Bool }

    static func send(_ cmd: String) -> String? {
        let path = Paths.liveSocket.path
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (i, b) in bytes.enumerated() { buf[i] = b }
            buf[bytes.count] = 0
        }
        var tv = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard ok == 0 else { return nil }
        _ = (cmd + "\n").withCString { write(fd, $0, strlen($0)) }
        var buf = [UInt8](repeating: 0, count: 128)
        let n = read(fd, &buf, 127)
        return n > 0 ? String(decoding: buf[0..<n], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    /// nil = game not running (or helper missing); "nogame" etc. come back as errors.
    static func status() -> Result<Status, ToolError>? {
        guard let r = send("status") else { return nil }
        let p = r.split(separator: " ")
        if p.first == "ok", p.count >= 3, let m = Int(p[1]) { return .success(Status(money: m, online: p[2] == "1")) }
        return .failure(ToolError(String(p.dropFirst().joined(separator: " "))))
    }

    static func add(_ amount: Int) -> Result<Int, ToolError> {
        guard let r = send("add \(amount)") else { return .failure(ToolError("The game is not running.")) }
        let p = r.split(separator: " ")
        if p.first == "ok", p.count >= 2, let m = Int(p[1]) { return .success(m) }
        switch p.dropFirst().first {
        case "online": return .failure(ToolError("Cash can't be added in online or LAN games."))
        case "nogame": return .failure(ToolError("Start a skirmish or mission first."))
        default: return .failure(ToolError("The game said: \(r)"))
        }
    }
}
