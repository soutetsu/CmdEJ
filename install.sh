#!/bin/bash
# Build CmdEJ as ~/Applications/CmdEJ.app and register it to start at login
set -euo pipefail
cd "$(dirname "$0")"

LABEL="local.cmdej"
APP="$HOME/Applications/CmdEJ.app"
BIN="$APP/Contents/MacOS/cmdej"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
LEGACY_BIN="$HOME/bin/cmdej"

if ! command -v swiftc >/dev/null 2>&1; then
    echo "swiftc not found. Run xcode-select --install first." >&2
    exit 1
fi

echo "Stopping the running copy, if any..."
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true

echo "Building..."
BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT
swiftc -O -swift-version 5 cmdej.swift -o "$BUILD_DIR/cmdej"

echo "Creating $APP..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents"
cp "$BUILD_DIR/cmdej" "$BIN"
chmod 755 "$BIN"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>$LABEL</string>
    <key>CFBundleName</key>
    <string>CmdEJ</string>
    <key>CFBundleExecutable</key>
    <string>cmdej</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>LSBackgroundOnly</key>
    <true/>
</dict>
</plist>
EOF
codesign --force --sign - --identifier "$LABEL" "$APP"
"$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true

# A rebuilt binary has a new code hash, so permissions granted to the previous
# build no longer match. Clear CmdEJ's own permission records (and nothing else)
# so that macOS asks again instead of silently refusing.
echo "Clearing permission records of the previous build..."
tccutil reset All "$LABEL" >/dev/null 2>&1 || true

# Remove the old single-binary install from earlier versions
if [[ -e "$LEGACY_BIN" ]]; then
    echo "Removing the old binary $LEGACY_BIN..."
    rm -f "$LEGACY_BIN"
fi

echo "Registering LaunchAgent..."
sed "s|__BIN__|$BIN|g" "$LABEL.plist.template" > "$PLIST"
launchctl bootstrap "$DOMAIN" "$PLIST"

cat <<EOF

Installed: $APP

Allow CmdEJ in these two places (if it is not listed, add $APP with the + button):
  System Settings > Privacy & Security > Input Monitoring
  System Settings > Privacy & Security > Accessibility

After allowing, restart it with:
  launchctl kickstart -k $DOMAIN/$LABEL

View logs with ./log.sh (Ctrl+C to quit).
EOF
