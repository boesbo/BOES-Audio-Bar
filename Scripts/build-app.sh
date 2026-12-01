#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project"

info="Resources/Info.plist"
executable="$(plutil -extract CFBundleExecutable raw -o - "$info")"
name="$(plutil -extract CFBundleName raw -o - "$info").app"
minimum_os="$(plutil -extract LSMinimumSystemVersion raw -o - "$info")"
swift build -c release --product "$executable"
binary_dir="$(swift build -c release --show-bin-path)"
# Sign outside the checkout so synced folders cannot attach Finder metadata.
stage="$(mktemp -d "${TMPDIR:-/tmp}/boes-audio-bar.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

bundle="$stage/$name"
contents="$bundle/Contents"
resources="$contents/Resources"
mkdir -p "$contents/MacOS" "$resources"
install -m 755 "$binary_dir/$executable" "$contents/MacOS/$executable"
install -m 644 "$info" "$contents/Info.plist"
install -m 644 Resources/MenuMark.png "$resources/MenuMark.png"
install -m 644 Sources/LGDDC/LICENSE "$resources/LGDDC-LICENSE.txt"
for localization in Sources/BOESAudioBar/Resources/*.lproj; do
    directory="$resources/$(basename "$localization")"
    mkdir -p "$directory"
    install -m 644 "$localization/Localizable.strings" "$directory/Localizable.strings"
done

if actool="$(xcrun --find actool 2>/dev/null)" && [ -d Artwork/AppIcon.icon ] && \
   [ "$(xcrun --sdk macosx --show-sdk-version | cut -d. -f1)" -ge 26 ]; then
    "$actool" --compile "$resources" --platform macosx --target-device mac \
        --minimum-deployment-target "$minimum_os" --app-icon AppIcon \
        --output-partial-info-plist "$stage/icons.plist" Artwork/AppIcon.icon
    test -s "$resources/Assets.car"
    (cd "$stage" && /usr/libexec/PlistBuddy -c "Merge icons.plist" "$contents/Info.plist")
    plutil -replace CFBundleIconName -string AppIcon "$contents/Info.plist"
elif [ "${BOES_REQUIRE_GLASS_ICON:-0}" = 1 ]; then
    printf '%s\n' 'Per compilare AppIcon.icon serve actool di Xcode 26 o successivo.' >&2
    exit 1
else
    for asset in DockDefault.icns DockDefault.png DockDark.png; do
        install -m 644 "Resources/$asset" "$resources/$asset"
    done
    plutil -insert CFBundleIconFile -string DockDefault.icns "$contents/Info.plist"
fi

xattr -cr "$bundle"
codesign --force --sign "${BOES_CODE_SIGN_IDENTITY:--}" "$bundle"
codesign --verify --strict "$bundle"
destination="$(swift Scripts/store-build.swift "$bundle" "$project/.build" "$(stat -f '%d-%i' "$project")")"
codesign --verify --strict "$destination"
printf '%s\n' "$destination"
