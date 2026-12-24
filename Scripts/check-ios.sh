#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
plutil -lint iOS/Shared/*.lproj/*.strings Config/iOS*.plist
for config in Debug Release; do
    xcodebuild -project Calimo.xcodeproj -scheme CalimoIOS -configuration "$config" \
        -derivedDataPath build -destination 'generic/platform=iOS Simulator' -quiet build
    bundle="build/Build/Products/$config-iphonesimulator/CalimoIOS.app"
    widget="$bundle/PlugIns/CalimoIOSWidgets.appex"
    test -x "$bundle/CalimoIOS"
    test -x "$widget/CalimoIOSWidgets"
    for product in "$bundle" "$widget"; do
        test -s "$product/vi.lproj/Localizable.strings"
        test -s "$product/en.lproj/Localizable.strings"
        plutil -extract NSCalendarsFullAccessUsageDescription raw -expect string "$product/Info.plist" >/dev/null
    done
    scheme=$(plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes.0 raw "$bundle/Info.plist")
    test "$scheme" = "$(plutil -extract CalimoURLScheme raw "$widget/Info.plist")"
    codesign --verify --deep --strict "$bundle"
done
echo 'Verified the iOS simulator apps and embedded widgets in Debug and Release.'
