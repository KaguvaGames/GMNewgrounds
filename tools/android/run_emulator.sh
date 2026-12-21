#!/bin/bash
# Runs the self-test APK (tools/android/apk.ps1 -Autotest) on a running Android emulator, then removes it.
#   bash tools/android/run_emulator.sh <apk> [folder for log.txt and shot.png] [emulator=emulator-5554] [seconds=900]
# The pretend gateway must listen on this computer, port 18950: "adb reverse" makes it 127.0.0.1:18950 on the emulator too.
set -u
APK="${1:?apk}"; OUT="${2:-/tmp/gmnewgrounds_android}"; S="${3:-emulator-5554}"; SECS="${4:-900}"; P=com.kaguva.gmnewgrounds
case "$S" in emulator-*) ;; *) echo "only an emulator, not $S"; exit 2;; esac
A="${ADB:-adb} -s $S"; mkdir -p "$OUT"
$A reverse tcp:18950 tcp:18950 || exit 1
$A uninstall $P > /dev/null 2>&1
$A install -r -g "$APK" 2>&1 | tail -1
$A logcat -G 4M; $A logcat -c
$A shell am start -W -n "$P/$P.RunnerActivity" 2>&1 | grep -E "Status|Error"
T=0; R="time limit"
while [ $T -lt "$SECS" ]; do
    sleep 3; T=$((T + 3))
    $A logcat -d > "$OUT/log.txt" 2>/dev/null
    grep -q "RESULT=" "$OUT/log.txt" && { R="result"; sleep 3; break; }
    $A shell pidof $P > /dev/null || { R="the app closed"; break; }
done
$A exec-out screencap -p > "$OUT/shot.png"; $A logcat -d > "$OUT/log.txt"
echo "end after $T s: $R"
grep -E "FATAL|AndroidRuntime|signal [0-9]+ \(SIG|dlopen failed|GMNewgrounds\] (a callback|reading)" "$OUT/log.txt" | head
$A shell am force-stop $P; $A uninstall $P > /dev/null; $A reverse --remove tcp:18950
