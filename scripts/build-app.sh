#!/bin/bash
# Builds "build/Dark Roast.app" for Apple silicon and Intel.
set -euo pipefail
cd "$(dirname "$0")/.."

app="build/Dark Roast.app"
arch=(--arch arm64 --arch x86_64)

swift build -c release "${arch[@]}" --product DarkRoast
bin="$(swift build -c release "${arch[@]}" --show-bin-path)"

rm -rf "$app" build/AppIcon.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset

for size in 16 32 128 256 512; do
  sips -z $size $size Resources/AppIcon.png --out "build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double Resources/AppIcon.png --out "build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

cp "$bin/DarkRoast" "$app/Contents/MacOS/DarkRoast"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIconIdle.png "$app/Contents/Resources/"

# Ad-hoc signature: enough to run on this Mac. Other Macs warn until the app is notarized.
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
