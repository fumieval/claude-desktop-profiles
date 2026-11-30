#!/bin/bash
# Removes a profile launcher and its app copy.
# Usage: ./uninstall.sh [NAME] [--delete-data]
#   --delete-data  also deletes "~/Library/Application Support/Claude-NAME" (signs that account out)
set -euo pipefail

NAME="Work"; DELETE_DATA=0
for a in "$@"; do
  case "$a" in
    --delete-data) DELETE_DATA=1 ;;
    *) NAME="$a" ;;
  esac
done
SLUG=$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')
RT="$HOME/Applications/.claude-$SLUG-runtime"

if pgrep -f "$RT/Claude $NAME.app/Contents/MacOS/Claude " >/dev/null; then
  echo "Claude $NAME is running. Quit it first." >&2; exit 1
fi

rm -rf "$HOME/Applications/Claude $NAME.app" "$RT" "$RT.log"
echo "Removed the Claude $NAME launcher and app copy."
if [ "$DELETE_DATA" = 1 ]; then
  rm -rf "$HOME/Library/Application Support/Claude-$NAME"
  echo "Deleted the Claude $NAME profile data."
else
  echo "Profile data kept in ~/Library/Application Support/Claude-$NAME (use --delete-data to remove it)."
fi
