# Guide for Claude

You are helping someone who uses, or wants to use, this Defi setup. Defi (https://github.com/qeude/Defi) is a scrolling tiling window manager for macOS. This repo is one person's settings for it, plus four small Swift programs that add what Defi can't do alone. Everything here was made and checked with Defi 0.19.0 on macOS 27 and an M1 Pro.

The person may be new to window managers. Explain with simple words, name the keys (Control + Option, not only `mod`), and answer for *their* config: read `~/.config/defi/config.toml` first, it may differ from the one here.

## The idea

- Each screen has **desktops** (Defi calls them workspaces) stacked from top to bottom. They are Defi's own, not macOS Spaces.
- Each desktop is a **strip** of columns that goes sideways past the edge of the screen. Opening a window never makes the others smaller: the strip just gets longer, and you scroll along it.
- A **column** holds one window or a **stack** of several, one above the other.
- **Overview** shows all desktops from far away.

So left and right go between windows, up and down go through a stack and then to other desktops. The keyboard, the trackpad and the mouse all follow this rule. Keep it when you suggest new shortcuts.

## All shortcuts

`mod` = Control + Option. Command added = take the window with you. Shift added = the other screen.

| Keys | Command | What it does |
| --- | --- | --- |
| mod + ← → | `focus-column left/right` | next window |
| mod + ↑ ↓ | `focus-window-or-workspace up/down` | next window in the stack, past its end the next desktop |
| mod + Cmd + ← → | `move-column left/right` | move the window along the strip |
| mod + Cmd + ↑ ↓ | `move-column-to-workspace up/down` | move the whole stack to another desktop |
| mod + Shift + arrows | `focus-monitor …` | go to the other screen |
| mod + Shift + Cmd + arrows | `move-column-to-monitor …` | take the window to the other screen |
| mod + 1…9 | `focus-workspace-position N` | go to desktop N |
| mod + Cmd + 1…9 | `move-column-to-workspace-position N` | take the window to desktop N |
| mod + A / E, or Home / End | `focus-column first/last` | first / last window (A and E are for keyboards without Home and End) |
| mod + Cmd + A / E, or Home / End | `move-column first/last` | move the window to the start / end |
| mod + Cmd + [ ] | `consume-or-expel-window left/right` | join a stack, or leave it |
| mod + W | `toggle-column-tabbed-display` | show a stack as tabs |
| mod + R or =, mod + - | `cycle-width next/previous` | next / previous width |
| mod + Shift + =, mod + Shift + - | `set-window-height +10%/-10%` | taller / shorter window, only in a stack (⇧ points up = height) |
| mod + F | `maximize-column` | full width and back |
| mod + C | `center-column` | center the window |
| mod + P | `pin-column left` | keep a window at the left edge |
| mod + O, Control + ↑, Control + ↓ | `toggle-overview` | open or close the Overview |
| mod + H | `spawn-sh hide-window` | hide the window (goes to the Dock) |
| mod + Shift + H | `spawn-sh show-hidden-windows` | list of hidden windows; arrows and Enter, a number, or a click brings one back |
| Cmd + Tab, Cmd + Shift + Tab | `recent-windows next/previous` | recent windows |
| mod + Shift + / | `toggle-cheatsheet` | Defi's list of shortcuts (it also opens when you hold mod) |
| front side mouse button + drag | `spawn-sh ~/.config/defi/drag 5` | left/right = windows, up/down = desktops, also in the Overview |
| back side mouse button | `toggle-overview` | Overview |

Trackpad: three fingers move the strip or change desktops, four fingers up/down open and close the Overview.

`config.toml` holds only the differences from Defi's defaults. `disabled_keys` turns off **built-in** shortcuts that were duplicates or not used. A line in `[keys]` still works on the same keys, so `mod-h` is in both on purpose.

## Files

After install everything lives in `~/.config/defi/`. The repo is only the source.

| File | What it is |
| --- | --- |
| `config.toml` | Defi's settings. Defi reads it again by itself after each save |
| `drag.swift` | the side mouse button |
| `hide-window.swift` | minimizes the focused window; if that fails, hides the app |
| `show-hidden-windows.swift` | the list of hidden windows; runs only while it is open |
| `macos-cmd-tab.swift` | background helper: Command+Tab and the top bar |
| `install.sh`, `uninstall.sh` | see below |
| `CLAUDE.md` | this guide |

Only on the Mac, not in the repo: the built programs without `.swift`; `undo-macos-settings.sh` (old macOS settings, for uninstall); `config.toml.backup-*`; links to `hide-window` and `show-hidden-windows` in Homebrew's `bin`; and the login item `~/Library/LaunchAgents/local.defi.cmd-tab.plist`.

## How the parts work

### Permissions

Defi starts the scripts with `spawn-sh`. macOS counts them as part of Defi, so they use **Defi's** Accessibility permission. That is why they need no permission of their own, and why the same program can fail when you start it from a terminal. `macos-cmd-tab` runs from a LaunchAgent and needs no permission.

### `drag`: a mouse that acts like a trackpad

Usage: `drag <button> [speed]`. Speed is 1.5 by default; 1 means the windows move about as far as the mouse.

1. The first press of the button makes Defi start `drag`. It stays in memory until Defi quits, because an open Overview takes mouse buttons and starts no scripts. A lock file keeps it to one copy; later starts leave at once. So after Defi restarts, the button must be used once outside the Overview before it works inside it.
2. While the button is down, it reads the mouse's movement with a listen-only event tap.
3. It sends Defi trackpad touches: a gesture event (type 29) that carries an IOHID "hand" with as many fingers as `scroll_gesture_fingers` says, plus the ID of the real trackpad. Defi can't tell it from a real swipe, so the windows follow the hand and a flick works.
4. On release it lifts the fingers. Then it sends one more single-finger touch, which ends the swipe even if Defi missed the first lift.

It picks one of three ways at each press:

| `scroll_gesture_fingers` | `scroll_gesture_modifier` | Way |
| --- | --- | --- |
| 3 or 4 | `"none"` or not set | trackpad touches (this setup) |
| 2 | not set | a two-finger scroll with Control + Option (not tested) |
| anything else, or the private calls fail | | jumps: it runs `defi focus-column` / `focus-workspace` |

The touches need a built-in or connected Apple trackpad. A Mac without one gets jumps.

Defi picks the direction itself, once per drag, after about 24 pixels. A slightly slanted drag can so change the desktop.

At the next press `drag` stops by itself if no line in `config.toml` contains `defi/drag`. Its last 200 drags are in `$TMPDIR/defi-drag.log`.

### `macos-cmd-tab watch`

- Turns the macOS Command+Tab, Mission Control on Control+↑ and App Exposé on Control+↓ off while Defi runs, and on when Defi is closed. Without this both switchers react and the focus jumps back, and Control+↑ opens Mission Control, not the Overview.
- Keeps the top bar visible on a MacBook's own screen, while macOS hides it on other screens. macOS has only one setting for all screens, so this uses a private call per display. macOS sometimes drops it without a wake or monitor event, so the helper also checks the bar every 5 seconds and sets it again (two tries, then it waits, because full-screen apps hide the bar on purpose).

`macos-cmd-tab` alone prints the state, `on` and `off` set it by hand.

### Private macOS calls

`drag` and `macos-cmd-tab` use calls that Apple doesn't document (SkyLight, MultitouchSupport, IOHID). A macOS update can break them. Expected result: the drag goes back to jumps, the bar hides on the MacBook too, Command+Tab shows the macOS switcher. If this happens right after an update, suspect these calls first.

## Install and remove

`install.sh` works from a clone and through `curl … | bash`; running it again updates everything. It needs Apple Silicon, macOS 15.4+, Homebrew and the command line tools. It:

1. installs Defi if it is missing,
2. builds the four programs into `~/.config/defi/`,
3. backs up and replaces `config.toml`,
4. turns off the macOS three-finger drag and the four-finger Mission Control swipe, and hides the top bar, after noting the old values,
5. loads the login item and opens Defi.

One step can't be automated: the person must allow Defi in System Settings > Privacy & Security, in Accessibility and Screen Recording. You can't do it for them either.

Before you run it for someone, tell them that it replaces `config.toml` and changes those macOS settings. If they already have a Defi config they like, offer to merge the parts they want instead.

`~/.config/defi/uninstall.sh` removes the scripts and puts the macOS settings back. With `--defi` it removes Defi too.

## Changing settings

Three ways, all fine together: Defi's Settings window, editing the file, or the command line:

```
defi config get layout.gaps
defi config set layout.gaps 8
defi config check        # is the file valid?
defi commands            # everything a shortcut can do
defi help focus-column   # one command
```

Common wishes:

- **Another mouse button.** Record it in Defi > Settings > Keyboard to see its name. The number after `drag` is the button's number minus one: `mouse5 = "spawn-sh ~/.config/defi/drag 4"`.
- **Faster or slower drag.** Add a speed: `"spawn-sh ~/.config/defi/drag 5 2"`, then stop the old copy (below).
- **Windows should stop exactly on a column after a swipe.** `scroll_gesture_snap = true`. It is off here.
- **Widths.** `[layout] preset_column_widths`; the MacBook screen has its own in `[layout.monitors."Built-in Retina Display"]`. The names are in `defi list-workspaces --json`, in `monitors[].name` (`| plutil -extract monitors.0.name raw -` prints the first one).
- **A built-in shortcut back.** Remove it from `disabled_keys`.

Change shortcuts in small steps and say what each one did before. People notice missing keys later.

After you change a script, build it and stop the old copy:

```
cd ~/.config/defi
swiftc -O drag.swift -o drag && pkill -f 'defi/drag [0-9]'                       # starts again at the next press
swiftc -O macos-cmd-tab.swift -o macos-cmd-tab && launchctl kickstart -k gui/$(id -u)/local.defi.cmd-tab
```

## When something is wrong

Start with these. They change nothing:

```
defi doctor
defi config check
defi status | tr ' ' '\n' | grep -E '^(bindings|hotkeys|overview)='
defi trace | tail -50
pgrep -fl 'defi/drag|macos-cmd-tab'
```

| Problem | Look at |
| --- | --- |
| Nothing reacts | `defi doctor`: usually the Accessibility permission, or another window manager is running |
| Clicks do nothing in one part of the screen | A known problem in 0.19.0: if the config is saved while Defi's shortcut list is open, invisible panels can stay and catch clicks. Restart Defi. To avoid it, don't save while Control + Option is held |
| The side button does nothing | Is it `mouse6` on this mouse? Mouse software (Logitech G HUB, BetterMouse and so on) may take the button first |
| The drag jumps | See the table of ways above. Then: did macOS just update? |
| The side button works, but not in the Overview | `pgrep -fl defi/drag` is empty: use the button once outside the Overview |
| All windows fly up or down and are gone | Nothing is closed: the screen went to another desktop. mod + ↑ ↓ goes back, the Overview shows all. |
| One window is on a new desktop above | It was probably dropped in the gap between two desktops in the Overview; that makes a new desktop, and no setting turns it off. Bring it back: `defi list-windows`, then `defi place-window <id> column current 1` with the Overview closed |
| The screen stays between two desktops | Press and release the side button once. Then compare `$TMPDIR/defi-drag.log` with `defi trace \| grep scroll-pan`: each `begin` needs an `end` a few ms after the release. Both use seconds since boot |
| Three fingers do nothing, or macOS reacts too | System Settings > Trackpad: "three finger drag" (in Accessibility > Pointer Control) and the four-finger Mission Control swipe must be off |
| Both switchers open on Command+Tab | `launchctl print gui/$(id -u)/local.defi.cmd-tab` |
| A window is gone | Maybe hidden: mod + Shift + H. `defi list-windows` shows the rest, `defi restore` brings all windows back on screen |

Restart Defi with a pause, otherwise `open` can fail with error -600:

```
defi quit; sleep 3; open -a Defi
```

## Rules for you

- Ask before you restart Defi, change macOS settings or run the installer: windows move and the person may be working.
- Tests that move the mouse or press keys take over the computer. Say it first, keep them short, and put the pointer back.
- A log line that says a swipe ended doesn't prove that the screen looks right. Ask the person what they see.
- If you are not sure what a Defi setting does, read https://github.com/qeude/Defi instead of guessing. Setting names may still change before version 1.0.
- This repo is public. No names, tokens or home folder paths in commits.
- Editing this repo: `config.toml` and the scripts are copies of `~/.config/defi/`, so change both. Check each shell script with `bash -n`, and try the installer with a temporary `HOME` and fake `brew`, `defaults`, `osascript`, `launchctl` and `open`, so that the real settings stay untouched.

## Not tested

Install on a second Mac; the two-finger way of `drag`; the top bar after sleep, after connecting a monitor, and with full-screen apps on the MacBook. Say so if someone asks.
