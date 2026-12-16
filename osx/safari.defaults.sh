# shellcheck shell=bash
# Safari settings. Sourced by osx/set-defaults.sh, which provides `apply`.
#
# Writes to com.apple.Safari are TCC-protected: without Full Disk Access for
# the terminal they fail. The orchestrator treats failures in this file as
# best-effort, so they are reported but do not change the exit status.

# Set up Safari for development.
apply defaults write com.apple.Safari IncludeInternalDebugMenu -bool true

# The Develop menu needs both keys: across a restart Safari resets
# IncludeDevelopMenu unless ShowDevelopMenu is set in its SandboxBroker
# domain, and it shows no menu with ShowDevelopMenu alone. Both are what
# Settings > Advanced > "Show features for web developers" writes (verified
# on Safari 27.3 by ticking it and reading the domains back, then by setting
# each key alone and both). The SandboxBroker domain is not TCC-protected, so
# that write succeeds even where the others fail.
apply defaults write com.apple.Safari.SandboxBroker ShowDevelopMenu -bool true
apply defaults write com.apple.Safari IncludeDevelopMenu -bool true
apply defaults write com.apple.Safari WebKitDeveloperExtrasEnabledPreferenceKey -bool true
apply defaults write com.apple.Safari "com.apple.Safari.ContentPageGroupIdentifier.WebKit2DeveloperExtrasEnabled" -bool true
