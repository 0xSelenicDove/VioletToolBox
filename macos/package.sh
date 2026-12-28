#!/bin/sh
# Builds dist/<arch>/VioletToolBox.app with its own copy of .NET, so users need nothing installed.
# Usage: macos/package.sh [arm64|x64]
set -eu
cd "$(dirname "$0")/.."
arch=${1:-arm64}
version=$(sed -n 's:.*<Version>\(.*\)</Version>.*:\1:p' VioletToolBox/SmartTool.csproj)
app=dist/$arch/VioletToolBox.app
[ ! -e "$app" ] || { echo "$app already exists; move it away first" >&2; exit 1; }
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
macos/build.sh publish VioletToolBox/SmartTool.csproj -c Release -r "osx-$arch" --self-contained true \
  -p:DebugType=none -o "$app/Contents/MacOS"

icons=$(mktemp -d)/app.iconset
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -s format png -z $size $size VioletToolBox/logo2.ico --out "$icons/icon_${size}x${size}.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/app.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>VioletToolBox</string>
  <key>CFBundleDisplayName</key><string>紫罗兰工具箱</string>
  <key>CFBundleIdentifier</key><string>top.violettool.macos</string>
  <key>CFBundleExecutable</key><string>VioletToolBox</string>
  <key>CFBundleIconFile</key><string>app</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$app"
