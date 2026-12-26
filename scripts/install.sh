#!/bin/sh
# Build FloatKey from source, install it to ~/Applications and start it at every login.
set -eu
cd "$(dirname "$0")/.."

APP="$HOME/Applications/FloatKey.app"
AGENT="$HOME/Library/LaunchAgents/local.floatkey.plist"
LABEL="local.floatkey"
VERSION=$(cat VERSION 2>/dev/null || echo 0.1.0)

echo "Building..."
mkdir -p build
swiftc -O -swift-version 5 Sources/FloatKey.swift -o build/FloatKey

echo "Installing $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp build/FloatKey "$APP/Contents/MacOS/FloatKey"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.floatkey</string>
  <key>CFBundleName</key><string>FloatKey</string>
  <key>CFBundleDisplayName</key><string>FloatKey</string>
  <key>CFBundleExecutable</key><string>FloatKey</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
EOF
# Ad-hoc signature with a fixed identifier. Rebuilding changes the binary, so macOS may ask for Accessibility again.
codesign -f -s - --identifier local.floatkey "$APP"

echo "Installing login item $AGENT"
mkdir -p "$(dirname "$AGENT")"
cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/FloatKey</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"

echo
echo "FloatKey is running. If the button shows \"!\", turn FloatKey on in"
echo "System Settings > Privacy & Security > Accessibility (use + to add $APP if it is not listed)."
