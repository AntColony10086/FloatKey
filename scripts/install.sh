#!/bin/sh
# Build FloatKey from source, install it to /Applications (or ~/Applications) and start it at every login.
#
# Signing: macOS ties the Accessibility permission to the app's signature. An ad-hoc signature changes with every build,
# so each rebuild would need the permission granted again. This script makes a self-signed code-signing certificate
# once (kept in ~/Library/FloatKey, in its own keychain) and signs every build with it; the permission then survives
# rebuilds. Set FLOATKEY_ADHOC=1 to skip that and sign ad hoc.
set -eu
cd "$(dirname "$0")/.."

LABEL=local.floatkey
VERSION=$(cat VERSION 2>/dev/null || echo 0.0.0)
if [ -n "${FLOATKEY_APP:-}" ]; then APP=$FLOATKEY_APP
elif [ -w /Applications ] || [ -d /Applications/FloatKey.app ]; then APP=/Applications/FloatKey.app
else APP=$HOME/Applications/FloatKey.app; fi
SIGN_DIR=$HOME/Library/FloatKey
KEYCHAIN=$SIGN_DIR/signing.keychain-db
CERT_NAME="FloatKey Local Code Signing"

echo "Building FloatKey $VERSION..."
mkdir -p build
swiftc -O -swift-version 5 Sources/FloatKey.swift Sources/main.swift -o build/FloatKey

make_identity() {
    echo "Creating a local code-signing certificate in $SIGN_DIR (once)"
    mkdir -p "$SIGN_DIR"
    chmod 700 "$SIGN_DIR"
    (
        umask 077
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $CERT_NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
        openssl req -x509 -newkey rsa:2048 -nodes -keyout "$tmp/key.pem" -out "$SIGN_DIR/cert.pem" -days 36500 \
            -config "$tmp/cert.cnf" 2>/dev/null
        p12pass=$(openssl rand -hex 16)
        openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$SIGN_DIR/cert.pem" -out "$tmp/id.p12" -passout "pass:$p12pass"
        [ -s "$SIGN_DIR/keychain.pass" ] || openssl rand -hex 24 > "$SIGN_DIR/keychain.pass"
        kpass=$(cat "$SIGN_DIR/keychain.pass")
        security delete-keychain "$KEYCHAIN" 2>/dev/null || true
        security create-keychain -p "$kpass" "$KEYCHAIN"
        security set-keychain-settings "$KEYCHAIN"
        security unlock-keychain -p "$kpass" "$KEYCHAIN"
        security import "$tmp/id.p12" -k "$KEYCHAIN" -P "$p12pass" -A >/dev/null
        security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$kpass" "$KEYCHAIN" >/dev/null 2>&1
    )
}

identity() {
    security find-identity "$KEYCHAIN" 2>/dev/null | awk -v n="\"$CERT_NAME\"" 'index($0, n) { print $2; exit }'
}

# codesign finds the private key only through the keychain search list, so the keychain joins it for the signing and
# leaves again afterwards. The list is saved to a file, one path per line, and given back line by line, so that paths
# with spaces survive.
sign_with_identity() {
    hash=$1
    security unlock-keychain -p "$(cat "$SIGN_DIR/keychain.pass")" "$KEYCHAIN"
    saved=$(mktemp)
    security list-keychains -d user | sed -n 's/^[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' > "$saved"
    restore() {
        set --
        while IFS= read -r path; do [ "$path" = "$KEYCHAIN" ] || set -- "$@" "$path"; done < "$saved"
        security list-keychains -d user -s "$@"
        rm -f "$saved"
    }
    set --
    while IFS= read -r path; do set -- "$@" "$path"; done < "$saved"
    security list-keychains -d user -s "$KEYCHAIN" "$@"
    status=0
    codesign -f -s "$hash" --keychain "$KEYCHAIN" --identifier "$LABEL" "$APP" || status=$?
    restore
    return $status
}

echo "Installing $APP"
# Replace the files inside an existing bundle, so the app keeps its place in Login Items and the Dock.
mkdir -p "$APP/Contents/MacOS"
cp build/FloatKey "$APP/Contents/MacOS/FloatKey.new"
mv -f "$APP/Contents/MacOS/FloatKey.new" "$APP/Contents/MacOS/FloatKey"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$LABEL</string>
  <key>CFBundleName</key><string>FloatKey</string>
  <key>CFBundleDisplayName</key><string>FloatKey</string>
  <key>CFBundleExecutable</key><string>FloatKey</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
EOF

signed=adhoc
if [ "${FLOATKEY_ADHOC:-0}" != 1 ]; then
    [ -n "$(identity)" ] || make_identity
    hash=$(identity)
    if [ -n "$hash" ] && sign_with_identity "$hash"; then signed="$CERT_NAME"; fi
fi
[ "$signed" = adhoc ] && codesign -f -s - --identifier "$LABEL" "$APP"
echo "Signed: $signed"

# Start at login. A Login Item the user added does the same job; FloatKey quits at once if it is already running.
AGENT=$HOME/Library/LaunchAgents/$LABEL.plist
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
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/FloatKey.log</string>
</dict></plist>
EOF

# Restart: stop whatever runs now (from launchd or a Login Item), then start the new build.
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x FloatKey 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$AGENT"

echo
echo "FloatKey is running. If the button shows \"!\", turn FloatKey on in"
echo "System Settings > Privacy & Security > Accessibility (use + to add $APP if it is not listed)."
