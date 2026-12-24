# defi_config

My settings for [Defi](https://github.com/qeude/Defi), a scrolling tiling window manager for macOS: simple shortcuts, trackpad swipes, and window switching by holding a side mouse button. Made with Defi 0.19.0.

## Install

You need a Mac with Apple Silicon, macOS 15.4 or newer, and [Homebrew](https://brew.sh). Paste this in Terminal:

```
curl -fsSL https://raw.githubusercontent.com/azterixx/defi_config/main/install.sh | bash
```

Then allow Defi in System Settings > Privacy & Security: **Accessibility** and **Screen Recording**. That's all. To update, run the same command again.

What it changes on your Mac:

- installs Defi, if you don't have it, and replaces its `config.toml` (your old one is saved next to it)
- turns off the macOS three-finger drag and the four-finger Mission Control swipe, so Defi gets them
- hides the top bar, except on a MacBook's own screen
- turns off the macOS Command+Tab while Defi runs (a small helper in the background does this)

## Main shortcuts

`mod` = Control + Option

| Keys | What it does |
| --- | --- |
| mod + ← → | Go to the next window |
| mod + ↑ ↓ | Go to another window in the stack, then to another desktop |
| mod + Command + ← → ↑ ↓ | Take the window or the whole stack with you |
| mod + Shift + ← → | Go to the other screen (add Command to take the window) |
| mod + Command + [ ] | Join or leave a stack |
| mod + A / E | First / last window |
| mod + H, mod + Shift + H | Hide a window, show the hidden windows |
| mod + R, F, O, P | Resize, full width, Overview, pin left |
| mod + Shift + = / - | Taller / shorter window, only in a stack |
| Command + Tab | Recent windows |
| Front side mouse button + drag | Left/right = windows, up/down = desktops; a quick flick is enough. Works in the Overview too, after the first use since Defi started |
| Back side mouse button, Control + ↑ or ↓ | Overview |

Trackpad: three fingers = windows, four fingers = Overview.
The macOS top bar is always visible on the MacBook screen and hidden on other screens; move the pointer to the top edge to see it there.

## Another mouse button

The side button is set for a Logitech G305. If yours does nothing, open Defi > Settings > Keyboard and record your button to see its name, for example `mouse5`. Then change this line in `~/.config/defi/config.toml`. The number at the end is always one less:

```
mouse5 = "spawn-sh ~/.config/defi/drag 4"
```

## Ask Claude

`CLAUDE.md` explains to Claude how everything here works. With [Claude Code](https://claude.com/claude-code):

```
cd ~/.config/defi && claude
```

Then just ask, for example "how do I move a window to another desktop?" or "my side button does nothing". Before you install, you can give Claude the link to this repo and ask what it will change.

## Files

- `CLAUDE.md`: the guide for Claude, also good for people who want the details
- `config.toml`: Defi settings
- `drag.swift`: the side mouse button. It sends Defi the same finger touches as a trackpad swipe, through private macOS calls. If a macOS update breaks them, it makes plain jumps instead. It starts at the first press and stays until Defi quits; its last drags are in `$TMPDIR/defi-drag.log`
- `hide-window.swift`, `show-hidden-windows.swift`: hide windows and bring them back
- `macos-cmd-tab.swift`: turns the macOS Command+Tab, Mission Control on Control+↑ and App Exposé on Control+↓ off while Defi runs, and keeps the top bar on the MacBook screen

## Remove

```
~/.config/defi/uninstall.sh          # keeps Defi
~/.config/defi/uninstall.sh --defi   # removes Defi too
```

It puts your macOS settings back.
