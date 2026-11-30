#!/bin/zsh
# Screenshot scripted scenes on a simulator without rebuilding between them.
# Usage: tool/sim_shots.sh <sim-udid> <out-dir> <scene> [<scene>...]
# Each scene is "name" or "name:seconds" (default wait 4s). Needs a debug
# simulator build at build/ios/iphonesimulator/Runner.app. Use a throwaway
# simulator, never one you use day to day.
set -e
sim=$1; out=$2; shift 2
app=build/ios/iphonesimulator/Runner.app
bundle=dev.ryansalim.fiftyTwo
mkdir -p "$out"
xcrun simctl install "$sim" "$app"
xcrun simctl status_bar "$sim" override --time 9:41 --batteryState charged --batteryLevel 100 >/dev/null 2>&1 || true
data=$(xcrun simctl get_app_container "$sim" "$bundle" data)
mkdir -p "$data/tmp"
for s in "$@"; do
  name=${s%%:*}; wait=4
  [[ "$s" == *:* ]] && wait=${s##*:}
  xcrun simctl terminate "$sim" "$bundle" >/dev/null 2>&1 || true
  printf 'scene=%s\ndate=2026-11-30\n' "$name" > "$data/tmp/launch.txt"
  xcrun simctl launch "$sim" "$bundle" >/dev/null
  sleep "$wait"
  xcrun simctl io "$sim" screenshot --type=png "$out/$name.png" >/dev/null 2>&1
  echo "shot $name"
done
rm -f "$data/tmp/launch.txt"
xcrun simctl terminate "$sim" "$bundle" >/dev/null 2>&1 || true
