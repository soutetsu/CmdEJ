#!/bin/bash
# Unregister CmdEJ from login startup, delete the app and plist, and clear its permission records
set -euo pipefail

LABEL="local.cmdej"
APP="$HOME/Applications/CmdEJ.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
LEGACY_BIN="$HOME/bin/cmdej"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
# Clear CmdEJ's own permission records while the app is still registered
tccutil reset All "$LABEL" >/dev/null 2>&1 || true
"$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
rm -rf "$APP"
rm -f "$PLIST" "$LEGACY_BIN"

echo "Uninstalled."
echo "If any CmdEJ or cmdej entries remain in System Settings > Privacy & Security > Input Monitoring or Accessibility, remove them with the - button."
