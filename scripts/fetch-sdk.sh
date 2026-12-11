#!/usr/bin/env bash
# ARTEX-ADB-Integration — automated Android SDK / tooling downloader.
# Reads config/toolsets.json and fetches every tool whose "enabled" is true.
# Works on Linux, macOS, and Windows Git-Bash. Requires: node, curl, unzip.
#
#   ./scripts/fetch-sdk.sh                       # fetch all enabled tools
#   ./scripts/fetch-sdk.sh --only cmdline-tools  # fetch just one
#   ./scripts/fetch-sdk.sh --list                # show manifest state
#   INSTALL_DIR=/opt/android/sdk ./scripts/fetch-sdk.sh
#
# AUTHORIZED TESTING ONLY. Downloads official SDK/tooling; it does not touch any
# device. See README.md.
set -euo pipefail

MANIFEST="config/toolsets.json"
ONLY=""
LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --manifest) MANIFEST="$2"; shift 2 ;;
    --only)     ONLY="$2"; shift 2 ;;
    --list)     LIST=1; shift ;;
    -h|--help)  grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

command -v node >/dev/null 2>&1 || { echo "ERROR: node is required" >&2; exit 1; }
command -v curl >/dev/null 2>&1 || { echo "ERROR: curl is required" >&2; exit 1; }
[ -f "$MANIFEST" ] || { echo "ERROR: manifest not found: $MANIFEST" >&2; exit 1; }

# OS detection -> linux | darwin | windows
case "$(uname -s)" in
  Linux*)   OS=linux ;;
  Darwin*)  OS=darwin ;;
  MINGW*|MSYS*|CYGWIN*) OS=windows ;;
  *) OS=linux ;;
esac

m_global() { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));const v=m[process.argv[2]];if(v==null)process.exit(0);console.log(typeof v==="object"?JSON.stringify(v):v);' "$MANIFEST" "$1"; }
m_enabled() { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));for(const[k,v]of Object.entries(m.tools||{})){if(v.enabled)console.log(k);}' "$MANIFEST"; }
m_all()     { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));for(const[k,v]of Object.entries(m.tools||{}))console.log(k+"\t"+(v.enabled?"on":"off")+"\t"+(v.type||"")+"\t"+(v.description||""));' "$MANIFEST"; }
m_field()   { node -e 'const fs=require("fs");const m=JSON.parse(fs.readFileSync(process.argv[1]));let v=m.tools[process.argv[2]];for(const k of process.argv.slice(3))v=(v==null?undefined:v[k]);if(v==null)process.exit(0);console.log(typeof v==="object"?JSON.stringify(v):v);' "$MANIFEST" "$@"; }
json_list() { node -e 'const a=JSON.parse(process.argv[1]||"[]");for(const x of a)console.log(x);' "$1"; }

if [ "$LIST" = "1" ]; then
  echo "Manifest: $MANIFEST   (OS=$OS)"; echo
  printf "%-16s %-4s %-22s %s\n" NAME STATE TYPE DESCRIPTION
  m_all | while IFS=$'\t' read -r n s t d; do printf "%-16s %-4s %-22s %s\n" "$n" "$s" "$t" "$d"; done
  exit 0
fi

INSTALL_DIR="${INSTALL_DIR:-$(m_global install_dir)}"; INSTALL_DIR="${INSTALL_DIR:-sdk}"
CACHE_DIR="${CACHE_DIR:-$(m_global cache_dir)}"; CACHE_DIR="${CACHE_DIR:-.sdk-cache}"
mkdir -p "$INSTALL_DIR" "$CACHE_DIR"
echo ">> install dir: $INSTALL_DIR"
echo ">> cache dir:   $CACHE_DIR"

download() { # url dest
  echo "   downloading $(basename "$2")"
  curl -fL --retry 3 --connect-timeout 30 -o "$2" "$1"
}

