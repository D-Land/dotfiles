# shellcheck shell=bash
# Finder settings. Sourced by osx/set-defaults.sh, which provides `apply`.

# Always open everything in Finder's list view. This is important.
apply defaults write com.apple.finder FXPreferredViewStyle -string "Nlsv"

# Path bar and status bar at the bottom of every window
apply defaults write com.apple.finder ShowPathbar -bool true
apply defaults write com.apple.finder ShowStatusBar -bool true

# Show all filename extensions
apply defaults write NSGlobalDomain AppleShowAllExtensions -bool true

# Show the ~/Library folder.
apply chflags nohidden "$HOME/Library"

# Expand save panel by default
apply defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode -bool true
apply defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode2 -bool true
