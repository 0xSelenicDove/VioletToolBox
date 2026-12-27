#!/bin/sh
# Builds dist/VioletToolBox.app for Apple silicon.
set -eu
cd "$(dirname "$0")/.."
version=3.7.0
app=dist/VioletToolBox.app
[ ! -e "$app" ] || { echo "$app already exists; move it away first" >&2; exit 1; }
swift build -c release --arch arm64 --product VioletApp
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/VioletApp" "$app/Contents/MacOS/VioletToolBox"
cp -R Resources/LKM_Patch "$app/Contents/Resources/"

icons=$(mktemp -d)/app.iconset
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -s format png -z $size $size Resources/logo.ico --out "$icons/icon_${size}x${size}.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/app.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>VioletToolBox</string>
  <key>CFBundleDisplayName</key><string>紫罗兰工具箱</string>
  <key>CFBundleIdentifier</key><string>top.violettool.macos.swift</string>
  <key>CFBundleExecutable</key><string>VioletToolBox</string>
  <key>CFBundleIconFile</key><string>app</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
