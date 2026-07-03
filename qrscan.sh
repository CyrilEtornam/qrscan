#!/usr/bin/env bash
#
# qrscan.sh - Select a screen region, decode any QR code in it, copy result to clipboard.
#
# Requires (install what's relevant to your session type):
#   Wayland: grim slurp zbar-tools wl-clipboard libnotify-bin
#   X11:     maim slop zbar-tools xclip libnotify-bin
#
# Debian/Ubuntu install commands:
#   Wayland: sudo apt install grim slurp zbar-tools wl-clipboard libnotify-bin
#   X11:     sudo apt install maim slop zbar-tools xclip libnotify-bin

set -euo pipefail

TMP_IMG="$(mktemp --suffix=.png)"
cleanup() { rm -f "$TMP_IMG"; }
trap cleanup EXIT

notify() {
    if command -v notify-send &>/dev/null; then
        notify-send "QR Scanner" "$1"
    else
        echo "$1"
    fi
}

# --- 1. Capture the selected region ---
SESSION_TYPE="${XDG_SESSION_TYPE:-}"

if [ "$SESSION_TYPE" = "wayland" ]; then
    command -v grim &>/dev/null && command -v slurp &>/dev/null || {
        notify "Missing grim/slurp. Install: sudo apt install grim slurp"
        exit 1
    }
    grim -g "$(slurp)" "$TMP_IMG" || { notify "Selection cancelled."; exit 1; }
else
    command -v maim &>/dev/null && command -v slop &>/dev/null || {
        notify "Missing maim/slop. Install: sudo apt install maim slop"
        exit 1
    }
    maim -s "$TMP_IMG" || { notify "Selection cancelled."; exit 1; }
fi

# --- 2. Decode the QR code ---
command -v zbarimg &>/dev/null || {
    notify "Missing zbarimg. Install: sudo apt install zbar-tools"
    exit 1
}

RESULT="$(zbarimg --quiet --raw "$TMP_IMG" 2>/dev/null || true)"

if [ -z "$RESULT" ]; then
    notify "No QR code found in the selected area."
    exit 1
fi

# --- 3. Copy to clipboard ---
if [ "$SESSION_TYPE" = "wayland" ] && command -v wl-copy &>/dev/null; then
    printf '%s' "$RESULT" | wl-copy
elif command -v xclip &>/dev/null; then
    printf '%s' "$RESULT" | xclip -selection clipboard
else
    notify "Clipboard tool not found (wl-copy/xclip). Result: $RESULT"
fi

# --- 4. Notify with result, offer to open if it's a URL ---
notify "Copied to clipboard: $RESULT"

if [[ "$RESULT" =~ ^https?:// ]]; then
    xdg-open "$RESULT" &>/dev/null &
fi

echo "$RESULT"