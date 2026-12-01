#!/bin/bash
# Installs a launcher for an extra Claude Desktop profile.
#
#   ./install.sh               interactive setup: asks for a name and an icon color, with a preview
#   ./install.sh NAME [HUE]    no questions; HUE rotates the icon's hue in radians (default 3.4, blue)
#
# NAME may contain letters, digits and spaces. The launcher is "~/Applications/Claude NAME.app" and
# the profile data lives in "~/Library/Application Support/Claude-NAME".
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
DEFAULT_NAME="Work"
DEFAULT_HUE="3.4"

# Presets: label and hue rotation in radians, chosen to stay clearly apart from Claude's own orange.
PRESET_LABELS=(Blue Periwinkle Purple Pink Rose Gold Green Teal)
PRESET_HUES=(3.4 3.9 4.4 5.4 5.9 0.6 1.5 2.8)

die() { echo "$*" >&2; exit 1; }
slug_of() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr ' ' '-'; }
valid_name() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9\ ]*$ ]]; }
valid_hue() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]; }

# ---------------------------------------------------------------- preparation

[ -d /Applications/Claude.app ] || die "Claude Desktop is not installed in /Applications."
command -v swiftc >/dev/null || die "swiftc not found. Install the Xcode Command Line Tools: xcode-select --install"

WORK="$(mktemp -d)"
QL_PID=""
cleanup() { [ -n "$QL_PID" ] && kill "$QL_PID" 2>/dev/null; rm -rf "$WORK"; }
trap cleanup EXIT

prepare() {
  exec 3<&0 </dev/null   # keep the build tools from reading the user's keystrokes
  swiftc -O "$REPO/src/activate-pid.swift" -o "$WORK/activate-pid"
  swiftc -O "$REPO/src/icon-tool.swift" -o "$WORK/icon-tool"
  swiftc -O "$REPO/src/link-router.swift" -o "$WORK/link-router" 2>/dev/null   # silences deprecation warnings
  iconutil -c iconset /Applications/Claude.app/Contents/Resources/electron.icns -o "$WORK/src.iconset"
  exec 0<&3 3<&-
}

# ---------------------------------------------------------------- terminal output

if [ -t 1 ]; then
  BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'
else
  BOLD=""; DIM=""; RESET=""
fi

# Image support: iTerm2's inline images (iTerm2, WezTerm) or the kitty graphics protocol (kitty, Ghostty).
IMAGE_PROTOCOL=none
case "${TERM_PROGRAM:-}" in
  iTerm.app|WezTerm) IMAGE_PROTOCOL=iterm ;;
  ghostty) IMAGE_PROTOCOL=kitty ;;
esac
if [ "${TERM:-}" = xterm-kitty ] || [ -n "${KITTY_WINDOW_ID:-}" ]; then IMAGE_PROTOCOL=kitty; fi

TRUECOLOR=0
case "${COLORTERM:-}" in truecolor|24bit) TRUECOLOR=1 ;; esac
[ "$IMAGE_PROTOCOL" != none ] && TRUECOLOR=1

# Prints a background-colored block WIDTH cells wide.
swatch_block() { # r g b width
  local r=$1 g=$2 b=$3 width=$4 fill
  fill=$(printf '%*s' "$width" '')
  if [ "$TRUECOLOR" = 1 ]; then
    printf '\033[48;2;%d;%d;%dm%s\033[0m' "$r" "$g" "$b" "$fill"
  else
    printf '\033[48;5;%dm%s\033[0m' $((16 + 36 * ((r * 5 + 127) / 255) + 6 * ((g * 5 + 127) / 255) + (b * 5 + 127) / 255)) "$fill"
  fi
}

swatch_for() { # hue width
  local r g b
  read -r r g b < <("$WORK/icon-tool" swatch "$WORK/src.iconset/icon_32x32.png" "$1")
  swatch_block "$r" "$g" "$b" "$2"
}

preview_png() { # hue -> path of a tinted 256 px icon
  local out="$WORK/preview-$1.png"
  [ -f "$out" ] || "$WORK/icon-tool" tint "$WORK/src.iconset/icon_256x256.png" "$out" "$1"
  printf '%s' "$out"
}

