#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-$(awk '/MARKETING_VERSION =/{sub(/;/, "", $3); print $3; exit}' Calimo.xcodeproj/project.pbxproj)}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
mkdir -p build
temp=$(mktemp -d "$PWD/build/export.XXXXXXXX")
trap 'rm -r "$temp"' EXIT
folder="Calimo-$version"
source="$temp/$folder"
mkdir -p "$source/Calimo.xcodeproj" "$source/.github/workflows"
cp Calimo.xcodeproj/project.pbxproj "$source/Calimo.xcodeproj/"
cp .github/workflows/check-signing.yml "$source/.github/workflows/"
cp .gitignore LICENSE.txt Local.xcconfig.example Package.swift README.md "$source/"
for directory in App Widgets Shared iOS Config Core CoreTests Scripts docs; do
    mkdir -p "$source/$directory"
    rsync -a --exclude '.DS_Store' --exclude 'xcuserdata/' --exclude '.*' "$directory/" "$source/$directory/"
done
(
    cd "$temp"
    zip -q -r source.zip "$folder"
    unzip -q source.zip -d extracted
    cd "extracted/$folder"
    xcodebuild -project Calimo.xcodeproj -scheme Calimo -configuration Release \
        -destination 'platform=macOS' -derivedDataPath "$temp/verify" -quiet build
    codesign --verify --deep --strict "$temp/verify/Build/Products/Release/Calimo.app"
)
mv "$temp/source.zip" "build/$folder-Source.zip"
echo "Verified build/$folder-Source.zip"
