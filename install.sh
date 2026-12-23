#!/bin/bash
# Installs Defi with these settings. Safe to run again: it updates the scripts and backs up config.toml.
# curl -fsSL https://raw.githubusercontent.com/azterixx/defi_config/main/install.sh | bash
set -euo pipefail

REPO="https://github.com/azterixx/defi_config/archive/refs/heads/main.tar.gz"
DIR="$HOME/.config/defi"
AGENT="$HOME/Library/LaunchAgents/local.defi.cmd-tab.plist"
UNDO="$DIR/undo-macos-settings.sh"
SCRIPTS="drag hide-window show-hidden-windows macos-cmd-tab"

say() { printf '\n==> %s\n' "$*"; }
stop() { printf '\n%s\n' "$*" >&2; exit 1; }

# Writes a macOS setting and notes the old value once, so uninstall.sh can put it back.
setting() { # [-currentHost] domain key type value
  local host=() old
  if [ "$1" = -currentHost ]; then host=(-currentHost); shift; fi
  if ! grep -qsF -- "${host[*]-} write $1 $2 " "$UNDO" && ! grep -qsF -- "${host[*]-} delete $1 $2 " "$UNDO"; then
    if old=$(defaults ${host[@]+"${host[@]}"} read "$1" "$2" 2>/dev/null); then
      if [ "$3" = -bool ]; then [ "$old" = 1 ] && old=true || old=false; fi
      echo "defaults ${host[*]-} write $1 $2 $3 $old || true" >> "$UNDO"
    else
      echo "defaults ${host[*]-} delete $1 $2 || true" >> "$UNDO"
    fi
  fi
  # macOS takes 0 and false for the same value and would keep the old type, so delete first.
  defaults ${host[@]+"${host[@]}"} delete "$1" "$2" 2>/dev/null || true
  defaults ${host[@]+"${host[@]}"} write "$1" "$2" "$3" "$4"
}

# In a function, so a half-downloaded script does nothing.
main() {
  [ "$(uname -m)" = arm64 ] || stop "Defi needs a Mac with Apple Silicon (M1 or newer)."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "Defi needs macOS 15.4 or newer."
  command -v brew >/dev/null || stop "Install Homebrew first: https://brew.sh   Then run this again."
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install 2>/dev/null || true
    stop "macOS is asking to install the command line tools. When that is done, run this again."
  fi

  # Next to the other files (a git clone), or alone (curl)?
  local from tmp
  from=$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" && pwd)
  if [ ! -f "$from/drag.swift" ] || [ ! -f "$from/config.toml" ]; then
    say "Downloading"
    tmp=$(mktemp -d)
    trap "rm -rf '$tmp'" EXIT
    curl -fsSL "$REPO" | tar -xz -C "$tmp" --strip-components 1
    from=$tmp
  fi

  if [ ! -d /Applications/Defi.app ]; then
    say "Installing Defi"
    brew install --cask qeude/tap/defi
  fi

  say "Building the scripts"
  mkdir -p "$DIR" "$HOME/Library/LaunchAgents"
  local name jobs=() job
  for name in $SCRIPTS; do
    cp "$from/$name.swift" "$DIR/"
    swiftc -O "$DIR/$name.swift" -o "$DIR/$name.new" & jobs+=($!)
  done
  for job in "${jobs[@]}"; do wait "$job" || stop "A script did not build. Nothing else was changed."; done
  pkill -f "$DIR/drag [0-9]" || true   # an older copy may still be listening
  for name in $SCRIPTS; do mv "$DIR/$name.new" "$DIR/$name"; done
  # On Defi's PATH, so its shortcut list shows short names.
  for name in hide-window show-hidden-windows; do ln -sf "$DIR/$name" "$(brew --prefix)/bin/$name"; done

  say "Settings"
  if [ -f "$DIR/config.toml" ] && ! cmp -s "$from/config.toml" "$DIR/config.toml"; then
    local backup="$DIR/config.toml.backup-$(date +%Y%m%d-%H%M%S)"
    cp "$DIR/config.toml" "$backup"
    echo "Your old Defi settings: $backup"
  fi
  cp "$from/config.toml" "$DIR/config.toml.new" && mv "$DIR/config.toml.new" "$DIR/config.toml"
  cp "$from/uninstall.sh" "$from/CLAUDE.md" "$DIR/"

  # Three-finger drag and the four-finger Mission Control swipe off, so Defi gets those swipes.
  local domain
  for domain in com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad; do
    setting "$domain" TrackpadThreeFingerDrag -bool false
    setting "$domain" TrackpadFourFingerVertSwipeGesture -int 0
  done
  setting -currentHost NSGlobalDomain com.apple.trackpad.threeFingerDragGesture -bool false
  setting -currentHost NSGlobalDomain com.apple.trackpad.fourFingerVertSwipeGesture -int 0
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true

  # The top bar hides itself, but stays on a MacBook's own screen (macos-cmd-tab does that part).
  local bar='tell application "System Events" to %s autohide menu bar of dock preferences' was
  if ! grep -qsF 'autohide menu bar' "$UNDO"; then
    was=$(osascript -e "$(printf "$bar" get)" 2>/dev/null) || was=false
    echo "osascript -e '$(printf "$bar" set) to $was' || true" >> "$UNDO"
  fi
  osascript -e "$(printf "$bar" set) to true" >/dev/null || echo "Could not hide the top bar. You can do it in System Settings."

  # Runs in the background: the macOS Command+Tab is off while Defi runs, on when it is closed.
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>local.defi.cmd-tab</string>
  <key>ProgramArguments</key><array><string>$DIR/macos-cmd-tab</string><string>watch</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict></plist>
PLIST
  launchctl bootout "gui/$(id -u)/local.defi.cmd-tab" 2>/dev/null || true
  sleep 1
  launchctl bootstrap "gui/$(id -u)" "$AGENT"

  open -a Defi
  say "Done. One step left"
  echo "System Settings > Privacy & Security: allow Defi in Accessibility and in Screen Recording."
}

main "$@"
