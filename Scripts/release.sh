#!/bin/bash
# Create local release assets. Publishing is a separate, explicit operation.
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/check.sh
Scripts/check-ios.sh

mac=build/Build/Products/Release/Calimo.app
version=$(plutil -extract CFBundleShortVersionString raw "$mac/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$mac/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
output="$PWD/build/releases/$version"
work=$(mktemp -d "$PWD/build/release.XXXXXXXX")
mounted=false
cleanup() {
    if [[ "$mounted" == true ]]; then
        hdiutil detach -quiet "$work/mount" || return 1
    fi
    rm -r "$work"
}
trap cleanup EXIT

# Build for physical iOS devices in isolation. Keep personal provisioning
# profiles, including their list of device identifiers, out of the release.
xcodebuild -project Calimo.xcodeproj -scheme CalimoIOS -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$work/device" \
    DEVELOPMENT_TEAM= CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    -quiet build

ios="$work/device/Build/Products/Release-iphoneos/CalimoIOS.app"
ipa="Calimo-$version-iOS.ipa"
dmg="Calimo-$version-macOS.dmg"
mkdir -p "$work/Payload" "$work/disk" "$work/mount"
staged="$work/Payload/Calimo.app"
ditto --norsrc --noextattr --noacl "$ios" "$staged"
# Strip only the unsigned copies. Debug symbols can include absolute source paths.
executables=(CalimoIOS PlugIns/CalimoIOSWidgets.appex/CalimoIOSWidgets)
for binary in "${executables[@]}"; do
    xcrun strip -S "$staged/$binary"
done
(
    cd "$work"
    zip -q -r -y -X "$ipa" Payload
    unzip -q "$ipa" -d extracted
)
app="$work/extracted/Payload/Calimo.app"

check_privacy() {
    local material
    material=$(find "$1" \( -iname '*.mobileprovision' -o -iname '*.provisionprofile' \
        -o -iname '*.p12' -o -iname '*.p8' -o -iname '*.pem' -o -iname '*.dSYM' \
        -o -path '*/Payload/*/_CodeSignature' \) -print)
    if [[ -n "$material" ]]; then
        echo 'Unexpected signing material or debug symbols in the release.' >&2
        exit 1
    fi
    # Read binary data too. Some paths are embedded between NUL bytes.
    if LC_ALL=C grep -arlE '/Users/|/private/var/folders/' "$1"; then
        echo 'Local build path in release.' >&2
        exit 1
    elif [[ $? -ne 1 ]]; then
        echo 'Could not inspect release files.' >&2
        exit 1
    fi
}

check_product() {
    local plist="$1/Info.plist" binary
    test "$(plutil -extract CFBundleIdentifier raw "$plist")" = "$2"
    test "$(plutil -extract CFBundleDisplayName raw "$plist")" = Calimo
    test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "$version"
    test "$(plutil -extract CFBundleVersion raw "$plist")" = "$build"
    test "$(plutil -extract DTPlatformName raw "$plist")" = "$3"
    binary="$1/$4$(plutil -extract CFBundleExecutable raw "$plist")"
    test -x "$binary"
    lipo -verify_arch arm64 "$binary"
}
check_product "$app" com.useimo.Calimo.ios iphoneos ""
check_product "$app/PlugIns/CalimoIOSWidgets.appex" com.useimo.Calimo.ios.widgets iphoneos ""
check_privacy "$work/extracted"
for binary in "${executables[@]}"; do
    cmp "$app/$binary" "$staged/$binary"
done
cmp LICENSE.txt "$app/LICENSE.txt"

# Keep the disk image self-contained and check the mounted copy.
ditto --norsrc --noextattr --noacl "$mac" "$work/disk/Calimo.app"
ln -s /Applications "$work/disk/Applications"
cp "$mac/Contents/Resources/AppIcon.icns" "$work/disk/.VolumeIcon.icns"
SetFile -a C "$work/disk"
hdiutil create -quiet -fs HFS+ -format UDZO -volname Calimo -srcfolder "$work/disk" "$work/$dmg"
hdiutil verify -quiet "$work/$dmg"
hdiutil attach -quiet -nobrowse -noautoopen -readonly -mountpoint "$work/mount" "$work/$dmg"
mounted=true
bundle="$work/mount/Calimo.app"
test "$(readlink "$work/mount/Applications")" = /Applications
check_product "$bundle/Contents" com.useimo.Calimo macosx MacOS/
check_product "$bundle/Contents/PlugIns/CalimoWidgets.appex/Contents" com.useimo.Calimo.widgets macosx MacOS/
codesign --verify --strict --deep "$bundle"
check_privacy "$bundle"
cmp "$bundle/Contents/MacOS/Calimo" "$mac/Contents/MacOS/Calimo"
cmp LICENSE.txt "$bundle/Contents/Resources/LICENSE.txt"
hdiutil detach -quiet "$work/mount"
mounted=false

mkdir -p "$output"
mv "$work/$dmg" "$work/$ipa" "$output/"
(cd "$output" && shasum -a 256 "$dmg" "$ipa" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
echo "Verified release files in $output"
