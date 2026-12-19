import AppKit
import SwiftUI

// MARK: - Home

struct HomePage: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let zh = m.games[.zerohour]
        VStack(alignment: .leading, spacing: 16) {
            if m.games[.zerohour] == nil || m.games[.generals] == nil { SetupCard() }
            // hero: tinted glass from the palette
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Pill(text: zh != nil ? "Installed" : "Not found", color: zh != nil ? C3.teal : C3.red)
                    Spacer()
                }
                Text("Generals – Zero Hour").font(.system(size: 28, weight: .bold)).foregroundStyle(C3.text)
                Text(zh.map { Paths.short($0) } ?? "Game files were not found in ~/GeneralsX")
                    .font(.system(size: 14)).foregroundStyle(C3.secondary)
                HStack(spacing: 10) {
                    PrimaryButton(title: "Play", symbol: "play.fill", color: C3.teal) {
                        if !Paths.launch(.zerohour) { m.say("The game app was not found in Applications.", ok: false) }
                    }
                    TintButton(title: "Best settings", symbol: "wand.and.stars", color: C3.violet) { best() }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(
                LinearGradient(colors: [C3.base.mix(m.colors[0], 0.45).opacity(0.85), C3.base.mix(m.colors[1], 0.30).opacity(0.7)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(m.colors[0].opacity(0.35)))
            Note(text: "Best settings = sharp resolution for this screen, zoom 600, Big-battles performance and room for 1000 maps.")

            Card {
                let res = Display.get(.zerohour), z = Zoom.status(.zerohour, zh), perf = Performance.current(.zerohour)
                InfoLine(label: "Resolution", value: res.map { $0.text } ?? "Game default",
                         color: res == Display.native ? C3.teal : C3.amber)
                InfoLine(label: "Camera zoom", value: z.custom ? "Wide · \(Int(z.max ?? 0))" : "Stock", color: z.custom ? C3.teal : C3.amber)
                InfoLine(label: "Performance", value: perf?.label ?? "Game default", color: perf?.id == "battle" ? C3.teal : C3.amber)
                InfoLine(label: "Map list", value: MapLimit.isOn(.zerohour, zh) ? "1000 maps" : "100 maps", color: MapLimit.isOn(.zerohour, zh) ? C3.teal : C3.amber)
                InfoLine(label: "Saves · Custom maps", value: "\(Saves.list(.zerohour).count) · \(Maps.installedCount(.zerohour))")
            }

            if let g = m.games[.generals] {
                Fold("Generals (original game)", "shield.fill", C3.accent, subtitle: Paths.short(g)) {
                    InfoLine(label: "Saves", value: "\(Saves.list(.generals).count)")
                    InfoLine(label: "Custom maps", value: "\(Maps.installedCount(.generals))")
                    Note(text: Paths.gameApp(.generals) == nil
                         ? "Only Zero Hour has a Mac app right now. The Generals files are kept for Zero Hour and for saves."
                         : "Generals has its own app in Applications.")
                }
            }
        }
    }

    private func best() {
        guard let dir = m.games[.zerohour] else { m.say("Zero Hour was not found.", ok: false); return }
        if Paths.isGameRunning() { m.say("Close the game first, it rewrites its settings when it quits.", ok: false); return }
        m.run("Best settings applied ✓") {
            try Display.set(.zerohour, Display.native)
            try Zoom.apply(.zerohour, dir, Zoom.recommended)
            try Performance.apply(.zerohour, Performance.presets.first { $0.id == Performance.recommended }!)
            try MapLimit.apply(.zerohour, dir)
        }
    }
}

// MARK: - Display

struct DisplayPage: View {
    @EnvironmentObject var m: AppModel
    @State private var game: Game = .zerohour
    @State private var res: Res = Display.native
    @State private var zoom: String = "600"
    @State private var perf: String = Performance.recommended

