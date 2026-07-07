#!/usr/bin/env bash
#
# qrscan.sh - Select a screen region, decode any QR code in it, copy result to clipboard.
#
# Requires (install what's relevant to your setup):
#   GNOME (Wayland or X11): python3-gi (usually preinstalled) zbar-tools wl-clipboard (or xclip) libnotify-bin
#   Sway/other wlroots compositor: grim slurp zbar-tools wl-clipboard libnotify-bin
#   Other X11 (non-GNOME): maim slop zbar-tools xclip libnotify-bin
#
# Optional: zxing-cpp-tools (ZXingReader). zbar's binarizer sometimes fails on
# colored/branded QR codes that aren't plain black-on-white; ZXing's is more
# tolerant and is used as a fallback when zbarimg finds nothing.
#
# Debian/Ubuntu install commands:
#   GNOME:    sudo apt install python3-gi zbar-tools wl-clipboard libnotify-bin
#   Sway:     sudo apt install grim slurp zbar-tools wl-clipboard libnotify-bin
#   Other:    sudo apt install maim slop zbar-tools xclip libnotify-bin
#   Optional: sudo apt install zxing-cpp-tools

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
    # GNOME's Mutter compositor doesn't support the wlr protocols that
    # grim/slurp depend on, and since GNOME 41 the shell's private
    # org.gnome.Shell.Screenshot D-Bus API rejects non-allowlisted callers
    # with AccessDenied. The sanctioned route is the XDG desktop portal,
    # whose async Response signal must arrive on the same bus connection
    # that made the request - impossible with one-shot gdbus calls, hence
    # the python3/Gio helper. Prefer /usr/bin/python3: the distro python
    # ships python3-gi, while a python3 earlier in PATH may not.
    PYTHON=""
    for cand in /usr/bin/python3 python3; do
        if command -v "$cand" &>/dev/null && "$cand" -c 'import gi' 2>/dev/null; then
            PYTHON="$cand"
            break
        fi
    done
    [ -n "$PYTHON" ] || {
        notify "Missing python3-gi. Install: sudo apt install python3-gi"
        exit 1
    }

    PORTAL_FILE="$("$PYTHON" - <<'PYEOF'
import sys
import gi
from gi.repository import Gio, GLib

bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
sender = bus.get_unique_name()[1:].replace(".", "_")
token = "qrscan%u" % GLib.random_int_range(1, 2**31 - 1)
req_path = "/org/freedesktop/portal/desktop/request/%s/%s" % (sender, token)

loop = GLib.MainLoop()
out = {}

def on_response(_bus, _sender, _path, _iface, _signal, params):
    out["code"] = params[0]
    out["results"] = params[1]
    loop.quit()

def subscribe(path):
    bus.signal_subscribe(
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Request",
        "Response",
        path,
        None,
        Gio.DBusSignalFlags.NONE,
        on_response,
    )

subscribe(req_path)

reply = bus.call_sync(
    "org.freedesktop.portal.Desktop",
    "/org/freedesktop/portal/desktop",
    "org.freedesktop.portal.Screenshot",
    "Screenshot",
    GLib.Variant("(sa{sv})", ("", {
        "handle_token": GLib.Variant("s", token),
        "interactive": GLib.Variant("b", True),
    })),
    GLib.VariantType("(o)"),
    Gio.DBusCallFlags.NONE,
    -1,
    None,
)

# Older portals may return a handle that differs from the predicted path.
if reply[0] != req_path:
    subscribe(reply[0])

GLib.timeout_add_seconds(120, loop.quit)
loop.run()

if out.get("code") != 0 or "uri" not in out.get("results", {}):
    sys.exit(1)

path = Gio.File.new_for_uri(out["results"]["uri"]).get_path()
if not path:
    sys.exit(1)
print(path)
PYEOF
)" || { notify "Selection cancelled."; exit 1; }

    mv -f "$PORTAL_FILE" "$TMP_IMG"
    [ -s "$TMP_IMG" ] || { notify "Screenshot capture failed."; exit 1; }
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

if [ -z "$RESULT" ] && command -v ZXingReader &>/dev/null; then
    ZXING_LINE="$(ZXingReader -1 "$TMP_IMG" 2>/dev/null || true)"
    if [[ "$ZXING_LINE" =~ \"(.*)\"$ ]]; then
        RESULT="${BASH_REMATCH[1]}"
    fi
fi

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