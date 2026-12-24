#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/check.sh
bundle=build/Build/Products/Release/Calimo.app
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist")
archive="build/Calimo-$version.zip"
temp=$(mktemp -d "$PWD/build/archive.XXXXXXXX")
trap 'rm -r "$temp"' EXIT
ditto -c -k --keepParent --sequesterRsrc "$bundle" "$temp/package.zip"
ditto -x -k "$temp/package.zip" "$temp/check"
codesign --verify --deep --strict "$temp/check/Calimo.app"
cmp LICENSE.txt "$temp/check/Calimo.app/Contents/Resources/LICENSE.txt"
cmp "$bundle/Contents/MacOS/Calimo" "$temp/check/Calimo.app/Contents/MacOS/Calimo"
mv "$temp/package.zip" "$archive"
echo "Verified $archive"
Scripts/source-archive.sh "$version"
