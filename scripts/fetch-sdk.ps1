<#
  ARTEX-ADB-Integration - automated Android SDK / tooling downloader (Windows PowerShell).
  Reads config\toolsets.json and fetches every tool whose "enabled" is true.
  Requires: node, and PowerShell 5.1+ (Expand-Archive).

    .\scripts\fetch-sdk.ps1
    .\scripts\fetch-sdk.ps1 -Only cmdline-tools
    .\scripts\fetch-sdk.ps1 -List

  AUTHORIZED TESTING ONLY. Downloads official SDK/tooling; it does not touch any device.
#>
param(
  [string]$Manifest = "config\toolsets.json",
  [string]$Only = "",
  [switch]$List
)
$ErrorActionPreference = "Stop"
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Error "node is required"; exit 1 }
if (-not (Test-Path $Manifest)) { Write-Error "manifest not found: $Manifest"; exit 1 }
$OS = "windows"

function M-Global($key) { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));const v=m[process.argv[2]];if(v==null)process.exit(0);console.log(typeof v==="object"?JSON.stringify(v):v);' $Manifest $key }
function M-Enabled() { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));for(const[k,v]of Object.entries(m.tools||{})){if(v.enabled)console.log(k);}' $Manifest }
function M-Field($name, [string[]]$path) { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));let v=m.tools[process.argv[2]];for(const k of process.argv.slice(3))v=(v==null?undefined:v[k]);if(v==null)process.exit(0);console.log(typeof v==="object"?JSON.stringify(v):v);' $Manifest $name @path }

if ($List) {
  Write-Host "Manifest: $Manifest   (OS=$OS)`n"
  node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));for(const[k,v]of Object.entries(m.tools||{}))console.log((v.enabled?"[on] ":"[off] ")+k+" - "+(v.description||""));' $Manifest
  exit 0
}

$InstallDir = if ($env:INSTALL_DIR) { $env:INSTALL_DIR } else { $g = (M-Global "install_dir"); if ($g) { $g } else { "sdk" } }
$CacheDir   = if ($env:CACHE_DIR)   { $env:CACHE_DIR }   else { $g = (M-Global "cache_dir");   if ($g) { $g } else { ".sdk-cache" } }
New-Item -ItemType Directory -Force -Path $InstallDir, $CacheDir | Out-Null
Write-Host ">> install dir: $InstallDir"
Write-Host ">> cache dir:   $CacheDir"

function Download($url, $dest) {
  Write-Host "   downloading $(Split-Path $dest -Leaf)"
  Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
}

function Do-GoogleZip($name) {
  $url = M-Field $name @("url", $OS)
  if (-not $url) { Write-Host "   (no $OS url for $name; skipping)"; return }
  $dest = Join-Path $CacheDir "$name.zip"
  Download $url $dest
  Write-Host "   extracting into $InstallDir"
  Expand-Archive -Path $dest -DestinationPath $InstallDir -Force
  $vcmd = M-Field $name @("verify_cmd")
  if ($vcmd) { Write-Host "   (run '$vcmd' after adding bin dir to PATH)" }
}

function Do-GithubAsset($name) {
  $oso = M-Field $name @("os_only")
  if ($oso -and ($oso -notmatch "`"$OS`"")) { Write-Host "   ($name marked for other OS; skipping)"; return }
  $repo = M-Field $name @("repo"); $ver = M-Field $name @("version")
  $asset = M-Field $name @("asset"); $sub = M-Field $name @("bin_subdir")
  $out = Join-Path $InstallDir $sub; New-Item -ItemType Directory -Force -Path $out | Out-Null
  $url = "https://github.com/$repo/releases/download/v$ver/$asset"
  $dest = Join-Path $CacheDir $asset
  Download $url $dest
  if ($asset -like "*.zip") { Expand-Archive -Path $dest -DestinationPath $out -Force } else { Copy-Item $dest $out }
  Write-Host "   installed $name -> $out"
}

function Do-Sdkmanager($name) {
  $sm = Join-Path $InstallDir "cmdline-tools\bin\sdkmanager.bat"
  if (-not (Test-Path $sm)) { Write-Host "   NOTE: enable 'cmdline-tools' first, then re-run."; return }
  $pkgs = M-Field $name @("packages") | ConvertFrom-Json
  foreach ($p in $pkgs) { Write-Host "     + $p"; "y" | & $sm "--sdk_root=$InstallDir" $p | Out-Null }
}

function Do-Pip($name) {
  $py = (Get-Command python -ErrorAction SilentlyContinue).Source
  if (-not $py) { Write-Host "   NOTE: python not found; cannot install $name"; return }
  $pkgs = M-Field $name @("packages") | ConvertFrom-Json
  foreach ($p in $pkgs) { Write-Host "   pip install $p"; & $py -m pip install --user --upgrade $p | Out-Null }
}

function Do-Note($name) {
  $repo = M-Field $name @("repo"); $ver = M-Field $name @("version"); $tmpl = M-Field $name @("asset_template")
  Write-Host "   NOTE: $name resolves against the CONNECTED device's ABI at push time."
  Write-Host "         https://github.com/$repo/releases/tag/$ver   asset: $tmpl"
}

$targets = if ($Only) { @($Only) } else { @(M-Enabled) }
if (-not $targets) { Write-Host ">> nothing enabled in manifest."; exit 0 }

foreach ($name in $targets) {
  $type = M-Field $name @("type")
  if (-not $type) { Write-Host ">> ${name}: not in manifest; skipping"; continue }
  Write-Host ">> $name ($type)"
  switch ($type) {
    "google-sdk-zip"       { Do-GoogleZip $name }
    "github-release-asset" { Do-GithubAsset $name }
    "github-release-note"  { Do-Note $name }
    "sdkmanager"           { Do-Sdkmanager $name }
    "pip"                  { Do-Pip $name }
    default                { Write-Host "   (unknown type '$type'; skipping)" }
  }
}
Write-Host "`n>> done. platform-tools (adb) is under $InstallDir\platform-tools"
