#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

app="dist/醒屏.app"
contents="$app/Contents"
icons=".build/AppIcon.iconset"
swift build -c release
bin=$(swift build -c release --show-bin-path)
mkdir -p "$contents/MacOS" "$contents/Resources" "$icons"
swiftc -parse-as-library Sources/WakeBar/Horizon.swift Tools/Icon.swift -o .build/make-icon
.build/make-icon "$icons"
iconutil -c icns "$icons" -o "$contents/Resources/AppIcon.icns"
cp Info.plist "$contents/Info.plist"
install -m 755 "$bin/WakeBar" "$contents/MacOS/WakeBar"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
