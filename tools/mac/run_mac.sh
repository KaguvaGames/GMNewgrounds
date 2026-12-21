#!/bin/bash
# Builds the demo with Igor on macOS and runs its self-test (run it ON the Mac; remote_mac.sh does it from Windows).
#   bash tools/mac/run_mac.sh [gateway=http://127.0.0.1:18950/gateway_v3.php] [seconds=400]
# Needs someone logged in at the Mac: the game opens a window, started through `open` (a GUI app started straight from SSH crashes).
set -u
GW="${1:-http://127.0.0.1:18950/gateway_v3.php}"; SECS="${2:-400}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"; WORK=/tmp/gmnewgrounds_mac; OUT="$WORK/out"
rm -rf "$WORK"; mkdir -p "$WORK/bin" "$OUT"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
rsync -a "$REPO/source/GMNewgrounds_gml/" "$WORK/project/"
echo "building with $(basename "$RT") ..."
( cd "$WORK" && "$RT/bin/igor/osx/arm64/Igor" -j=4 "--project=$WORK/project/GMNewgrounds.yyp" "--rp=$RT" "--uf=$UF" "--cache=$WORK/cache" \
  "--temp=$WORK/temp" "--of=$WORK/bin/game.ios" "--tf=$WORK/bin/game.zip" -r=VM -- mac PackageZip ) > "$OUT/igor.log" 2>&1
if [ -f "$WORK/bin/game.zip" ]; then (cd "$WORK/bin" && mkdir zipx && cd zipx && unzip -q ../game.zip); GAME="$WORK/bin/zipx/assets"; else GAME="$WORK/bin/assets"; fi
if [ ! -f "$GAME/game.ios" ]; then echo "COMPILE FAILED"; grep -i "error" "$OUT/igor.log" | head -30; tail -20 "$OUT/igor.log"; exit 1; fi
echo "build ok"
xattr -cr "$GAME"
# Igor's .app step stops at code signing over SSH; run the YoYo Runner on the built game.ios, as the IDE does
open -n -W -a "$RT/mac/YoYo Runner.app" --env NEWGROUNDS_AUTOTEST=1 --env "NEWGROUNDS_TEST_GATEWAY=$GW" \
  --stdout "$OUT/runner.log" --stderr "$OUT/runner.log" --args -game "$GAME/game.ios" &
P=$!; T=0
while kill -0 $P 2>/dev/null && [ $T -lt "$SECS" ]; do sleep 1; T=$((T + 1)); done
if kill -0 $P 2>/dev/null; then echo "TIMEOUT"; pkill -f "game $GAME/game.ios"; fi
grep -iE -A 14 "ERROR in|GMNewgrounds\] (a callback|reading)|exception" "$OUT/runner.log" | head -60
