#!/bin/bash
# Builds "Generals Zero Hour Setup.pkg", the shareable one-click installer:
#   /Applications/Generals Zero Hour.app      GeneralsX engine (GPL-3, https://github.com/fbraz3/GeneralsX)
#   /Applications/Generals ZeroHour Tool.app  this tool; on first run it finds the player's own game files
# NO game files are included. Players bring their own copy (Steam / EA app / Windows PC).
#
#   GX_APP   a GeneralsX Zero Hour .app (from the GeneralsX releases)
#   VERSION  shown in the installer and the tool
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
GX_APP="${GX_APP:-/Applications/Generals Zero Hour.app}"
VERSION="${VERSION:-1.2}"
OUT="$HERE/dist"
B="$HERE/build"
GAME_APP_NAME="Generals Zero Hour.app"
TOOL_APP_NAME="Generals ZeroHour Tool.app"
step() { printf '\n==> %s\n' "$*"; }

[[ -f "$GX_APP/Contents/MacOS/run.sh" ]] || { echo "GeneralsX app not found: $GX_APP"; exit 1; }
rm -rf "$B/root" "$B/scripts" "$B/pkg" && mkdir -p "$B/root/Applications" "$B/scripts" "$B/pkg" "$OUT"

# ---------------------------------------------------------------- icons
if [[ ! -f "$B/icons/game.icns" || ! -f "$B/icons/tool.icns" ]]; then
    step "Icons"
    mkdir -p "$B/icons" && cd "$B/icons"
    swiftc -O "$HERE/scripts/make_icon.swift" -o make_icon
    BASE="$GX_APP/Contents/Resources/generalsx-zh_icon.png"
    ./make_icon "$BASE" game.png && ./make_icon "$BASE" tool.png badge
    for n in game tool; do
        rm -rf $n.iconset && mkdir $n.iconset
        for s in 16 32 128 256 512; do
            sips -z $s $s $n.png --out $n.iconset/icon_${s}x${s}.png >/dev/null
            sips -z $((s*2)) $((s*2)) $n.png --out $n.iconset/icon_${s}x${s}@2x.png >/dev/null
        done
        iconutil -c icns $n.iconset -o $n.icns
    done
    cd "$HERE"
fi

# ---------------------------------------------------------------- game app (engine only)
step "Game app"
GAPP="$B/root/Applications/$GAME_APP_NAME"
ditto "$GX_APP" "$GAPP"
cp "$B/icons/game.icns" "$GAPP/Contents/Resources/AppIcon.icns"
plutil -replace CFBundleIconFile -string "AppIcon" "$GAPP/Contents/Info.plist"
plutil -replace CFBundleName -string "Generals Zero Hour" "$GAPP/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string "Generals Zero Hour" "$GAPP/Contents/Info.plist"
mkdir -p "$GAPP/Contents/Resources/lib"
clang -O2 -dynamiclib -arch arm64 -o "$GAPP/Contents/Resources/lib/libgzh_live.dylib" "$HERE/live/gzh_live.c"
"$HERE/scripts/enable_live_game.sh" "$GAPP" "$GAPP/Contents/Resources/lib/libgzh_live.dylib" >/dev/null

# ---------------------------------------------------------------- tool app
step "Tool app"
"$HERE/scripts/make_tool_app.sh" "$B/root/Applications/$TOOL_APP_NAME" "$VERSION"

# Safety: refuse to package any game data
if find "$B/root" -iname "*.big" -not -path "*/Contents/Resources/generalsx.big" | grep -q .; then
    echo "Game files found in the package, stopping"; exit 1
fi

# ---------------------------------------------------------------- postinstall: open the tool for the user
cat > "$B/scripts/postinstall" <<'SH'
#!/bin/bash
U="$(stat -f%Su /dev/console)"
if [[ -n "$U" && "$U" != "root" ]]; then
    launchctl asuser "$(id -u "$U")" sudo -u "$U" open -a "/Applications/Generals ZeroHour Tool.app" || true
fi
exit 0
SH
chmod +x "$B/scripts/postinstall"

# ---------------------------------------------------------------- package
step "Package"
pkgbuild --analyze --root "$B/root" "$B/components.plist" >/dev/null
i=0
while /usr/libexec/PlistBuddy -c "Print :$i" "$B/components.plist" >/dev/null 2>&1; do
    for kv in "BundleIsRelocatable bool false" "BundleIsVersionChecked bool false" "BundleOverwriteAction string upgrade"; do
        set -- $kv
        /usr/libexec/PlistBuddy -c "Delete :$i:$1" "$B/components.plist" >/dev/null 2>&1 || true
        /usr/libexec/PlistBuddy -c "Add :$i:$1 $2 $3" "$B/components.plist"
    done
    i=$((i + 1))
done
pkgbuild --root "$B/root" --component-plist "$B/components.plist" --scripts "$B/scripts" \
         --identifier local.generals.zerohour.setup --version "$VERSION" --install-location / \
         "$B/pkg/GeneralsZeroHourSetup.pkg" >/dev/null

cat > "$B/pkg/welcome.html" <<HTML
<html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark"></head><body style="font-family:-apple-system,Helvetica;font-size:13px">
<h2>🎖️ Generals – Zero Hour for Mac · v$VERSION</h2>
<p>This installs two apps:</p>
<ul>
<li><b>Generals Zero Hour</b>: the game engine (native Apple Silicon, <a href="https://github.com/fbraz3/GeneralsX">GeneralsX</a>)</li>
<li><b>Generals ZeroHour Tool</b>: sets everything up, including resolution, zoom, performance, saves, maps and backups</li>
</ul>
<p style="background:rgba(242,180,89,0.16);border:1px solid rgba(242,180,89,0.45);padding:8px 10px;border-radius:8px">🎮 <b>You need your own copy of the game</b> (C&amp;C Generals + Zero Hour, from Steam, the EA app or a Windows PC). After installing, the Tool opens and finds it for you.</p>
</body></html>
HTML
cat > "$B/pkg/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Generals Zero Hour for Mac $VERSION</title>
  <welcome file="welcome.html" mime-type="text/html"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="15.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" title="Generals Zero Hour"><pkg-ref id="local.generals.zerohour.setup"/></choice>
  <pkg-ref id="local.generals.zerohour.setup" version="$VERSION" onConclusion="none">GeneralsZeroHourSetup.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$B/pkg/distribution.xml" --resources "$B/pkg" --package-path "$B/pkg" \
             "$OUT/Generals Zero Hour Setup v$VERSION.pkg" >/dev/null
rm -rf "$B/root" "$B/pkg" "$B/scripts"
ls -lh "$OUT"/*.pkg
step "Done"
