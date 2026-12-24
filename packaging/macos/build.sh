#!/bin/bash
# Build a local DMG, then verify a first install or an upgrade from an older app.
# Pass a previous pocket_time.app directory as the optional first argument.
set -euo pipefail
[[ "$(uname -s)" == Darwin ]] || { echo "Run this script on macOS." >&2; exit 1; }
cd "$(dirname "$0")/../.."
fvm flutter build macos --release --no-pub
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
mv "$installed" "$work/uninstalled.app"
[[ $(cat "$work/pocket-time.db") == 'separate data' ]]
hdiutil detach "$mount"
mounted=0
mv "$work/release.dmg" "$dmg"
shasum -a 256 "$dmg"