    var body: some View {
        let dir = m.games[game]
        let cur = Display.get(game), z = Zoom.status(game, dir), p = Performance.current(game)
        VStack(alignment: .leading, spacing: 16) {
            if m.games[.generals] != nil {
                Segmented(items: Game.allCases.map { ($0, $0.short) }, value: $game)
            }
            if Paths.isGameRunning() {
                Card { Label("The game is running. Close it before changing these, or it will undo them when it quits.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(C3.amber) }
            }

            Fold("Resolution", "arrow.up.left.and.arrow.down.right", C3.amber,
                    subtitle: "Your screen: \(Display.native.text) (\(Display.native.aspect))", trailing: cur?.text ?? "Default", open: true) {
                let choices = Display.choices
                Segmented(items: choices.map { ($0.1, "\($0.0)  \($0.1.w)×\($0.1.h)") }, value: $res)
                HStack {
                    Note(text: "Sharp uses every pixel of this screen. Balanced and Fast are lighter for older Macs.")
                    Spacer()
                    PrimaryButton(title: "Apply", symbol: "checkmark") {
                        let r = res
                        m.run("Resolution set to \(r.text)") { try Display.set(game, r) }
                    }
                }
                if let cur, !choices.contains(where: { $0.1 == cur }) {
                    Note(text: "Now: \(cur.text). Tip: don't change the resolution in the game's own menu, it may pick a size that is not right for this screen.")
                }
            }

            Fold("Camera zoom", "plus.magnifyingglass", C3.teal, subtitle: "How far you can zoom out",
                    trailing: z.custom ? "Wide \(Int(z.max ?? 0))" : "Stock", open: true) {
                Segmented(items: Zoom.presets.map { ($0.1.map { String(Int($0)) } ?? "stock", $0.0) }, value: $zoom)
                HStack {
                    Note(text: "600 is the popular choice. 800 can slow huge maps.")
                    Spacer()
                    PrimaryButton(title: "Apply", symbol: "checkmark") {
                        guard let dir else { return }
                        let v = Double(zoom)
                        m.run(v == nil ? "Stock zoom restored" : "Zoom set to \(zoom)") { try Zoom.apply(game, dir, v) }
                    }
                }
            }

            Fold("Performance", "speedometer", C3.violet, subtitle: "For big battles with many players",
                    trailing: p?.label ?? "Default", open: true) {
                Segmented(items: Performance.presets.map { ($0.id, $0.label) }, value: $perf)
                HStack(alignment: .top) {
                    Note(text: Performance.presets.first { $0.id == perf }?.about ?? "")
                    Spacer()
                    PrimaryButton(title: "Apply", symbol: "checkmark") {
                        guard let preset = Performance.presets.first(where: { $0.id == perf }) else { return }
                        m.run("Performance: \(preset.label)") { try Performance.apply(game, preset) }
                    }
                }
            }

            Fold("Why big games slow down", "info.circle.fill", Color.gray) {
                Note(text: "The game's unit logic (AI, pathfinding) runs on one CPU core, like the 2003 original. Settings above remove the graphics load; huge armies can still slow it a little. The Mac version is 64-bit, so the old 2 GB memory limit is gone.")
            }
        }
        .onAppear {
            res = Display.choices.first?.1 ?? Display.native
            if let mx = Zoom.status(game, m.games[game]).max, Zoom.status(game, m.games[game]).custom { zoom = String(Int(mx)) }
            perf = Performance.current(game)?.id ?? Performance.recommended
        }
    }
}

// MARK: - Save games

struct SavesPage: View {
    @EnvironmentObject var m: AppModel
    @State private var game: Game = .zerohour
    @State private var filter = "All"
    @State private var picked = Set<String>()
    @State private var confirmDelete = false

    var body: some View {
        let saves = Saves.list(game)
        let shown = filter == "All" ? saves : saves.filter { $0.level == filter || (filter == "Mine" && $0.level.isEmpty) }
        VStack(alignment: .leading, spacing: 16) {
            Segmented(items: Game.allCases.map { ($0, $0.short) }, value: $game)

            Fold("Your saves", "tray.full.fill", C3.amber, subtitle: "\(saves.count) saves") {
                let levels = ["All"] + ["Brutal", "Hard", "Normal", "Easy"].filter { l in saves.contains { $0.level == l } }
                    + (saves.contains { $0.level.isEmpty } ? ["Mine"] : [])
                if levels.count > 2 { Segmented(items: levels.map { ($0, $0) }, value: $filter) }
                VStack(spacing: 0) {
                        ForEach(shown) { s in
                            let on = picked.contains(s.id)
                            Button { if on { picked.remove(s.id) } else { picked.insert(s.id) } } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? C3.accent : C3.secondary)
                                    Text(s.title).foregroundStyle(C3.text).lineLimit(1)
                                    Spacer()
                                    if !s.level.isEmpty { Pill(text: s.level, color: s.level == "Brutal" ? C3.red : s.level == "Hard" ? C3.orange : C3.teal) }
                                }
                                .font(.system(size: 13.5))
                                .padding(.vertical, 7).padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider().overlay(C3.line.opacity(0.5))
                        }
                }
                HStack {
                    let allOn = !shown.isEmpty && shown.allSatisfy { picked.contains($0.id) }
                    TintButton(title: allOn ? "Select none" : "Select all", symbol: allOn ? "circle" : "checkmark.circle", color: C3.accent) {
                        if allOn { shown.forEach { picked.remove($0.id) } } else { shown.forEach { picked.insert($0.id) } }
                    }
                    TintButton(title: picked.isEmpty ? "Delete" : "Delete \(picked.count)", symbol: "trash", color: C3.red) {
                        if !picked.isEmpty { confirmDelete = true }
                    }
                    TintButton(title: "Open folder", symbol: "folder", color: C3.accent) { Paths.reveal(Paths.saveDir(game)) }
                    Spacer()
                }
            }

            Fold("Save pack", "shippingbox.fill", C3.teal, subtitle: "Hard & Brutal missions for both games") {
                ForEach(Saves.packs()) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(C3.text)
                            Text("Zero Hour \(p.counts[.zerohour] ?? 0) · Generals \(p.counts[.generals] ?? 0)").font(.system(size: 12)).foregroundStyle(C3.secondary)
                        }
                        Spacer()
                        PrimaryButton(title: "Install", symbol: "arrow.down.circle") {
                            m.run("Save pack installed") { _ = try Saves.importFrom([p.url], fallback: game, overwrite: false) }
                        }
                    }
                }
                Note(text: "Saves you already have are never replaced.")
            }

            Fold("Import saves", "square.and.arrow.down.fill", C3.violet, subtitle: "From a downloaded zip, folder or .sav files") {
                HStack {
                    PrimaryButton(title: "Choose…", symbol: "folder") { pick() }
                    Spacer()
                }
                Note(text: "Only .sav files and map folders are copied. Programs and scripts inside downloads are ignored.")
            }
        }
        .onChange(of: game) { _ in picked = []; filter = "All" }
        .alert("Delete \(picked.count) save(s)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                let list = Saves.list(game).filter { picked.contains($0.id) }
                picked = []
                m.run("Deleted — a backup was made") { try Saves.delete(list, game) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("They are backed up first and can be restored from Backups.") }
    }

    private func pick() {
        let p = NSOpenPanel()
        p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = true
        p.allowedContentTypes = [.zip, .folder, .data]
        guard p.runModal() == .OK else { return }
        let urls = p.urls, g = game
        m.run("Saves imported") {
            let r = try Saves.importFrom(urls, fallback: g, overwrite: false)
            if r.added == 0 { throw ToolError("No new saves found (\(r.skipped) already there).") }
        }
    }
}