show_preview() { # hue
  local png data chunk
  png=$(preview_png "$1")
  echo
  case "$IMAGE_PROTOCOL" in
    iterm)
      printf '   \033]1337;File=inline=1;width=12;preserveAspectRatio=1:%s\a\n' "$(base64 -i "$png" | tr -d '\n')"
      ;;
    kitty)
      data=$(base64 -i "$png" | tr -d '\n')
      printf '   '
      while [ ${#data} -gt 4096 ]; do
        chunk=${data:0:4096}; data=${data:4096}
        if [ -z "${first_sent:-}" ]; then printf '\033_Ga=T,f=100,c=12,r=6,m=1;%s\033\\' "$chunk"; first_sent=1
        else printf '\033_Gm=1;%s\033\\' "$chunk"; fi
      done
      if [ -z "${first_sent:-}" ]; then printf '\033_Ga=T,f=100,c=12,r=6;%s\033\\' "$data"
      else printf '\033_Gm=0;%s\033\\' "$data"; fi
      unset first_sent
      printf '\n'
      ;;
    *)
      local i
      for i in 1 2 3; do printf '   '; swatch_for "$1" 16; printf '\n'; done
      ;;
  esac
}

open_quick_look() { # hue
  [ -n "$QL_PID" ] && kill "$QL_PID" 2>/dev/null
  qlmanage -p "$(preview_png "$1")" >/dev/null 2>&1 &
  QL_PID=$!
}

close_quick_look() {
  if [ -n "$QL_PID" ]; then kill "$QL_PID" 2>/dev/null || true; QL_PID=""; fi
}

# ---------------------------------------------------------------- wizard

installed_profiles() {
  local app
  for app in "$HOME/Applications"/Claude\ *.app; do
    [ -f "$app/Contents/Resources/profile.env" ] || continue
    ( source "$app/Contents/Resources/profile.env"; printf '%s\n' "$NAME" )
  done
  return 0
}

ask() { # prompt default -> answer (default when empty)
  local answer
  read -r -p "$1" answer || die $'\nCancelled.'
  printf '%s' "${answer:-$2}"
}

wizard() {
  local existing current_hue="" choice i label hue answer
  echo
  echo "${BOLD}Claude Desktop: set up an extra profile${RESET}"
  echo "${DIM}Each profile signs in separately and gets its own launcher and Dock icon.${RESET}"

  existing=$(installed_profiles)
  if [ -n "$existing" ]; then
    echo
    echo "Installed profiles: $(printf '%s' "$existing" | paste -sd ',' - | sed 's/,/, /g')"
  fi

  # Name
  echo
  while :; do
    NAME=$(ask "Profile name [$DEFAULT_NAME]: " "$DEFAULT_NAME")
    valid_name "$NAME" && break
    echo "  Use letters, digits and spaces only, starting with a letter or digit."
  done
  if [ -f "$HOME/Applications/Claude $NAME.app/Contents/Resources/profile.env" ]; then
    current_hue=$(source "$HOME/Applications/Claude $NAME.app/Contents/Resources/profile.env"; printf '%s' "${HUE:-}")
    echo "  \"Claude $NAME\" is already installed. Its launcher and icon will be replaced; the sign-in is kept."
  fi

  # Color
  echo
  echo "Icon color:"
  local default_choice=1
  for i in "${!PRESET_LABELS[@]}"; do
    label=${PRESET_LABELS[$i]}
    [ "${PRESET_HUES[$i]}" = "$current_hue" ] && { label="$label ${DIM}(current)${RESET}"; default_choice=$((i + 1)); }
    printf '  %d) ' $((i + 1)); swatch_for "${PRESET_HUES[$i]}" 6; printf ' %s\n' "$label"
  done
  echo "  c) Custom: enter a hue rotation in radians (0 to 6.28)"

  while :; do
    echo
    choice=$(ask "Choose [$default_choice]: " "$default_choice")
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#PRESET_LABELS[@]} ]; then
      hue=${PRESET_HUES[$((choice - 1))]}; label=${PRESET_LABELS[$((choice - 1))]}
    elif [ "$choice" = c ] || [ "$choice" = C ]; then
      hue=$(ask "Hue rotation in radians: " "")
      valid_hue "$hue" || { echo "  Enter a number such as 2.2."; continue; }
      label="Custom ($hue)"
    else
      echo "  Enter a number from 1 to ${#PRESET_LABELS[@]}, or c."; continue
    fi

    show_preview "$hue"
    while :; do
      if [ "$IMAGE_PROTOCOL" = none ]; then
        answer=$(ask "Use $label? [Y]es / [n]o, pick again / [p]review the full icon: " y)
      else
        answer=$(ask "Use $label? [Y]es / [n]o, pick again: " y)
      fi
      case "$answer" in
        [Yy]*) close_quick_look; HUE=$hue; break 2 ;;
        [Nn]*) close_quick_look; break ;;
        [Pp]*) open_quick_look "$hue"; echo "  Opened a preview window. Answer here when you have looked." ;;
        *) ;;
      esac
    done
  done

  # Confirm
  echo
  printf 'Install %s"Claude %s"%s with the ' "$BOLD" "$NAME" "$RESET"; swatch_for "$HUE" 2; printf ' %s icon? ' "$label"
  answer=$(ask "[Y/n]: " y)
  case "$answer" in [Yy]*) ;; *) die "Cancelled. Nothing was installed." ;; esac
}

