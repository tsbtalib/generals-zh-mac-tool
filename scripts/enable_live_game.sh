#!/bin/bash
# enable_live_game.sh [path to GeneralsX game .app] [path to libgzh_live.dylib]
# Adds the Live Game helper (single-player cash, refused online) to your GeneralsX app,
# so the Generals ZeroHour Tool can talk to the running game.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
GAPP="${1:-/Applications/Generals Zero Hour.app}"
LIB="${2:-$HERE/libgzh_live.dylib}"
[[ -d "$GAPP" ]] || GAPP="/Applications/GeneralsXZH.app"
RUN="$GAPP/Contents/MacOS/run.sh"

[[ -f "$RUN" ]] || { echo "GeneralsX game app not found. Pass its path: $0 \"/Applications/YourGame.app\""; exit 1; }
if [[ ! -f "$LIB" ]]; then
    SRC="$HERE/../live/gzh_live.c"
    [[ -f "$SRC" ]] || { echo "libgzh_live.dylib not found next to this script"; exit 1; }
    LIB="$(mktemp -d)/libgzh_live.dylib"
    clang -O2 -dynamiclib -arch arm64 -o "$LIB" "$SRC"
fi

mkdir -p "$GAPP/Contents/Resources/lib"
[[ "$LIB" -ef "$GAPP/Contents/Resources/lib/libgzh_live.dylib" ]] || cp "$LIB" "$GAPP/Contents/Resources/lib/libgzh_live.dylib"
if ! grep -q libgzh_live "$RUN"; then
    /usr/bin/sed -i '' 's|^# GeneralsX @bugfix fbraz3 20/03/2026 DXVK requires|# Generals ZeroHour Tool: Live Game helper (single-player cash, refused online)\
if [[ -f "${LIB_DIR}/libgzh_live.dylib" ]]; then export DYLD_INSERT_LIBRARIES="${DYLD_INSERT_LIBRARIES:+${DYLD_INSERT_LIBRARIES}:}${LIB_DIR}/libgzh_live.dylib"; fi\
\
# GeneralsX @bugfix fbraz3 20/03/2026 DXVK requires|' "$RUN"
fi
grep -q libgzh_live "$RUN" || { echo "Couldn't hook run.sh (your GeneralsX version may differ)"; exit 1; }
xattr -cr "$GAPP"
codesign --force --deep --sign - "$GAPP" >/dev/null 2>&1 || true
echo "✅ Live Game enabled. Start a skirmish, then open the tool's Live Game page."
