# qrscan

Select a region of your screen, decode any QR code in it, and copy the result to your clipboard — all from a single keyboard shortcut. No screenshot app, no phone camera, no uploading images to random websites.

- Works on GNOME (Wayland or X11), Sway/wlroots compositors, and other X11 window managers
- Copies the decoded text straight to your clipboard
- Sends a desktop notification with the result
- Auto-opens the result in your browser if it's a URL

## How it works

```
qrscan
   │
   ├─ 1. Capture: you drag-select a region of the screen
   ├─ 2. Decode:  zbarimg reads any QR code in that region (ZXingReader as fallback)
   ├─ 3. Copy:    the decoded text goes to your clipboard
   └─ 4. Notify:  a notification shows the result (opens it if it's a URL)
```

Screen capture is backend-specific and auto-detected at runtime:

| Environment | Capture method |
|---|---|
| GNOME (Wayland or X11) | [XDG Desktop Portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Screenshot.html) `Screenshot` request, driven via a Python/[PyGObject](https://pygobject.gnome.org/) helper |
| Sway / other wlroots compositors | [`grim`](https://sr.ht/~emersion/grim/) + [`slurp`](https://github.com/emersion/slurp) |
| Other X11 window managers | [`maim`](https://github.com/naelstrof/maim) + [`slop`](https://github.com/naelstrof/slop) |

GNOME's Mutter compositor doesn't implement the wlr-layer-shell protocol that `grim`/`slurp` need, and GNOME Shell's private screenshot D-Bus API has rejected non-allowlisted callers since GNOME 41. The portal is the only route GNOME still permits for third-party screenshot requests, so that's what this script uses there.

Decoding uses [`zbarimg`](https://github.com/mchehab/zbar) first. If it finds nothing, and [`ZXingReader`](https://github.com/zxing-cpp/zxing-cpp) is installed, that's tried as a fallback — `zbar`'s binarizer can fail on QR codes that aren't plain black-on-white (colored, branded, or logo-embedded codes), while ZXing's is more tolerant of those.

## Requirements

Install whichever set matches your setup:

| Environment | Packages (Debian/Ubuntu) |
|---|---|
| GNOME | `sudo apt install python3-gi zbar-tools wl-clipboard libnotify-bin` |
| Sway / wlroots | `sudo apt install grim slurp zbar-tools wl-clipboard libnotify-bin` |
| Other X11 | `sudo apt install maim slop zbar-tools xclip libnotify-bin` |

`python3-gi` ships preinstalled on most GNOME desktops. `libnotify-bin` is optional — without it, results print to stdout instead of a desktop notification.

Optional, for better decoding of colored/branded QR codes:

```bash
sudo apt install zxing-cpp-tools
```

## Install

```bash
git clone https://github.com/CyrilEtornam/qrscan.git
cd qrscan
./install.sh
```

This copies `qrscan.sh` to `~/.local/bin/qrscan` and makes it executable. Make sure `~/.local/bin` is on your `PATH`.

## Usage

Run it directly:

```bash
qrscan
```

Or, better, bind it to a keyboard shortcut so it's always one keypress away.

### GNOME

1. **Settings → Keyboard → Keyboard Shortcuts → View and Customize Shortcuts → Custom Shortcuts → Add Shortcut**
2. Name: `QR Scanner`, Command: `/home/YOUR_USER/.local/bin/qrscan`
3. Set your preferred key combo (e.g. `Super+Shift+Q`)

Or from the command line:

```bash
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybindings \
  "['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/']"

gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/ \
  name 'QR Scanner'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/ \
  command '/home/YOUR_USER/.local/bin/qrscan'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/ \
  binding '<Super><Shift>q'
```

If a freshly-added shortcut doesn't fire, log out and back in — GNOME's settings daemon sometimes needs a restart to pick up new custom keybindings.

### Sway

Add to `~/.config/sway/config`:

```
bindsym $mod+Shift+q exec qrscan
```

## License

No license has been set for this project yet.
