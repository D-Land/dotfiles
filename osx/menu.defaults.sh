# shellcheck shell=bash
# Menu bar settings. Sourced by osx/set-defaults.sh, which provides `apply`.

# Show battery life percentage: the Control Center key current macOS reads,
# plus the legacy menu-extra key for good measure.
apply defaults write com.apple.controlcenter BatteryShowPercentage -bool true
apply defaults write com.apple.menuextra.battery ShowPercent -string YES
