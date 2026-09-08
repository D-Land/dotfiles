# shellcheck shell=bash
# Safari settings. Sourced by osx/set-defaults.sh, which provides `apply`.
#
# Writes to com.apple.Safari are TCC-protected: without Full Disk Access for
# the terminal they fail. The orchestrator treats failures in this file as
# best-effort, so they are reported but do not change the exit status.

# Set up Safari for development.
apply defaults write com.apple.Safari IncludeInternalDebugMenu -bool true
apply defaults write com.apple.Safari IncludeDevelopMenu -bool true
apply defaults write com.apple.Safari WebKitDeveloperExtrasEnabledPreferenceKey -bool true
apply defaults write com.apple.Safari "com.apple.Safari.ContentPageGroupIdentifier.WebKit2DeveloperExtrasEnabled" -bool true
