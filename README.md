# 🎖️ Generals ZeroHour Tool for Mac

I wanted to play **C&C Generals: Zero Hour** on my M1 MacBook the same way I used to on Windows. It needed all the maps, a proper resolution and no messing with `.ini` files every time.

[GeneralsX](https://github.com/fbraz3/GeneralsX) already makes the game run natively on Apple Silicon (huge thanks to them 🙏). This is the small companion app I built around it to handle everything else.

---

## ⬇️ Download

Grab the latest from **[Releases](https://github.com/tsbtalib/generals-zh-mac-tool/releases/latest)**:

### 🎮 Easiest: one-click setup
**`Generals Zero Hour Setup v1.2.pkg`**: double-click it and you get the game engine ([GeneralsX](https://github.com/fbraz3/GeneralsX)) and this tool, with Live Game already turned on.

When the tool opens it says **"Let's find your game"**. Click **Find automatically** and it grabs your copy from Steam, CrossOver / Whisky, a USB drive or Downloads. Then **Best settings → Play**. That's it 🚀

> 🎮 You need your **own copy** of C&C Generals + Zero Hour (Steam / EA app / a Windows PC). No game files are included, and they never will be.

### 🧰 Already have GeneralsX?
- 📦 `GeneralsZH-Tool-mac-v1.2.zip`: just the tool. Unzip it and drag it to Applications.
- 💰 `GeneralsZH-LiveGame-helper-v1.1.zip`: optional, for the Live Game cash page. Run `./enable_live_game.sh`.

Needs an Apple Silicon Mac (M1 or newer). The setup `.pkg` needs macOS 15+, and the tool alone runs on macOS 13+.

> 🛡️ The app isn't notarized by Apple (yet), so the first time macOS will say it *"can't be opened"*. Go to **System Settings → Privacy & Security** and click **Open Anyway**. You only have to do it once.

---

## ✨ What it does

| | |
|---|---|
| 🏠 **Home** | One **Play** button and a **Best settings** button that sets everything up for your screen |
| 🖥️ **Display** | Picks your real pixel resolution. On Retina, 1440×900 *looks* like 360p, so use 2880×1800 |
| 🔍 **Camera zoom** | Lets you zoom out further than the game normally allows |
| ⚡ **Performance** | Presets for 8-player skirmishes so big battles don't lag |
| 💾 **Save games** | Browse, delete or import saves from a zip, a folder or loose `.sav` files |
| 🗺️ **Map packs** | Install custom map packs in one click and raise the map list limit to 1000 |
| 💰 **Live game** | Adds +10,000 cash in single-player and skirmish. It's **blocked online and on LAN**, so no ruining anyone's match 😅 |
| ⏪ **Backups** | Every change is backed up first, and you can restore with one click |
| 🎨 **Settings** | A few background colours, including one that follows the time of day |

It's a native **SwiftUI** app (macOS 13+), not a web wrapper.

---

## 📦 What's in here

```
app/        SwiftUI source of the tool
live/       tiny C helper for the Live Game cash feature
scripts/    icon maker, map pack repacker, app + installer builders
tool/assets map and save packs go here (empty, add your own)
build.sh    builds a full .pkg installer from your own game files
```

> ⚠️ **No game files are included, and none ever will be.** Generals is EA's game. You need your own copy (Steam / EA app / original discs).

---

## 🛠️ Build it

You need Xcode command line tools (`xcode-select --install`).

**Just the tool:**
```bash
cd app
swift build -c release
```

**The full installer** (game + tool in one `.pkg`):
```bash
GAME_SRC=~/GeneralsX GX_APP="/Applications/Generals Zero Hour.app" ./build.sh
```
`GAME_SRC` should hold your `GeneralsZH/` and `Generals/` folders. The `.pkg` ends up in `dist/` and it's only for **your own Macs**. Please don't share it, because it contains the game files.

**Live Game helper:**
```bash
clang -dynamiclib -o live/libgzh_live.dylib live/gzh_live.c
```

---

## 🤔 Notes from the trenches

- 📐 Always pick resolution in **real pixels**, never points.
- 🐢 If 8-player games lag, use the tool's Performance presets and **don't** change detail in the in-game menu, because it overrides them.
- 🗺️ With lots of custom maps installed, the game's map list cuts some off. The **Allow 1000** button fixes that.
- 🤖 Known issue: on some custom maps the AI just stands there when playing as a General faction. Official maps are fine. If you know why, PRs are very welcome!

---

## 🙌 Credits

- [GeneralsX](https://github.com/fbraz3/GeneralsX) for the native macOS port of the engine
- EA for releasing the Generals source code
- Everyone still making maps for this game in 2026 ❤️

## 📄 License

MIT for the code in this repo. See [LICENSE](LICENSE). Command & Conquer and Generals are trademarks of Electronic Arts. This project isn't affiliated with EA.
