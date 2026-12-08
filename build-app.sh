#!/bin/sh
# User part: builds the menu bar app into ~/Applications and starts it at login.
set -eu
src=$(cd "$(dirname "$0")" && pwd)
app="$HOME/Applications/Agent Awake.app"
agent="$HOME/Library/LaunchAgents/local.agent-awake-menu.plist"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
new="$tmp/Agent Awake.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources" "$tmp/AppIcon.iconset"
swift "$src/make-icon.swift" "$tmp/icon.png"
for px in 16 32 128 256 512; do
  sips -z $px $px "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${px}x${px}.png" >/dev/null
  sips -z $((px * 2)) $((px * 2)) "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/AppIcon.iconset" -o "$new/Contents/Resources/AppIcon.icns"
swiftc -O -swift-version 6 -o "$new/Contents/MacOS/AgentAwake" "$src/AgentAwakeMenu.swift"
cat > "$new/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Agent Awake</string>
  <key>CFBundleIdentifier</key><string>local.agent-awake-menu</string>
  <key>CFBundleExecutable</key><string>AgentAwake</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$new"
mkdir -p "$HOME/Applications"
rm -rf "$app"
mv "$new" "$app"

cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>local.agent-awake-menu</string>
  <key>ProgramArguments</key><array><string>$app/Contents/MacOS/AgentAwake</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST
launchctl bootout "gui/$(id -u)/local.agent-awake-menu" 2>/dev/null || true
# bootout returns before the job is fully gone, so retry bootstrap briefly.
for try in 1 2 3 4 5; do
  launchctl bootstrap "gui/$(id -u)" "$agent" 2>/dev/null && break
  [ "$try" = 5 ] && { echo "launchctl bootstrap failed" >&2; exit 1; }
  sleep 1
done
echo "built: $app"
