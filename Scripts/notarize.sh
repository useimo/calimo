#!/bin/bash
# Run explicitly to submit a Developer ID build to Apple. This never publishes a release.
set -euo pipefail
cd "$(dirname "$0")/.."
identity=${DEVELOPER_ID_APPLICATION:-}
profile=${NOTARY_PROFILE:-}
if [[ "$identity" != "Developer ID Application: "* || -z "$profile" ]]; then
    echo "Set DEVELOPER_ID_APPLICATION to a Developer ID Application identity and NOTARY_PROFILE to the notarytool keychain profile." >&2
    exit 1
fi
if ! security find-identity -v -p codesigning | grep -F "\"$identity\"" >/dev/null; then
    echo "No matching Developer ID Application signing identity in this keychain." >&2
    exit 1
fi
Scripts/check.sh
work=$(mktemp -d "$PWD/build/notarize.XXXXXXXX")
trap 'rm -r "$work"' EXIT
app="$work/Calimo.app"
ditto build/Build/Products/Release/Calimo.app "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
widget="$app/Contents/PlugIns/CalimoWidgets.appex"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = "com.useimo.Calimo"
test "$(plutil -extract CFBundleIdentifier raw "$widget/Contents/Info.plist")" = "com.useimo.Calimo.widgets"
# Sign from the inside out, preserving the separate sandbox configuration of the extension.
codesign --force --timestamp --options runtime --sign "$identity" --entitlements Config/Widget.entitlements "$widget"
codesign --force --timestamp --options runtime --sign "$identity" --entitlements Config/App.entitlements "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent --sequesterRsrc "$app" "$work/submit.zip"
xcrun notarytool submit "$work/submit.zip" --keychain-profile "$profile" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
ditto -c -k --keepParent --sequesterRsrc "$app" "$work/signed.zip"
ditto -x -k "$work/signed.zip" "$work/verify"
codesign --verify --strict --deep "$work/verify/Calimo.app"
spctl --assess --type execute --verbose "$work/verify/Calimo.app"
mv "$work/signed.zip" "build/Calimo-$version-Notarized.zip"
echo "Verified build/Calimo-$version-Notarized.zip"
