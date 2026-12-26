#!/bin/sh
# Stop FloatKey, remove the app and its login item. Settings (defaults domain local.floatkey) are kept unless --purge.
set -u
launchctl bootout "gui/$(id -u)/local.floatkey" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/local.floatkey.plist"
rm -rf "$HOME/Applications/FloatKey.app"
[ "${1:-}" = "--purge" ] && defaults delete local.floatkey 2>/dev/null
echo "FloatKey removed. You can also remove it from System Settings > Privacy & Security > Accessibility."
