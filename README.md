# defi_config

My settings for [Defi](https://github.com/qeude/Defi), a scrolling tiling window manager for macOS. Made with Defi 0.19.0.

## Install

```
xcode-select --install   # once, if you don't have the tools
gh repo clone azterixx/defi_config && ./defi_config/install.sh
```

Then allow Defi in System Settings > Privacy & Security: Accessibility and Screen Recording.
The script saves your old `config.toml` as a backup.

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
| Command + Tab | Recent windows |
| Front side mouse button + drag | Left/right = windows, up/down = desktops; a quick flick is enough. Works in the Overview too, after the first use since Defi started |
| Back side mouse button | Overview |

Trackpad: three fingers = windows, four fingers = Overview.
The macOS top bar is hidden; move the pointer to the top edge to see it.

## Files

- `config.toml`: Defi settings
- `drag.swift`: the side mouse button. It sends Defi the same finger touches as a trackpad swipe, through private macOS calls. If a macOS update breaks them, it makes plain jumps instead. It starts at the first press and stays until Defi quits; its last drags are in `$TMPDIR/defi-drag.log`
- `hide-window.swift`, `show-hidden-windows.swift`: hide windows and bring them back
- `macos-cmd-tab.swift`: turns the macOS Command+Tab off while Defi runs

## Remove

```
launchctl bootout gui/$(id -u)/local.defi.cmd-tab
rm ~/Library/LaunchAgents/local.defi.cmd-tab.plist
rm "$(brew --prefix)"/bin/{hide-window,show-hidden-windows}
brew uninstall --cask defi
```

Then turn the four-finger swipe back on in System Settings > Trackpad, and the top bar in System Settings (search for "menu bar").
