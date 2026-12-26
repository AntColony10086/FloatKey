#!/bin/sh
# Stop FloatKey and remove the app and its login item.
#   --purge  also remove its settings and its local signing certificate (~/Library/FloatKey)
set -u
launchctl bootout "gui/$(id -u)/local.floatkey" 2>/dev/null
pkill -x FloatKey 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/local.floatkey.plist"
rm -rf /Applications/FloatKey.app "$HOME/Applications/FloatKey.app" 2>/dev/null
if [ "${1:-}" = "--purge" ]; then
    defaults delete local.floatkey 2>/dev/null
    security delete-keychain "$HOME/Library/FloatKey/signing.keychain-db" 2>/dev/null
    rm -rf "$HOME/Library/FloatKey"
fi
echo "FloatKey removed. You can also remove it from System Settings > Privacy & Security > Accessibility,"
echo "and from System Settings > General > Login Items if you added it there."
