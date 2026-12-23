#!/bin/bash
# Installs Defi with these settings on a Mac. Needs Homebrew and the Xcode command line tools.
set -euo pipefail
cd "$(dirname "$0")"
DIR="$HOME/.config/defi"
AGENT="$HOME/Library/LaunchAgents/local.defi.cmd-tab.plist"

command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
command -v swiftc >/dev/null || { echo "Run this first: xcode-select --install"; exit 1; }
[ -d /Applications/Defi.app ] || brew install --cask qeude/tap/defi

mkdir -p "$DIR" "$HOME/Library/LaunchAgents"
[ -f "$DIR/config.toml" ] && cp "$DIR/config.toml" "$DIR/config.toml.backup-$(date +%Y%m%d-%H%M%S)"

pkill -f "$DIR/drag" || true   # an older copy may still be listening
for name in drag hide-window show-hidden-windows macos-cmd-tab; do
  cp "$name.swift" "$DIR/"
  swiftc -O "$DIR/$name.swift" -o "$DIR/$name"
done
# On Defi's PATH, so its shortcut list shows short names.
for name in hide-window show-hidden-windows; do ln -sf "$DIR/$name" "$(brew --prefix)/bin/$name"; done
cp config.toml "$DIR/config.toml.new" && mv "$DIR/config.toml.new" "$DIR/config.toml"

# macOS Command+Tab: off while Defi runs, on when it is closed.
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
launchctl bootstrap "gui/$(id -u)" "$AGENT"

# Trackpad: three-finger drag and the four-finger Mission Control swipe off, so Defi gets those swipes.
for domain in com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad; do
  defaults write "$domain" TrackpadThreeFingerDrag -bool false
  defaults write "$domain" TrackpadFourFingerVertSwipeGesture -int 0
done
defaults -currentHost write -g com.apple.trackpad.threeFingerDragGesture -bool false
defaults -currentHost write -g com.apple.trackpad.fourFingerVertSwipeGesture -int 0
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true

# The top bar hides itself; move the pointer to the top edge to see it.
osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to true' || true

open -a Defi
echo "Done. Allow Defi in System Settings > Privacy & Security > Accessibility and Screen Recording."
