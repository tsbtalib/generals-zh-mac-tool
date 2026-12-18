#!/bin/bash
# Builds "Generals Zero Hour Installer.pkg":
#   /Applications/Generals Zero Hour.app        (GeneralsX engine, native Apple Silicon)
#   /Applications/Generals ZeroHour Tool.app    (native SwiftUI tool, Classic 3 design)
#   ~/GeneralsX/GeneralsZH + ~/GeneralsX/Generals  (game files, Agent Mod included)
#
# Inputs (edit if they move):
#   GAME_SRC   folder holding GeneralsZH/ and Generals/ game files
#   GX_APP     the GeneralsXZH.app from the GeneralsX release
#   VERSION    bump it for every new installer (shown in the installer and the tool)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
GAME_SRC="${GAME_SRC:-$HOME/GeneralsX}"
GX_APP="${GX_APP:-/Applications/Generals Zero Hour.app}"
OUT="$HERE/dist"
B="$HERE/build"
VERSION="${VERSION:-1.1}"

GAME_APP_NAME="Generals Zero Hour.app"
TOOL_APP_NAME="Generals ZeroHour Tool.app"

step() { printf '\n==> %s\n' "$*"; }

for need in "$GAME_SRC/GeneralsZH/INIZH.big" "$GAME_SRC/Generals/INI.big" "$GX_APP/Contents/MacOS/run.sh"; do
    [[ -e "$need" ]] || { echo "Missing: $need"; exit 1; }
done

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

# ---------------------------------------------------------------- game app
step "Game app ($GAME_APP_NAME)"
GAPP="$B/root/Applications/$GAME_APP_NAME"
ditto "$GX_APP" "$GAPP"
cp "$B/icons/game.icns" "$GAPP/Contents/Resources/AppIcon.icns"
plutil -replace CFBundleIconFile -string "AppIcon" "$GAPP/Contents/Info.plist"
plutil -replace CFBundleName -string "Generals Zero Hour" "$GAPP/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string "Generals Zero Hour" "$GAPP/Contents/Info.plist"
# Live Game helper (cash +10,000 from the tool): loaded into the game by run.sh
clang -O2 -dynamiclib -arch arm64 -o "$GAPP/Contents/Resources/lib/libgzh_live.dylib" "$HERE/live/gzh_live.c"
if ! grep -q libgzh_live "$GAPP/Contents/MacOS/run.sh"; then
    /usr/bin/sed -i '' 's|^# GeneralsX @bugfix fbraz3 20/03/2026 DXVK requires|# Generals ZeroHour Tool: Live Game helper (single-player cash, refused online)\
if [[ -f "${LIB_DIR}/libgzh_live.dylib" ]]; then export DYLD_INSERT_LIBRARIES="${DYLD_INSERT_LIBRARIES:+${DYLD_INSERT_LIBRARIES}:}${LIB_DIR}/libgzh_live.dylib"; fi\
\
# GeneralsX @bugfix fbraz3 20/03/2026 DXVK requires|' "$GAPP/Contents/MacOS/run.sh"
fi
grep -q libgzh_live "$GAPP/Contents/MacOS/run.sh" || { echo "run.sh hook failed"; exit 1; }
xattr -cr "$GAPP"
codesign --force --deep --sign - "$GAPP" >/dev/null 2>&1 || echo "   (ad-hoc signing skipped)"

# ---------------------------------------------------------------- tool app
TAPP="$B/root/Applications/$TOOL_APP_NAME"
"$HERE/scripts/make_tool_app.sh" "$TAPP" "$VERSION"

# ---------------------------------------------------------------- game files
# Staged in a shared folder, then moved into the user's ~/GeneralsX by postinstall
# (an installer package cannot target a home folder directly).
step "Game files"
STAGE="$B/root/Users/Shared/.GeneralsX-install"
mkdir -p "$STAGE"
for g in GeneralsZH Generals; do
    rsync -a --exclude 'generalsx.big' --exclude 'Data/INI/GameData.ini' --exclude '.DS_Store' \
          "$GAME_SRC/$g/" "$STAGE/$g/"
done
du -sh "$STAGE"

cat > "$B/scripts/postinstall" <<'SH'
#!/bin/bash
# Move the game files into the logged-in user's ~/GeneralsX and hand them over to that user.
STAGE="/Users/Shared/.GeneralsX-install"
U="$(stat -f%Su /dev/console)"
if [[ -z "$U" || "$U" == "root" ]]; then U="${USER:-}"; fi
H="$(dscl . -read "/Users/$U" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
[[ -d "$H" ]] || { echo "No home folder for $U"; exit 1; }
DEST="$H/GeneralsX"
mkdir -p "$DEST"
for g in GeneralsZH Generals; do
    [[ -d "$STAGE/$g" ]] || continue
    if [[ -d "$DEST/$g" ]]; then
        ditto "$STAGE/$g" "$DEST/$g"          # update in place, keep the user's extra files (zoom fix, mods)
        rm -rf "$STAGE/$g"
    else
        mv "$STAGE/$g" "$DEST/$g"
    fi
done
chown -R "$U":staff "$DEST"
rm -rf "$STAGE"
exit 0
SH
chmod +x "$B/scripts/postinstall"

# ---------------------------------------------------------------- package
step "Package"
# Apps must land exactly in /Applications - never "relocated" onto an older copy with the same ID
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
         --identifier local.generals.zerohour --version "$VERSION" --install-location / \
         "$B/pkg/GeneralsZeroHour.pkg"

cat > "$B/pkg/welcome.html" <<'HTML'
<html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark"></head><body style="font-family:-apple-system,Helvetica;font-size:13px">
<h2>Command &amp; Conquer Generals &ndash; Zero Hour &middot; version VERSION_HERE</h2>
<p style="background:rgba(89,158,242,0.16);border:1px solid rgba(89,158,242,0.45);padding:8px 10px;border-radius:8px"><b>Already installed?</b> This updates it in place. Your saves, settings, maps and zoom fix are kept, and no second copy is made.</p>
<p>This installs:</p>
<ul>
<li><b>Generals Zero Hour</b> &ndash; the game (native Apple Silicon, GeneralsX engine, Agent Mod included)</li>
<li><b>Generals ZeroHour Tool</b> &ndash; sharp picture, zoom, performance, saves, map packs, Live Game cash, backups</li>
<li>Game files (about 2&nbsp;GB) into <b>~/GeneralsX</b> of the user installing it</li>
</ul>
<p>Both apps appear in Launchpad and the Applications folder.</p>
</body></html>
HTML
/usr/bin/sed -i '' "s/VERSION_HERE/$VERSION/" "$B/pkg/welcome.html"
cat > "$B/pkg/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Generals Zero Hour $VERSION</title>
  <welcome file="welcome.html" mime-type="text/html"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <domains enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="15.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" title="Generals Zero Hour"><pkg-ref id="local.generals.zerohour"/></choice>
  <pkg-ref id="local.generals.zerohour" version="$VERSION" onConclusion="none">GeneralsZeroHour.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$B/pkg/distribution.xml" --resources "$B/pkg" --package-path "$B/pkg" \
             "$OUT/Generals Zero Hour Installer.pkg"
ls -lh "$OUT"
step "Done: $OUT/Generals Zero Hour Installer.pkg"
