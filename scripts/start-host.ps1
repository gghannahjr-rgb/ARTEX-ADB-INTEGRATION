<#
  Host mode (no Docker): ensure adb, then serve REA's MCP (with ADB tools) to
  ARTEX as a remote SSE endpoint. Best choice on Windows where Docker cannot
  pass a USB device. Requires: node/npx.
  AUTHORIZED TESTING ONLY. See README.md.
#>
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$Port = if ($env:MCP_PORT) { $env:MCP_PORT } else { "8750" }
$Rea  = if ($env:REA_VERSION) { $env:REA_VERSION } else { "6.8.0" }
$Sg   = if ($env:SUPERGATEWAY_VERSION) { $env:SUPERGATEWAY_VERSION } else { "4.4.0" }

Write-Host ">> ensuring platform-tools (adb) ..."
& .\scripts\fetch-sdk.ps1 -Only platform-tools
$env:PATH = (Resolve-Path ".\sdk\platform-tools").Path + ";" + $env:PATH

try { & .\scripts\check-device.ps1 } catch { Write-Host "(no device yet - connect and authorize one before running a task)" }

Write-Host ">> starting REA + ADB MCP at http://127.0.0.1:$Port/sse"
Write-Host "   register that URL in ARTEX (transport: sse) and bind it to your mobile agent."
& npx -y "supergateway@$Sg" --stdio "npx -y -p rea-agents@$Rea rea mcp" --port $Port --host 127.0.0.1 --outputTransport sse --ssePath /sse --messagePath /message
