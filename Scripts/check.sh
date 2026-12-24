#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swift test
swiftc -parse-as-library -swift-version 6 Core/*.swift App/{Languages,Preferences,CalendarService,ReleaseChecker,Planner}.swift Scripts/PlannerChecks.swift -o build/planner-checks
build/planner-checks
plutil -lint App/*.lproj/*.strings Widgets/*.lproj/*.strings iOS/Shared/*.lproj/*.strings Config/*.plist Config/*.entitlements
for config in Debug Release; do
    xcodebuild -project Calimo.xcodeproj -scheme Calimo -configuration "$config" \
        -derivedDataPath build -destination 'platform=macOS' -quiet build
    bundle="build/Build/Products/$config/Calimo.app"
    test -x "$bundle/Contents/PlugIns/CalimoWidgets.appex/Contents/MacOS/CalimoWidgets"
    codesign --verify --strict --deep "$bundle"
    if [[ "$config" == Debug ]]; then
        "$bundle/Contents/MacOS/Calimo" --demo --self-test
    fi
done
for language in en vi; do
    "$bundle/Contents/MacOS/Calimo" --render "build/previews/$language" -AppleLanguages "($language)"
    for name in system light black-glass smoke-gray midnight indigo holiday-light holiday-dark selection weekdays week settings about editor search finder timer countdown months years repeat compact short details; do
        test -s "build/previews/$language/$name.png"
    done
done
echo 'Verified Debug and Release apps, the embedded widget and English and Vietnamese previews.'
