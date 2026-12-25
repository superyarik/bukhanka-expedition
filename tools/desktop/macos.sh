#!/bin/bash
# Local distribution without an Apple account. The installer itself is unsigned.
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: $0 Bukhanka.app NEW_OUTPUT_DIR" >&2; exit 2; }
src=$1
out=$2
here=$(cd "$(dirname "$0")" && pwd)
plist="$src/Contents/Info.plist"
[[ $(plutil -extract CFBundleIdentifier raw -o - "$plist") == com.superyarik.bukhankalab ]] || {
    echo 'Unexpected bundle ID.' >&2; exit 1;
}
version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
codesign --verify --deep --strict "$src"
# Never overwrite another release or replace its signature.
mkdir "$out"
stage=$(mktemp -d "$out/.stage.XXXXXX")
app="$stage/Bukhanka.app"
ditto "$src" "$app"
codesign --force --options runtime --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app"
cp "$here/READ-ME-macOS.txt" "$stage/"
base="Bukhanka-$version-macOS"
ditto -c -k "$stage" "$out/$base-ad-hoc.zip"
productbuild --component "$app" /Applications "$out/$base-unsigned.pkg"
mv "$app" "$out/"
unlink "$stage/READ-ME-macOS.txt"
rmdir "$stage"
(cd "$out" && shasum -a 256 "$base-ad-hoc.zip" "$base-unsigned.pkg" > SHA256SUMS.txt)
