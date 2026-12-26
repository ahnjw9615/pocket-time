#!/bin/bash
# Build a local DMG, then verify a first install or an upgrade from an older app.
# Pass a previous pocket_time.app directory as the optional first argument.
set -euo pipefail
[[ "$(uname -s)" == Darwin ]] || { echo "Run this script on macOS." >&2; exit 1; }
cd "$(dirname "$0")/../.."
if [[ -n "${FLUTTER_BIN:-}" ]]; then
  "$FLUTTER_BIN" build macos --release --no-pub
else
  fvm flutter build macos --release --no-pub
fi
app="build/macos/Build/Products/Release/pocket_time.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
mkdir -p dist
dmg="$PWD/dist/PocketTime-$version-macos.dmg"
work=$(mktemp -d "${TMPDIR:-/tmp}/PocketTime.XXXXXXXX")
mount="$work/mount"
mounted=0
cleanup() {
  if [[ "$mounted" == 1 ]]; then
    hdiutil detach "$mount" || return 1
  fi
  [[ "$work" == */PocketTime.???????? ]] && rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work/image" "$work/Applications" "$mount"
ditto "$app" "$work/image/Pocket Time.app"
ln -s /Applications "$work/image/Applications"
hdiutil create -srcfolder "$work/image" -volname "Pocket Time" -format UDZO "$work/release.dmg"
hdiutil verify "$work/release.dmg"
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$work/release.dmg"
mounted=1
installed="$work/Applications/Pocket Time.app"
previous="${1:-$app}"
test -x "$previous/Contents/MacOS/pocket_time"
ditto "$previous" "$installed"
printf '%s\n' 'separate data' > "$work/pocket-time.db"
test -L "$mount/Applications"
ditto "$mount/Pocket Time.app" "$work/update.app"
mv "$installed" "$work/old.app"
mv "$work/update.app" "$installed"
cmp "$app/Contents/MacOS/pocket_time" "$installed/Contents/MacOS/pocket_time"
cmp "$app/Contents/Frameworks/App.framework/App" "$installed/Contents/Frameworks/App.framework/App"
plutil -lint "$installed/Contents/Info.plist"
test -x "$installed/Contents/Frameworks/Sparkle.framework/Sparkle"
test -d "$installed/Contents/Frameworks/Sparkle.framework/Versions/Current/XPCServices/Installer.xpc"
test "$(plutil -extract SUEnableInstallerLauncherService raw "$installed/Contents/Info.plist")" = true
test "$(plutil -extract SUVerifyUpdateBeforeExtraction raw "$installed/Contents/Info.plist")" = true
test -n "$(plutil -extract SUPublicEDKey raw "$installed/Contents/Info.plist")"
plutil -extract LSMinimumSystemVersion raw "$installed/Contents/Info.plist"
for lang in ko ja; do
  menu="$installed/Contents/Resources/$lang.lproj/MainMenu"
  if [[ -f "$menu.strings" ]]; then
    plutil -lint "$menu.strings"
  else
    test -e "$menu.nib"
  fi
  echo "Verified $lang menu in the installed app"
done
codesign --verify --deep --strict --verbose=2 "$installed"
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  for binary in "$installed/Contents/MacOS/pocket_time" \
      "$installed/Contents/Frameworks/App.framework/App" \
      "$installed/Contents/Frameworks/FlutterMacOS.framework/FlutterMacOS"; do
    lipo -info "$binary"
    lipo "$binary" -verify_arch arm64 x86_64
  done

  # Only launch on the disposable runner, never against a local player's data.
  "$installed/Contents/MacOS/pocket_time" &
  pid=$!
  for ((i = 0; i < 30; i++)); do
    sleep 1
    kill -0 "$pid"
    if lsof -p "$pid" -Fn | grep -F '/pocket-time.db'; then break; fi
  done
  kill "$pid"
  wait "$pid" || true
  [[ "$i" -lt 30 ]] || { echo 'App did not open the game database' >&2; exit 1; }
fi
mv "$installed" "$work/uninstalled.app"
[[ $(cat "$work/pocket-time.db") == 'separate data' ]]
hdiutil detach "$mount"
mounted=0
mv "$work/release.dmg" "$dmg"
shasum -a 256 "$dmg"
