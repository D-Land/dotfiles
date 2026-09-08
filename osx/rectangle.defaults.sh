# shellcheck shell=bash
# Rectangle settings. Sourced by osx/set-defaults.sh, which provides `apply`.
# Rectangle registers itself as a login item (SMAppService) whenever it
# starts with its launchOnLogin preference set, so the preference is all a
# script needs: the first launch, which Accessibility requires anyway, does
# the registration. A LaunchAgent would start a second copy next to that
# login item, because Rectangle never checks for a running instance.

RECTANGLE_APP=/Applications/Rectangle.app
RECTANGLE_DOMAIN=com.knollsoft.Rectangle

if [ -d "$RECTANGLE_APP" ]; then
  # A missing key is expected on a fresh machine; it must not trip the ERR trap.
  if [ "$(defaults read "$RECTANGLE_DOMAIN" launchOnLogin 2>/dev/null || true)" != 1 ]; then
    apply defaults write "$RECTANGLE_DOMAIN" launchOnLogin -bool true
    warn "Rectangle starts at login once it has been opened: open it and grant Accessibility when it asks (System Settings > Privacy & Security > Accessibility); that launch registers the login item"
  fi
else
  warn "Rectangle is not installed; skipping its login setting (the apps pass installs it)"
fi
