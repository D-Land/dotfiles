# shellcheck shell=bash
# Keyboard and trackpad settings. Sourced by osx/set-defaults.sh, which
# provides `apply`.

## Keyboard
# Disable press-and-hold for keys in favor of key repeat.
apply defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

# Fast key repeat with a short delay. 1 is the fastest usable repeat; 0
# made keys repeat before they could be released.
apply defaults write NSGlobalDomain KeyRepeat -int 1
apply defaults write NSGlobalDomain InitialKeyRepeat -int 15

## Trackpad
# Enable tap-to-click
apply defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
apply defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
apply defaults write NSGlobalDomain com.apple.mouse.tapBehavior -bool true

# Enable 3 finger drag
apply defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -int 1
apply defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -int 1

# Disable "natural" (touchscreen-style) scrolling
apply defaults write NSGlobalDomain com.apple.swipescrolldirection -bool false
