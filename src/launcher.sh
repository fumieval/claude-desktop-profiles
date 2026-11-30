#!/bin/bash
# Launcher for one extra Claude Desktop profile.
# Brings the profile's window to the front if it is already running; otherwise starts it.
# Rebuilds the profile's app copy first whenever /Applications/Claude.app has been updated.
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/../Resources/profile.env"   # defines NAME and SLUG

RT="$HOME/Applications/.claude-$SLUG-runtime"
APP="$RT/Claude $NAME.app"
BIN="$APP/Contents/MacOS/Claude"
PROFILE_ARG="--user-data-dir=$HOME/Library/Application Support/Claude-$NAME"

PID=$(ps -axo pid=,command= | awk -v want="$BIN $PROFILE_ARG" '{pid=$1; sub(/^ *[0-9]+ /,""); if ($0==want) {print pid; exit}}')
if [ -n "$PID" ]; then
  exec "$DIR/activate-pid" "$PID"
fi

SRC_VER=$(plutil -extract CFBundleVersion raw /Applications/Claude.app/Contents/Info.plist)
if [ ! -x "$BIN" ] || [ "$(cat "$RT/source-version" 2>/dev/null)" != "$SRC_VER" ]; then
  if ! "$DIR/build-runtime" >"$RT.log" 2>&1; then
    # Fall back to the regular app (without the custom icon) if the copy cannot be built.
    exec /usr/bin/open -n -a /Applications/Claude.app --args "$PROFILE_ARG"
  fi
fi
exec /usr/bin/open -n -a "$APP" --args "$PROFILE_ARG"
