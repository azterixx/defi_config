#!/bin/bash
# Removes the scripts and puts the macOS settings back. Defi itself stays, unless you say: uninstall.sh --defi
set -uo pipefail
DIR="$HOME/.config/defi"

launchctl bootout "gui/$(id -u)/local.defi.cmd-tab" 2>/dev/null
[ -x "$DIR/macos-cmd-tab" ] && "$DIR/macos-cmd-tab" on
rm -f "$HOME/Library/LaunchAgents/local.defi.cmd-tab.plist"
pkill -f "$DIR/drag [0-9]"
for name in hide-window show-hidden-windows; do
  link="$(brew --prefix)/bin/$name"
  [ "$(readlink "$link")" = "$DIR/$name" ] && rm "$link"
done
if [ -f "$DIR/undo-macos-settings.sh" ]; then
  bash "$DIR/undo-macos-settings.sh" 2>/dev/null
  rm "$DIR/undo-macos-settings.sh"
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
fi
for name in drag hide-window show-hidden-windows macos-cmd-tab; do rm -f "$DIR/$name" "$DIR/$name.swift"; done

if [ "${1:-}" = --defi ]; then brew uninstall --cask defi; fi
echo "Done. Your Defi settings and their backups are still in $DIR."
rm -f "$DIR/uninstall.sh" "$DIR/CLAUDE.md"
