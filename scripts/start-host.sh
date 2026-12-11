#!/usr/bin/env bash
# Host mode (no Docker): ensure adb, then serve REA's MCP (with ADB tools) to
# ARTEX as a remote SSE endpoint. Best choice on Windows/macOS where Docker
# cannot pass a USB device. Requires: node/npx.
#
# AUTHORIZED TESTING ONLY. See README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT="${MCP_PORT:-8750}"
REA_VERSION="${REA_VERSION:-6.8.0}"
SG_VERSION="${SUPERGATEWAY_VERSION:-4.4.0}"

echo ">> ensuring platform-tools (adb) ..."
./scripts/fetch-sdk.sh --only platform-tools
export PATH="$(cd sdk/platform-tools && pwd):$PATH"

./scripts/check-device.sh || echo "(no device yet — connect and authorize one before running a task)"

echo ">> starting REA + ADB MCP at http://127.0.0.1:$PORT/sse"
echo "   register that URL in ARTEX (transport: sse) and bind it to your mobile agent."
exec npx -y supergateway@"$SG_VERSION" \
  --stdio "npx -y -p rea-agents@$REA_VERSION rea mcp" \
  --port "$PORT" --host 127.0.0.1 \
  --outputTransport sse --ssePath /sse --messagePath /message