// MARK: - Map packs

struct MapsPage: View {
    @EnvironmentObject var m: AppModel
    @State private var game: Game = .zerohour
    @State private var confirmClear = false
    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        let dir = m.games[game], packs = Maps.packs()
        let limitOn = MapLimit.isOn(game, dir)
        VStack(alignment: .leading, spacing: 16) {
            if m.games[.generals] != nil { Segmented(items: Game.allCases.map { ($0, $0.short) }, value: $game) }

            Card {
                HStack(spacing: 12) {
                    IconTile(symbol: "map.fill", color: C3.violet)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Maps.installedCount(game)) custom maps installed").font(.system(size: 16.5, weight: .bold)).foregroundStyle(C3.text)
                        Text(limitOn ? "Map lists show up to 1000 maps" : "Map lists show only 100 maps (official ones included)")
                            .font(.system(size: 13)).foregroundStyle(limitOn ? C3.teal : C3.amber)
                    }
                    Spacer()
                    if !limitOn, let dir {
                        PrimaryButton(title: "Allow 1000", symbol: "list.bullet") { m.run("Map lists now hold 1000 maps") { try MapLimit.apply(game, dir) } }
                    }
                }
            }

            Fold("Map packs", "square.stack.3d.up.fill", C3.accent, subtitle: "\(packs.count) packs · about 50 maps each", open: true) {
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(packs) { p in
                        let on = Maps.isInstalled(p, game)
                        Button {
                            m.run(on ? "\(p.name) removed" : "\(p.name) installed") { if on { Maps.remove(p, game) } else { try Maps.install(p, game) } }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(p.name).font(.system(size: 14, weight: .bold)).foregroundStyle(C3.text)
                                    Spacer()
                                    Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").foregroundStyle(on ? C3.teal : C3.secondary)
                                }
                                Text("\(p.maps) maps · \(humanSize(p.size))").font(.system(size: 12)).foregroundStyle(C3.secondary)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? C3.teal.opacity(0.14) : C3.surface))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? C3.teal.opacity(0.5) : C3.line))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                Note(text: "Click a pack to install it, click again to remove it. Maps you already have are kept.")
            }

            Fold("More", "ellipsis.circle.fill", Color.gray) {
                HStack {
                    TintButton(title: "Open Maps folder", symbol: "folder", color: C3.accent) { Paths.reveal(Paths.mapsDir(game)) }
                    TintButton(title: "Remove all custom maps", symbol: "trash", color: C3.red) { confirmClear = true }
                    Spacer()
                }
            }
        }
        .alert("Remove all custom maps from \(game.short)?", isPresented: $confirmClear) {
            Button("Remove", role: .destructive) { m.run("All custom maps removed — backup made") { Maps.clearAll(game) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("They are backed up first.") }
    }
}

