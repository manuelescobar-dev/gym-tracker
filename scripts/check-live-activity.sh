#!/bin/sh
# Checks on a real iPhone that iOS accepts Live Activity updates while the app is in the
# background. The simulator doesn't enforce Apple's rules here, so only a device can.
#
# Needs: a Debug build installed, the phone unlocked and connected, Health access allowed once.
# Usage: scripts/check-live-activity.sh <device-udid>
set -eu
DEVICE="${1:?usage: $0 <device-udid>}"
LOG="$(mktemp)"

# Start a routine, then open Settings so Gym Tracker goes to the background.
xcrun devicectl device process launch --device "$DEVICE" --console --terminate-existing \
  dev.manuelescobar.GymTracker -- -autostart >"$LOG" 2>&1 &
CONSOLE=$!
sleep 8
xcrun devicectl device process launch --device "$DEVICE" com.apple.Preferences >/dev/null 2>&1
sleep 38   # past the default countdown + warmup, into the first set
kill "$CONSOLE" 2>/dev/null || true

grep -o 'LiveActivityCheck.*' "$LOG" || { echo "FAIL: no Live Activity updates logged"; exit 1; }
if grep -q 'accepted=false' "$LOG"; then
  echo "FAIL: iOS refused a Live Activity update in the background"
  exit 1
fi
grep -q 'LiveActivityCheck sent=exercise.*accepted=true' "$LOG" \
  || { echo "FAIL: never reached the first set"; exit 1; }
echo "PASS: background updates accepted through warmup into the first set"
