<#  Verify adb sees an AUTHORIZED device before a test run. #>
$ErrorActionPreference = "Stop"
$adb = if ($env:ADB) { $env:ADB } else { "adb" }
if (-not (Get-Command $adb -ErrorAction SilentlyContinue)) {
  Write-Host "adb not on PATH. Run scripts\fetch-sdk.ps1, then add sdk\platform-tools to PATH."; exit 1
}
& $adb start-server | Out-Null
Write-Host "Devices visible to adb:"
& $adb devices -l
$lines = (& $adb devices) | Select-Object -Skip 1
if ($lines -match "`tdevice") {
  Write-Host "`nOK: at least one authorized device is connected."
} elseif ($lines -match "unauthorized") {
  Write-Host "`nA device is attached but UNAUTHORIZED. Accept 'Allow USB debugging?' on the phone, then re-run."; exit 1
} else {
  Write-Host "`nNo device. Enable Developer options + USB debugging, connect, and accept the prompt."
  Write-Host "Wireless: 'adb connect <DEVICE_IP>:5555' after enabling wireless debugging."; exit 1
}
