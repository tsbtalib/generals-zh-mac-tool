import SwiftUI

@main
struct GZHToolApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Generals ZeroHour Tool") {
            RootView().environmentObject(model)
                .frame(minWidth: 940, minHeight: 640)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 760)
    }
}

enum Page: String, CaseIterable, Identifiable {
    case home, display, saves, maps, live, backups, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return "Home"
        case .display: return "Display"
        case .saves: return "Save Games"
        case .maps: return "Map Packs"
        case .live: return "Live Game"
        case .backups: return "Backups"
        case .settings: return "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .display: return "display"
        case .saves: return "tray.full.fill"
        case .maps: return "map.fill"
        case .live: return "bolt.fill"
        case .backups: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }
    var color: Color {
        switch self {
        case .home: return C3.accent
        case .display: return C3.teal
        case .saves: return C3.amber
        case .maps: return C3.violet
        case .live: return C3.orange
        case .backups: return C3.pink
        case .settings: return Color.gray
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var games: [Game: URL] = [:]
    @Published var page: Page = Page(rawValue: ProcessInfo.processInfo.environment["GZH_PAGE"] ?? "") ?? .home
    @Published var toast: (text: String, ok: Bool)?
    @Published var busy = false
    @Published var palette: Int = Config.shared.palette
    @Published var tick = 0          // bump to refresh pages after changes

    init() { refreshGames() }

    var colors: [Color] { C3.palettes[palette == 5 ? C3.autoPalette() : palette].1 }

    func refreshGames() { games = Paths.detect() }

    func say(_ text: String, ok: Bool = true) {
        toast = (text, ok)
        let t = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            if self?.toast?.text == t { self?.toast = nil }
        }
    }

    // MARK: undo / redo (built on the backups every change makes)

    /// backups already undone in this session, and the way back for each undo
    @Published var undone: Set<String> = []
    @Published var redoStack: [(safety: URL, backup: String, label: String)] = []

    var undoTarget: Backup? {
        Backups.list().first { !$0.label.hasPrefix("Before restoring") && !undone.contains($0.id) }
    }

    func undo() {
        guard !busy, let b = undoTarget else { say("Nothing to undo", ok: false); return }
        if Paths.isGameRunning() { say("Close the game first", ok: false); return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Backups.restore(b) }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let safety):
                    self.undone.insert(b.id)
                    if let safety { self.redoStack.append((safety, b.id, b.label)) }
                    self.tick += 1
                    self.say("Undone: \(b.label)")
                case .failure(let e): self.say(e.localizedDescription, ok: false)
                }
            }
        }
    }

    func redo() {
        guard !busy, let r = redoStack.last, let safety = Backups.load(r.safety) else { say("Nothing to redo", ok: false); return }
        if Paths.isGameRunning() { say("Close the game first", ok: false); return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Backups.restore(safety, safety: false) }
            if case .success = result { try? Backups.delete(safety) }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success:
                    self.redoStack.removeLast()
                    self.undone.remove(r.backup)
                    self.tick += 1
                    self.say("Redone: \(r.label)")
                case .failure(let e): self.say(e.localizedDescription, ok: false)
                }
            }
        }
    }

    /// Run work off the main thread, then report. A new change clears Redo.
    func run(_ done: String, _ work: @escaping () throws -> Void) {
        redoStack.removeAll()
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var err: Error?
            do { try work() } catch { err = error }
            DispatchQueue.main.async {
                self.busy = false
                self.tick += 1
                if let err { self.say(err.localizedDescription, ok: false) } else { self.say(done) }
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        ZStack {
            StillAurora(colors: m.colors)
            HStack(spacing: 0) {
                Sidebar()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top) {
                            PageHeader(title: m.page.title, subtitle: subtitle)
                            UndoRedo()
                        }
                        page
                    }
                    .padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 28)
                    .frame(maxWidth: 860, alignment: .leading)
                    .id("\(m.page.rawValue)-\(m.tick)")
                }
                .frame(maxWidth: .infinity)
            }
            if let t = m.toast {
                VStack {
                    Spacer()
                    Label(t.text, systemImage: t.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(t.ok ? C3.teal : C3.amber)
                        .padding(.horizontal, 18).frame(height: 44)
                        .background(Capsule().fill(C3.bar(m.colors[0])))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                        .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: m.toast?.text)
    }

    private var subtitle: String {
        switch m.page {
        case .home: return "Your game at a glance"
        case .display: return "Sharp picture, wider camera, smooth big battles"
        case .saves: return "Your saves and the bundled save pack"
        case .maps: return "Install custom map packs with one click"
        case .live: return "Change things while you play a skirmish"
        case .backups: return "Every change is saved here first"
        case .settings: return "Folders, colours and app info"
        }
    }

    @ViewBuilder private var page: some View {
        switch m.page {
        case .home: HomePage()
        case .display: DisplayPage()
        case .saves: SavesPage()
        case .maps: MapsPage()
        case .live: LivePage()
        case .backups: BackupsPage()
        case .settings: SettingsPage()
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                IconTile(symbol: "star.fill", color: C3.accent, size: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Generals").font(.system(size: 17, weight: .bold)).foregroundStyle(C3.text)
                    Text("ZeroHour Tool").font(.system(size: 12)).foregroundStyle(C3.secondary)
                }
            }
            .padding(.horizontal, 10).padding(.top, 40).padding(.bottom, 18)
            ForEach(Page.allCases) { p in
                let on = m.page == p
                Button { m.page = p } label: {
                    HStack(spacing: 10) {
                        IconTile(symbol: p.symbol, color: on ? p.color : Color.white.opacity(0.3), size: 28)
                        Text(p.title).font(.system(size: 14, weight: on ? .bold : .medium)).foregroundStyle(on ? C3.text : C3.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 10).frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? C3.raised.opacity(0.7) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("Changes are always backed up").font(.system(size: 11)).foregroundStyle(C3.secondary).padding(10)
        }
        .padding(.horizontal, 10)
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .background(C3.bar(m.colors[0]))
        .overlay(alignment: .trailing) { Rectangle().fill(.white.opacity(0.10)).frame(width: 1) }
    }
}

/// Undo / Redo: 40 circle buttons, tooltip says what they do.
struct UndoRedo: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let u = m.undoTarget, r = m.redoStack.last
        HStack(spacing: 8) {
            circle("arrow.uturn.backward", enabled: u != nil && !m.busy, help: u.map { "Undo: \($0.label)" } ?? "Nothing to undo") { m.undo() }
            circle("arrow.uturn.forward", enabled: r != nil && !m.busy, help: r.map { "Redo: \($0.label)" } ?? "Nothing to redo") { m.redo() }
        }
        .padding(.top, 4)
    }

    private func circle(_ symbol: String, enabled: Bool, help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? C3.text : C3.secondary.opacity(0.5))
                .frame(width: 40, height: 40)
                .background(Circle().fill(C3.surface))
                .overlay(Circle().strokeBorder(C3.line))
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .help(help)
    }
}