// MARK: - Live game

struct LivePage: View {
    @EnvironmentObject var m: AppModel
    @State private var status: Result<Live.Status, ToolError>?? = .none
    @State private var added = 0
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Card {
                HStack(spacing: 14) {
                    IconTile(symbol: "dollarsign", color: C3.amber, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline).font(.system(size: 26, weight: .bold)).foregroundStyle(C3.text).monospacedDigit()
                        Text(detail).font(.system(size: 13)).foregroundStyle(C3.secondary)
                    }
                    Spacer()
                }
                HStack {
                    PrimaryButton(title: "+10,000", symbol: "plus", color: C3.amber) { add() }
                        .disabled(!canAdd).opacity(canAdd ? 1 : 0.45)
                    if added > 0 { Pill(text: "+\(added.formatted()) this game", color: C3.amber) }
                    Spacer()
                }
            }
            Note(text: "Each click adds $10,000 to your cash in a running skirmish or mission. Online and LAN games are blocked, so other players are never affected.")
        }
        .onAppear { refresh() }
        .onReceive(timer) { _ in refresh() }
    }

    private var canAdd: Bool { if case .some(.some(.success(let s))) = status { return !s.online }; return false }

    private var headline: String {
        switch status {
        case .some(.some(.success(let s))): return "$" + s.money.formatted()
        case .some(.some(.failure)): return "In the menu"
        default: return "Game not running"
        }
    }

    private var detail: String {
        switch status {
        case .some(.some(.success(let s))): return s.online ? "Online / LAN game — cash changes are blocked" : "Your cash right now"
        case .some(.some(.failure)): return "Start a skirmish or mission to change your cash"
        default: return "Open Generals Zero Hour and start a skirmish"
        }
    }

    private func refresh() {
        DispatchQueue.global().async {
            let s = Live.status()
            DispatchQueue.main.async { status = .some(s) }
        }
    }

    private func add() {
        switch Live.add(10_000) {
        case .success: added += 10_000; refresh()
        case .failure(let e): m.say(e.message, ok: false)
        }
    }
}

// MARK: - Backups

