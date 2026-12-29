#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

output="${DIST_DIR:-dist}"
output="${output:a}"
icons=".build/AppIcon.iconset"
daemon="local.coco.WakeBar.PowerService"
identity=${CODE_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development:/{if (!n++) print $2}')}
if [[ -z "$identity" ]]; then
    echo "Set CODE_SIGN_IDENTITY to an Apple Development or Developer ID Application identity." >&2
    exit 1
fi
if [[ ${1:-} == --release && "$identity" == "-" ]]; then
    echo "Release packages require a signing identity." >&2
    exit 1
fi
build_flags=(-c release --arch arm64 --arch x86_64)
swift build "${build_flags[@]}"
bin=$(swift build "${build_flags[@]}" --show-bin-path)
mkdir -p "$output"
stage=$(mktemp -d "${TMPDIR:-/tmp}/WakeBar.XXXXXXXX")
trap 'rm -r "$stage"' EXIT
app="$stage/WakeBar.app"
contents="$app/Contents"
echo "Building in $stage"
mkdir -p "$contents/MacOS" "$contents/Resources" "$contents/Library/LaunchDaemons" "$icons"
swiftc -parse-as-library Sources/WakeBar/Horizon.swift Tools/Icon.swift -o .build/make-icon
.build/make-icon "$icons"
iconutil -c icns "$icons" -o "$contents/Resources/AppIcon.icns"
cp Info.plist "$contents/Info.plist"
ditto Resources "$contents/Resources"
cp LICENSE "$contents/Resources/LICENSE"
cp "$daemon.plist" "$contents/Library/LaunchDaemons/"
install -m 755 "$bin/WakeBar" "$contents/MacOS/WakeBar"
install -m 755 "$bin/PowerService" "$contents/MacOS/PowerService"
for arch in arm64 x86_64; do
    lipo "$contents/MacOS/WakeBar" -verify_arch "$arch"
    lipo "$contents/MacOS/PowerService" -verify_arch "$arch"
done
codesign --force --options runtime --sign "$identity" -i "$daemon" "$contents/MacOS/PowerService"
if [[ "$identity" == "-" ]]; then
    helper="$contents/MacOS/PowerService"
    digest=$(shasum -a 256 "$helper" | cut -d ' ' -f 1)
    plutil -insert PowerServiceSHA256 -string "$digest" "$contents/Info.plist"
    for arch in arm64 x86_64; do
        hash=$(codesign -d --arch "$arch" --verbose=4 "$helper" 2>&1 | awk -F= '/^CDHash=/{print $2}')
        [[ ${#hash} == 40 ]]
        plutil -insert "PowerServiceHash_$arch" -string "$hash" "$contents/Info.plist"
    done
fi
codesign --force --options runtime --sign "$identity" "$app"
codesign --verify --strict --deep "$app"

version=$(plutil -extract CFBundleShortVersionString raw "$contents/Info.plist")
if [[ ${1:-} == --release ]]; then
    archive="WakeBar-$version-macOS-universal.zip"
    checksums=SHA256SUMS
else
    archive="WakeBar-$version-macOS-universal-preview.zip"
    checksums="$archive.sha256"
fi
ditto -c -k --norsrc --noextattr --noacl --keepParent "$app" "$stage/$archive"
(
    cd "$stage"
    unzip -tq "$archive"
    shasum -a 256 "$archive" > "$checksums"
    shasum -a 256 -c "$checksums"
)
artifacts=("$stage/$archive" "$stage/$checksums")
if [[ ${1:-} == --dmg ]]; then
    dmg="${archive%.zip}.dmg"
    swiftc -parse-as-library Sources/WakeBar/Horizon.swift Tools/Installer.swift -o .build/make-installer
    .build/make-installer "$stage" "$version"
    dmgbuild -s Tools/dmg.py -D stage="$stage" WakeBar "$stage/$dmg"
    (cd "$stage" && shasum -a 256 "$dmg" > "$dmg.sha256")
    artifacts+=("$stage/$dmg" "$stage/$dmg.sha256")
fi
if [[ ${1:-} == --release ]]; then
    swiftc -parse-as-library Sources/WakeBar/UpdateSignature.swift Tools/SignUpdate.swift -o .build/sign-update
    codesign --force --options runtime --sign "$identity" -i local.coco.WakeBar.SignUpdate .build/sign-update
    .build/sign-update sign "$stage/$checksums"
    artifacts+=("$stage/$checksums.sig")
fi
mv "${artifacts[@]}" "$output/"
echo "$output/$archive"
