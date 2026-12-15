# shellcheck shell=bash
# System settings. Sourced by osx/set-defaults.sh, which provides `apply`.

# Instead of putting Mac to sleep it brings up options menu for powering on, off etc...
apply defaults write com.apple.loginwindow PowerButtonSleepsSystem -bool false

# Developer extras (Inspect Element) in every WebKit view. A global-domain
# key, not a Safari one, so it is not TCC-gated and belongs with the
# settings that must apply, not in the best-effort Safari fragment.
apply defaults write NSGlobalDomain WebKitDeveloperExtras -bool true
