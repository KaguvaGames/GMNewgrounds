#!/bin/bash
# Builds the demo with its self-test for the iOS SIMULATOR and runs it there. Never touches a real device: it makes a simulator of its own,
# "gmnewgrounds_sim", and removes it again. The pretend gateway must listen on this Mac, port 18950.
#     bash tools/mac/run_ios_sim.sh [work folder] [BUILD_ONLY]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; N=GMNewgrounds; B=com.kaguva.gmnewgrounds; W="${1:-/tmp/gmnewgrounds_ios}"; OUT="$W/out"; NAME=gmnewgrounds_sim
APP="$W/$N.app"
if [ "${2:-}" != RUN_ONLY ]; then
    RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
    UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
    rm -rf "${W:?}"; mkdir -p "$W/proj/datafiles" "$OUT"; cp -R "$ROOT/source/GMNewgrounds_gml/." "$W/proj/"
    printf 'autotest=1' > "$W/proj/datafiles/demo_switches.txt"
    perl -0pi -e 's/"IncludedFiles":\[/"IncludedFiles":[\n    {"\$GMIncludedFile":"","%Name":"demo_switches.txt","CopyToMask":-1,"filePath":"datafiles","name":"demo_switches.txt","resourceType":"GMIncludedFile","resourceVersion":"2.0",},/' "$W/proj/$N.yyp"
    (cd "$W" && "$RT/bin/igor/osx/arm64/Igor" -j=4 "--project=$W/proj/$N.yyp" --config=Default "--rp=$RT" "--uf=$UF" "--cache=$W/cache" "--temp=$W/temp" \
        "--of=$W/bin/game.ios" "--tf=$W/bin/$N.ipa" -r=VM -- ios Package > "$OUT/igor.log" 2>&1)
    X="$W/bin/$N"; [ -d "$X/$N.xcodeproj" ] || { echo "NO XCODE PROJECT"; grep -i error "$OUT/igor.log" | head -20; exit 1; }
    (cd "$X" && xcodebuild -jobs 4 -project "$N.xcodeproj" -scheme "$N" -configuration Release -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
        -derivedDataPath "$W/dd" CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=15.0 build > "$OUT/xcodebuild.log" 2>&1)
    grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild.log" || { echo "XCODEBUILD FAILED"; grep -E "error:" "$OUT/xcodebuild.log" | sort -u | head; exit 1; }
    cp -R "$W/dd/Build/Products/Release-iphonesimulator/$N.app" "$W/"; rm -rf "${W:?}/dd" "$W/cache" "$W/temp" "$W/bin" "$W/proj"
    # GameMaker 2024.14 doesn't use UIKit scenes, and iOS 27 stops apps linked with its SDK that don't: for this test, say SDK 18
    lipo -info "$APP/$N" | grep -q x86_64 && lipo -thin arm64 "$APP/$N" -output "$APP/$N.t" && mv "$APP/$N.t" "$APP/$N"
    vtool -set-build-version 7 15.0 18.0 -replace -output "$APP/$N.t" "$APP/$N" 2>/dev/null && mv "$APP/$N.t" "$APP/$N"
    chmod +x "$APP/$N"; codesign -f -s - --deep "$APP" 2>/dev/null; echo "build ok"
fi
[ "${2:-}" = BUILD_ONLY ] && exit 0
RTI=$(xcrun simctl list runtimes | grep -E "^iOS " | grep -v unavailable | tail -1 | sed -E 's/.* - (com\.apple\.[^ ]+).*/\1/')
TYPE=$(xcrun simctl list devicetypes | grep -E "^iPhone 17 \(" | head -1 | sed -E 's/.*\((com\.apple\.[^)]+)\).*/\1/')
[ -n "$TYPE" ] || TYPE=$(xcrun simctl list devicetypes | grep -E "^iPhone 1[5-9] \(" | tail -1 | sed -E 's/.*\((com\.apple\.[^)]+)\).*/\1/')
U=$(xcrun simctl create "$NAME" "$TYPE" "$RTI"); trap 'xcrun simctl shutdown "$U" 2>/dev/null; xcrun simctl delete "$U" 2>/dev/null' EXIT
xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b > /dev/null 2>&1
xcrun simctl install "$U" "$APP" || { echo "INSTALL FAILED"; exit 1; }
xcrun simctl launch --console-pty "$U" "$B" > "$OUT/console.log" 2>&1 &
L=$!
# game_end doesn't close an iOS app: wait for the RESULT line on its console
for i in $(seq 1 "${TURNS:-300}"); do sleep 2; grep -q "RESULT=" "$OUT/console.log" && { sleep 3; break; }; kill -0 $L 2>/dev/null || break; done
xcrun simctl io "$U" screenshot "$OUT/shot.png" > /dev/null 2>&1
xcrun simctl terminate "$U" "$B" 2>/dev/null; kill $L 2>/dev/null
grep -iE -A 14 "ERROR in|GMNewgrounds\] (a callback|reading)|exception" "$OUT/console.log" | head -40
grep -q "RESULT=" "$OUT/console.log" || { echo "NO RESULT"; grep -v "no flip" "$OUT/console.log" | tail -40; }
