# shellcheck shell=bash
# Menu bar settings. Sourced by osx/set-defaults.sh, which provides `apply`.

# Show battery life percentage. Control Center draws the battery now, and this
# is the key it reads.
apply defaults write com.apple.controlcenter BatteryShowPercentage -bool true
