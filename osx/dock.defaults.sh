# shellcheck shell=bash
# Dock settings. Sourced by osx/set-defaults.sh, which provides `apply`.

# add_to_dock BUNDLE -> appends an application tile, skipping (with a
# warning) any bundle that is not installed so the Dock never gets a dead tile.
add_to_dock () {
  local bundle="$1"
  if [ ! -d "$bundle" ]; then
    warn "not adding $bundle to the Dock: not installed"
    return 0
  fi
  apply defaults write com.apple.dock persistent-apps -array-add '<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>'"$bundle"'</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>'
}

# Start from an empty Dock and add only what is installed.
apply defaults write com.apple.dock persistent-apps -array

add_to_dock /System/Applications/Messages.app
add_to_dock "/Applications/Google Chrome.app"
add_to_dock /Applications/Ghostty.app

# No recent-applications section
apply defaults write com.apple.dock show-recents -bool false

# Place dock on the left side of the screen
apply defaults write com.apple.dock orientation -string left

# Dock auto hide/show
apply defaults write com.apple.dock autohide -bool true
apply defaults write com.apple.dock autohide-delay -float 0.0

# Dock icon size
apply defaults write com.apple.dock tilesize -integer 24

# No bounce while an application launches
apply defaults write com.apple.dock launchanim -bool false

# Put screen to sleep if we're in the top left corner
apply defaults write com.apple.dock wvous-tl-corner -int 10
apply defaults write com.apple.dock wvous-tl-modifier -int 0

# Speed up expose' animation
apply defaults write com.apple.dock expose-animation-duration -float 0.2

## Mission Control
# Keep Spaces in the order I put them
apply defaults write com.apple.dock mru-spaces -bool false

## Desktop widgets
# No widgets on the desktop, in the normal layout or in Stage Manager. These
# are the keys System Settings > Desktop & Dock > Widgets writes (verified on
# macOS 26 by toggling it in a VM and reading the domain back; macOS 27's
# system frameworks still define both keys); the widgets you have placed stay
# stored and come back if the toggle is turned on again.
apply defaults write com.apple.WindowManager StandardHideWidgets -bool true
apply defaults write com.apple.WindowManager StageManagerHideWidgets -bool true