do_google_sdk_zip() {
  local name="$1" url dest sub
  url="$(m_field "$name" url "$OS")"
  [ -n "$url" ] || { echo "   (no $OS url for $name; skipping)"; return 0; }
  dest="$CACHE_DIR/$name.zip"
  download "$url" "$dest"
  echo "   extracting into $INSTALL_DIR"
  unzip -oq "$dest" -d "$INSTALL_DIR"
  local vcmd; vcmd="$(m_field "$name" verify_cmd || true)"
  if [ -n "$vcmd" ]; then
    local sub2; sub2="$(m_field "$name" bin_subdir || true)"
    PATH="$INSTALL_DIR/${sub2}:$PATH" sh -c "$vcmd" >/dev/null 2>&1 \
      && echo "   verified: $vcmd" || echo "   NOTE: '$vcmd' did not run yet (device/env may be needed)."
  fi
}

do_github_release_asset() {
  local name="$1" repo ver asset sub url dest out
  repo="$(m_field "$name" repo)"; ver="$(m_field "$name" version)"
  asset="$(m_field "$name" asset)"; sub="$(m_field "$name" bin_subdir)"
  local oso; oso="$(m_field "$name" os_only || true)"
  if [ -n "$oso" ] && ! echo "$oso" | grep -q "\"$OS\""; then
    echo "   ($name is marked for other OS; skipping on $OS)"; return 0
  fi
  out="$INSTALL_DIR/$sub"; mkdir -p "$out"
  url="https://github.com/$repo/releases/download/v$ver/$asset"
  dest="$CACHE_DIR/$asset"
  download "$url" "$dest"
  case "$asset" in
    *.zip) unzip -oq "$dest" -d "$out" ;;
    *)     cp "$dest" "$out/" ;;
  esac
  echo "   installed $name -> $out"
}

do_sdkmanager() {
  local name="$1" pkgs sm
  sm="$INSTALL_DIR/cmdline-tools/bin/sdkmanager"
  [ "$OS" = "windows" ] && sm="$sm.bat"
  if [ ! -f "$sm" ]; then
    echo "   NOTE: sdkmanager not found. Enable 'cmdline-tools' first, then re-run." ; return 0
  fi
  pkgs="$(m_field "$name" packages)"
  echo "   installing SDK packages via sdkmanager"
  json_list "$pkgs" | while read -r p; do
    [ -n "$p" ] || continue
    echo "     + $p"
    yes 2>/dev/null | "$sm" --sdk_root="$INSTALL_DIR" "$p" >/dev/null || echo "       (failed: $p)"
  done
}

do_pip() {
  local name="$1" pkgs py
  py="$(command -v python3 || command -v python || true)"
  [ -n "$py" ] || { echo "   NOTE: python not found; cannot install $name"; return 0; }
  pkgs="$(m_field "$name" packages)"
  json_list "$pkgs" | while read -r p; do
    [ -n "$p" ] || continue
    echo "   pip install $p"
    "$py" -m pip install --user --upgrade "$p" >/dev/null || echo "   (pip failed: $p)"
  done
}

do_github_release_note() {
  local name="$1" repo ver tmpl
  repo="$(m_field "$name" repo)"; ver="$(m_field "$name" version)"; tmpl="$(m_field "$name" asset_template)"
  echo "   NOTE: $name is resolved against the CONNECTED device's ABI at push time."
  echo "         Source: https://github.com/$repo/releases/tag/$ver   asset: $tmpl"
  echo "         The adb-dynamic skill / operator pushes the matching ABI build to the device."
}

TARGETS="$( [ -n "$ONLY" ] && echo "$ONLY" || m_enabled )"
[ -n "$TARGETS" ] || { echo ">> nothing enabled in manifest."; exit 0; }

for name in $TARGETS; do
  type="$(m_field "$name" type)"
  [ -n "$type" ] || { echo ">> $name: not in manifest; skipping"; continue; }
  echo ">> $name ($type)"
  case "$type" in
    google-sdk-zip)       do_google_sdk_zip "$name" ;;
    github-release-asset) do_github_release_asset "$name" ;;
    github-release-note)  do_github_release_note "$name" ;;
    sdkmanager)           do_sdkmanager "$name" ;;
    pip)                  do_pip "$name" ;;
    *) echo "   (unknown type '$type'; skipping)" ;;
  esac
done

echo
echo ">> done. Add these to PATH for this shell:"
for name in $TARGETS; do
  sub="$(m_field "$name" bin_subdir || true)"
  [ -n "$sub" ] && echo "   export PATH=\"$(cd "$INSTALL_DIR" && pwd)/$sub:\$PATH\""
done
