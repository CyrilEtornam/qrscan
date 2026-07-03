#!/usr/bin/env bash
#
# qrscan.sh - Select a screen region, decode any QR code in it, copy result to clipboard.
#
# Requires (install what's relevant to your setup):
#   GNOME (Wayland or X11): libglib2.0-bin (gdbus) zbar-tools wl-clipboard (or xclip) libnotify-bin
#   Sway/other wlroots compositor: grim slurp zbar-tools wl-clipboard libnotify-bin
#   Other X11 (non-GNOME): maim slop zbar-tools xclip libnotify-bin
#
# Debian/Ubuntu install commands:
#   GNOME:  sudo apt install libglib2.0-bin zbar-tools wl-clipboard libnotify-bin
#   Sway:   sudo apt install grim slurp zbar-tools wl-clipboard libnotify-bin
#   Other:  sudo apt install maim slop zbar-tools xclip libnotify-bin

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
DESKTOP="${XDG_CURRENT_DESKTOP:-}"

if echo "$DESKTOP" | grep -qi "gnome"; then
    # GNOME's Mutter compositor doesn't support the wlr-layer-shell protocol
    # that grim/slurp depend on. Talk to GNOME Shell's own Screenshot D-Bus
    # interface directly via gdbus, this avoids depending on the gnome-screenshot
    # binary, which can break under snap library path conflicts.
    command -v gdbus &>/dev/null || {
        notify "Missing gdbus. Install: sudo apt install libglib2.0-bin"
        exit 1
    }

    SELECT_RAW="$(gdbus call --session \
        --dest org.gnome.Shell.Screenshot \
        --object-path /org/gnome/Shell/Screenshot \
        --method org.gnome.Shell.Screenshot.SelectArea 2>/dev/null)" \
        || { notify "Selection cancelled."; exit 1; }

    # SELECT_RAW looks like: (645, 213, 400, 300)
    SELECT_RAW="${SELECT_RAW//[()]/}"
    IFS=',' read -r X Y W H <<< "$SELECT_RAW"
    X="${X// /}"; Y="${Y// /}"; W="${W// /}"; H="${H// /}"

    if [ -z "$W" ] || [ "$W" = "0" ]; then
        notify "Selection cancelled or empty."
        exit 1
    fi

    gdbus call --session \
        --dest org.gnome.Shell.Screenshot \
        --object-path /org/gnome/Shell/Screenshot \
        --method org.gnome.Shell.Screenshot.ScreenshotArea \
        "$X" "$Y" "$W" "$H" false "$TMP_IMG" >/dev/null \
        || { notify "Screenshot capture failed."; exit 1; }

    [ -s "$TMP_IMG" ] || { notify "Selection cancelled."; exit 1; }
elif [ "$SESSION_TYPE" = "wayland" ]; then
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