#!/bin/bash
# Installs a launcher for an extra Claude Desktop profile.
# Usage: ./install.sh [NAME] [HUE]
#   NAME  profile name, letters, digits and spaces (default: Work)
#         -> launcher "~/Applications/Claude NAME.app", data in "~/Library/Application Support/Claude-NAME"
#   HUE   icon hue rotation in radians (default: 3.4, which turns the orange icon blue)
set -euo pipefail

NAME="${1:-Work}"
HUE="${2:-3.4}"
if ! [[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ ]*$ ]]; then
  echo "NAME may contain only letters, digits and spaces: $NAME" >&2; exit 2
fi
SLUG=$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')

[ -d /Applications/Claude.app ] || { echo "Claude Desktop is not installed in /Applications." >&2; exit 1; }
command -v swiftc >/dev/null || { echo "swiftc not found. Install the Xcode Command Line Tools: xcode-select --install" >&2; exit 1; }

REPO="$(cd "$(dirname "$0")" && pwd)"
L="$HOME/Applications/Claude $NAME.app"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Building tools..."
swiftc -O "$REPO/src/activate-pid.swift" -o "$WORK/activate-pid"
swiftc -O "$REPO/src/hue-shift.swift" -o "$WORK/hue-shift"

echo "Making the icon..."
iconutil -c iconset /Applications/Claude.app/Contents/Resources/electron.icns -o "$WORK/src.iconset"
mkdir "$WORK/AppIcon.iconset"
for f in "$WORK/src.iconset"/*.png; do
  "$WORK/hue-shift" "$f" "$WORK/AppIcon.iconset/$(basename "$f")" "$HUE"
done
iconutil -c icns "$WORK/AppIcon.iconset" -o "$WORK/AppIcon.icns"

echo "Installing $L..."
rm -rf "$L"
mkdir -p "$L/Contents/MacOS" "$L/Contents/Resources"
cp "$WORK/activate-pid" "$L/Contents/MacOS/activate-pid"
cp "$REPO/src/launcher.sh" "$L/Contents/MacOS/launcher"
cp "$REPO/src/build-runtime.sh" "$L/Contents/MacOS/build-runtime"
chmod +x "$L/Contents/MacOS/"*
cp "$WORK/AppIcon.icns" "$L/Contents/Resources/AppIcon.icns"
printf 'NAME=%q\nSLUG=%q\n' "$NAME" "$SLUG" > "$L/Contents/Resources/profile.env"
cat > "$L/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Claude $NAME</string>
  <key>CFBundleDisplayName</key><string>Claude $NAME</string>
  <key>CFBundleIdentifier</key><string>local.claude-profile-launcher.$SLUG</string>
  <key>CFBundleExecutable</key><string>launcher</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - "$L" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$L"

# Make the next launch rebuild the app copy, so a new icon or script takes effect.
rm -f "$HOME/Applications/.claude-$SLUG-runtime/source-version"

echo "Done. Open \"Claude $NAME\" from Spotlight or Launchpad."
