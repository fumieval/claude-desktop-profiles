#!/bin/bash
# Builds an ad-hoc re-signed copy of /Applications/Claude.app with its own name, bundle ID and icon,
# so the extra profile gets a distinct Dock icon. The launcher reruns this after every Claude update.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/../Resources/profile.env"   # defines NAME and SLUG

SRC=/Applications/Claude.app
RT="$HOME/Applications/.claude-$SLUG-runtime"
DST="$RT/Claude $NAME.app"
TMP="$RT/.building.app"

mkdir -p "$RT"
rm -rf "$TMP"
cp -cR "$SRC" "$TMP"   # APFS clone: instant and shares disk blocks with the original
xattr -dr com.apple.quarantine "$TMP" 2>/dev/null || true
cp "$DIR/../Resources/AppIcon.icns" "$TMP/Contents/Resources/electron.icns"

P="$TMP/Contents/Info.plist"
# CFBundleName must stay "Claude": Electron finds its helper apps by that name.
plutil -replace CFBundleDisplayName -string "Claude $NAME" "$P"
plutil -replace CFBundleIdentifier -string "com.anthropic.claudefordesktop.$SLUG" "$P"
# The icon in Assets.car (CFBundleIconName) wins over CFBundleIconFile, so drop it to use our .icns.
plutil -remove CFBundleIconName "$P" 2>/dev/null || true
# Leave claude:// links and file associations to the real Claude.
plutil -remove CFBundleURLTypes "$P" 2>/dev/null || true
plutil -remove CFBundleDocumentTypes "$P" 2>/dev/null || true

# Keep the main binary's entitlements except those only Anthropic's team signature may carry;
# an ad-hoc signed binary with them is killed at launch.
ENT="$RT/.entitlements.plist"
codesign -d --entitlements - --xml "$SRC/Contents/MacOS/Claude" 2>/dev/null > "$ENT"
for k in com.apple.application-identifier com.apple.developer.team-identifier keychain-access-groups; do
  # PlistBuddy, not plutil: plutil reads the dots in these keys as a key path.
  /usr/libexec/PlistBuddy -c "Delete :$k" "$ENT" 2>/dev/null || true
done

# Re-sign only the outer bundle; nested helpers and frameworks keep Anthropic's signatures.
codesign --force --sign - --entitlements "$ENT" "$TMP"
codesign --verify --strict "$TMP"

rm -rf "$DST"
mv "$TMP" "$DST"
plutil -extract CFBundleVersion raw "$SRC/Contents/Info.plist" > "$RT/source-version"
