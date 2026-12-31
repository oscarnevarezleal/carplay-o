#!/bin/bash
# Drives the app in a simulator and saves what it shows.
set -euo pipefail
APP=build/Build/Products/Debug-iphonesimulator/DashO.app
ID=com.example.DashO
mkdir -p screenshots
DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = [d for r, l in sorted(json.load(sys.stdin)["devices"].items()) if "iOS" in r for d in l]
print([d["udid"] for d in devices if d["name"].startswith("iPhone") and "Pro" in d["name"]][-1])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b >/dev/null
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl privacy "$DEVICE" grant location "$ID"
xcrun simctl location "$DEVICE" set 37.3349,-122.0090

shot() {
  local name=$1 wait=$2; shift 2
  xcrun simctl launch --terminate-running-process "$DEVICE" "$ID" "$@"
  sleep "$wait"
  xcrun simctl io "$DEVICE" screenshot "screenshots/$name.png"
  # A crash would leave the Home Screen in the picture.
  local running; running=$(xcrun simctl spawn "$DEVICE" launchctl list)
  [[ $running == *"$ID"* ]] || { echo "::error::$name: app is not running"; exit 1; }
}
shot dashboard 25
shot settings 8 -openSheet settings
shot search 8 -openSheet search

# A simulated drive, on a bright background with the widgets rearranged.
settings='{"background":{"preset":{"_0":"sunset"}},"mapOnRight":true,"widgets":[
  {"kind":"speed","isWide":false,"isVisible":true},{"kind":"compass","isWide":false,"isVisible":true},
  {"kind":"music","isWide":true,"isVisible":true},{"kind":"trip","isWide":true,"isVisible":true}]}'
xcrun simctl location "$DEVICE" start --speed=15 --interval=1 \
  37.33239,-122.00591 37.32310,-122.00649 37.32297,-122.03215
shot driving 30 -demoDestination "37.3230,-122.0322,Cupertino" \
  -dashSettings "<$(printf %s "$settings" | xxd -p | tr -d '\n')>"
