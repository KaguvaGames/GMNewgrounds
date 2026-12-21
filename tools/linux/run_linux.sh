#!/bin/bash
# Runs the self-test of a Linux build on a Linux machine with a desktop (the pretend gateway must be listening):
#   bash tools/linux/run_linux.sh <folder with the runner GMNewgrounds and assets/> [gateway=http://127.0.0.1:18950/gateway_v3.php] [seconds=900]
set -u
D="$(cd "${1:?folder}" && pwd)"; export DISPLAY="${DISPLAY:-:0}" NEWGROUNDS_AUTOTEST=1
export NEWGROUNDS_TEST_GATEWAY="${2:-http://127.0.0.1:18950/gateway_v3.php}"
cd "$D" && timeout "${3:-900}" ./GMNewgrounds > runner.log 2>&1; echo "exit code $?"
grep -iE -A 14 "ERROR in|GMNewgrounds\] (a callback|reading)|exception" runner.log | head -40; grep "RESULT=" runner.log
