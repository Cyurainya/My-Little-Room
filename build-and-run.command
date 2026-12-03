#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_PATH="$PROJECT_ROOT/build/Little Living.app"
MACOS_DIR="$APP_PATH/Contents/MacOS"
RESOURCE_DIR="$APP_PATH/Contents/Resources"

printf '准备构建环境和房间素材…\n'

if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk ]]; then
  SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk"
else
  SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
fi

mkdir -p "$MACOS_DIR" "$RESOURCE_DIR" "$PROJECT_ROOT/.build/module-cache"
# Synchronize generated resources so removed presets disappear from subsequent builds.
if [[ -d "$RESOURCE_DIR/Assets" ]]; then
  rm -rf "$RESOURCE_DIR/Assets"
fi
rsync -a --exclude='.DS_Store' "$PROJECT_ROOT/Assets/" "$RESOURCE_DIR/Assets/"
cp "$PROJECT_ROOT/Assets/Icon/AppIcon.icns" "$RESOURCE_DIR/AppIcon.icns"
# Remove the generated nested copy left by earlier builds.
if [[ -d "$RESOURCE_DIR/Assets/Assets" ]]; then
  rm -rf "$RESOURCE_DIR/Assets/Assets"
fi
for asset_group in Books Frames Storage; do
  for asset_path in "$RESOURCE_DIR/Assets/$asset_group"/*.png; do
    sips -Z 768 "$asset_path" >/dev/null
  done
done

cat > "$APP_PATH/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Little Living</string>
  <key>CFBundleIdentifier</key><string>local.desktoplivingroom.app</string>
  <key>CFBundleName</key><string>Little Living</string>
  <key>CFBundleDisplayName</key><string>Little Living</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><false/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>读取和显示桌面文件，并将您主动粘贴的文件保存到桌面。</string>
</dict>
</plist>
PLIST

python3 "$PROJECT_ROOT/scripts/build-progress.py" \
  -sdk "$SDK_PATH" \
  -target "$(uname -m)-apple-macosx13.0" \
  -module-cache-path "$PROJECT_ROOT/.build/module-cache" \
  -framework AppKit \
  -framework UniformTypeIdentifiers \
  -framework ApplicationServices \
  -framework AVFoundation \
  "$PROJECT_ROOT"/Sources/DesktopLivingRoom/*.swift \
  -o "$MACOS_DIR/Little Living"

printf '正在签名应用…\n'
python3 "$PROJECT_ROOT/scripts/sign-app.py" "$APP_PATH"
printf '正在启动应用…\n'
pkill -x "Little Living" 2>/dev/null || true
sleep 0.3
open "$APP_PATH"
printf 'Started %s\n' "$APP_PATH"