struct BackupsPage: View {
    @EnvironmentObject var m: AppModel
    @State private var confirm: Backup?
    var body: some View {
        let list = Backups.list()
        VStack(alignment: .leading, spacing: 16) {
            Card {
                if list.isEmpty { Note(text: "No backups yet.") }
                ForEach(list.prefix(60)) { b in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.label).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(C3.text).lineLimit(1)
                            Text("\(b.created.formatted(date: .abbreviated, time: .shortened)) · \(humanSize(b.size))")
                                .font(.system(size: 12)).foregroundStyle(C3.secondary)
                        }
                        Spacer()
                        TintButton(title: "Restore", symbol: "arrow.uturn.backward", color: C3.accent) { confirm = b }
                        Button { m.run("Backup deleted") { try Backups.delete(b) } } label: {
                            Image(systemName: "trash").foregroundStyle(C3.red).frame(width: 32, height: 32)
                                .background(RoundedRectangle(cornerRadius: 10).fill(C3.red.opacity(0.14)))
                        }.buttonStyle(PressStyle())
                    }
                    if b.id != list.prefix(60).last?.id { Divider().overlay(C3.line.opacity(0.5)) }
                }
            }
            Note(text: "Restoring puts files back exactly as they were. Your current files are backed up again first.")
        }
        .alert("Restore “\(confirm?.label ?? "")”?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("Restore") { if let b = confirm { m.run("Restored") { _ = try Backups.restore(b) } } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Fold("Background colours", "paintpalette.fill", C3.pink, subtitle: m.palette == 5 ? "Auto (time of day)" : C3.palettes[m.palette].0, open: true) {
                HStack(spacing: 14) {
                    ForEach(0..<6, id: \.self) { i in
                        let on = m.palette == i
                        Button { m.palette = i; Config.shared.palette = i } label: {
                            ZStack {
                                if i == 5 {
                                    Circle().fill(C3.surface)
                                    Image(systemName: "clock").font(.system(size: 14, weight: .semibold)).foregroundStyle(C3.text)
                                } else {
                                    Circle().fill(LinearGradient(colors: C3.palettes[i].1, startPoint: .topLeading, endPoint: .bottomTrailing))
                                }
                            }
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(on ? C3.text : .clear, lineWidth: 1.6).padding(-4))
                        }
                        .buttonStyle(.plain)
                        .help(i == 5 ? "Auto" : C3.palettes[i].0)
                    }
                }
                .padding(.vertical, 4)
            }
            Fold("Game folders", "folder.fill", C3.accent, subtitle: "Found automatically") {
                ForEach(Game.allCases) { g in InfoLine(label: g.short, value: Paths.short(m.games[g]), color: m.games[g] == nil ? C3.red : C3.text) }
                HStack {
                    TintButton(title: "Find again", symbol: "arrow.clockwise", color: C3.accent) { Config.shared.gamePaths = [:]; m.refreshGames(); m.say("Games found again") }
                    TintButton(title: "Settings & saves folder", symbol: "folder", color: C3.accent) { Paths.reveal(Paths.gxData) }
                    Spacer()
                }
            }
            Fold("About", "info.circle.fill", Color.gray) {
                InfoLine(label: "Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
                InfoLine(label: "Engine", value: "GeneralsX (native Apple Silicon)")
                InfoLine(label: "Backups", value: Paths.short(Paths.backups))
            }
        }
    }
}

// MARK: - First-run setup (bring your own game)

struct SetupCard: View {
    @EnvironmentObject var m: AppModel
    @State private var working: String?

    var body: some View {
        Card {
            HStack(spacing: 12) {
                IconTile(symbol: "shippingbox.fill", color: C3.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Let's find your game 🎮").font(.system(size: 16.5, weight: .bold)).foregroundStyle(C3.text)
                    Text("The tool copies your own copy into ~/GeneralsX, once").font(.system(size: 13)).foregroundStyle(C3.secondary)
                }
            }
            ForEach([Game.zerohour, .generals]) { g in
                InfoLine(label: g.short, value: m.games[g] != nil ? "Ready ✓" : "Not found",
                         color: m.games[g] != nil ? C3.teal : C3.amber)
            }
            HStack(spacing: 10) {
                PrimaryButton(title: working ?? "Find automatically", symbol: "magnifyingglass", color: C3.teal, busy: working != nil) {
                    run(GameSetup.searchRoots, label: "Searching…")
                }
                TintButton(title: "Choose folder…", symbol: "folder", color: C3.accent) {
                    if let u = GameSetup.pickFolder() { run([u], label: "Copying…", depth: 8) }
                }
                TintButton(title: "Get the game", symbol: "cart", color: C3.violet) { NSWorkspace.shared.open(GameSetup.storeURL) }
            }
            Note(text: "Works with Steam, the EA app, a CrossOver / Whisky bottle, or a game folder copied from a Windows PC. You need both Generals and Zero Hour (about 2 GB). No game files come with this app.")
        }
    }

    private func run(_ roots: [URL], label: String, depth: Int = 6) {
        guard working == nil else { return }
        working = label
        let missing = Game.allCases.filter { m.games[$0] == nil }
        DispatchQueue.global(qos: .userInitiated).async {
            let found = GameSetup.scan(roots, depth: depth).filter { missing.contains($0.key) }
            var copied: [String] = [], failure: String?
            if !found.isEmpty { DispatchQueue.main.async { working = "Copying…" } }
            for (g, src) in found.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                do { try GameSetup.importGame(g, from: src); copied.append(g.short) } catch { failure = error.localizedDescription }
            }
            DispatchQueue.main.async {
                working = nil
                m.refreshGames()
                m.tick += 1
                if let failure { m.say(failure, ok: false) }
                else if copied.isEmpty { m.say("Couldn't find the game there. Try Choose folder…", ok: false) }
                else { m.say("\(copied.joined(separator: " + ")) ready ✓") }
            }
        }
    }
}