# ---------------------------------------------------------------- install

install_profile() {
  local slug L
  slug=$(slug_of "$NAME")
  L="$HOME/Applications/Claude $NAME.app"

  mkdir -p "$WORK/AppIcon.iconset"
  local f
  for f in "$WORK/src.iconset"/*.png; do
    "$WORK/icon-tool" tint "$f" "$WORK/AppIcon.iconset/$(basename "$f")" "$HUE"
  done
  iconutil -c icns "$WORK/AppIcon.iconset" -o "$WORK/AppIcon.icns"

  rm -rf "$L"
  mkdir -p "$L/Contents/MacOS" "$L/Contents/Resources"
  cp "$WORK/activate-pid" "$L/Contents/MacOS/activate-pid"
  cp "$REPO/src/launcher.sh" "$L/Contents/MacOS/launcher"
  cp "$REPO/src/build-runtime.sh" "$L/Contents/MacOS/build-runtime"
  chmod +x "$L/Contents/MacOS/"*
  cp "$WORK/AppIcon.icns" "$L/Contents/Resources/AppIcon.icns"
  printf 'NAME=%q\nSLUG=%q\nHUE=%q\n' "$NAME" "$slug" "$HUE" > "$L/Contents/Resources/profile.env"
  cat > "$L/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Claude $NAME</string>
  <key>CFBundleDisplayName</key><string>Claude $NAME</string>
  <key>CFBundleIdentifier</key><string>local.claude-profile-launcher.$slug</string>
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
  rm -f "$HOME/Applications/.claude-$slug-runtime/source-version"

  echo
  echo "Installed \"Claude $NAME\". Open it from Spotlight or Launchpad and sign in."
  if pgrep -f "$HOME/Applications/.claude-$slug-runtime/Claude $NAME.app/Contents/MacOS/Claude " >/dev/null; then
    echo "It is running now. Quit it and open it again to see the new icon."
  fi
}

# ---------------------------------------------------------------- link router

# Claude Link Router receives claude:// links (sign-in and MCP authorization callbacks) and opens each
# in the right profile, asking when more than one is running. A LaunchAgent keeps it running.
install_router() {
  local R="$HOME/Applications/Claude Link Router.app"
  local label=local.claude-link-router
  local agent="$HOME/Library/LaunchAgents/$label.plist"

  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -rf "$R"
  mkdir -p "$R/Contents/MacOS"
  cp "$WORK/link-router" "$R/Contents/MacOS/link-router"
  cat > "$R/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Claude Link Router</string>
  <key>CFBundleIdentifier</key><string>$label</string>
  <key>CFBundleExecutable</key><string>link-router</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleURLTypes</key>
  <array><dict>
    <key>CFBundleURLName</key><string>Claude link</string>
    <key>CFBundleURLSchemes</key><array><string>claude</string></array>
  </dict></array>
</dict>
</plist>
EOF
  codesign --force --sign - "$R" 2>/dev/null || true
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$R"

  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$agent" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$R/Contents/MacOS/link-router</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF
  launchctl bootstrap "gui/$(id -u)" "$agent"
  echo "claude:// links now open in the profile you choose (Claude Link Router)."
}

# ---------------------------------------------------------------- main

if [ $# -gt 0 ] || [ ! -t 0 ]; then
  NAME="${1:-$DEFAULT_NAME}"
  HUE="${2:-$DEFAULT_HUE}"
  valid_name "$NAME" || die "NAME may contain only letters, digits and spaces: $NAME"
  valid_hue "$HUE" || die "HUE must be a number of radians, such as 3.4: $HUE"
  echo "Preparing..."
  prepare
  install_profile
  install_router
else
  printf 'Preparing...'
  prepare
  printf '\r\033[K'
  wizard
  install_profile
  install_router
fi
