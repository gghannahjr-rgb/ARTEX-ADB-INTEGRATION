#!/usr/bin/env bash
# Verify adb sees an AUTHORIZED device before you start a test run.
set -euo pipefail
ADB="${ADB:-adb}"
command -v "$ADB" >/dev/null 2>&1 || { echo "adb not on PATH. Run scripts/fetch-sdk.sh, then add sdk/platform-tools to PATH."; exit 1; }
"$ADB" start-server >/dev/null 2>&1 || true
echo "Devices visible to adb:"; "$ADB" devices -l
echo
if "$ADB" devices | awk 'NR>1 && $2=="device"{f=1} END{exit !f}'; then
  echo "OK: at least one authorized device is connected."
elif "$ADB" devices | grep -q "unauthorized"; then
  echo "A device is attached but UNAUTHORIZED. On the phone, accept the 'Allow USB debugging?' prompt, then re-run."
  exit 1
else
  echo "No device. Enable Developer options + USB debugging, connect, and accept the prompt."
  echo "Wireless: 'adb connect <DEVICE_IP>:5555' after enabling wireless debugging."
  exit 1
fi
