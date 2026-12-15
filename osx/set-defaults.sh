#!/usr/bin/env bash
# Apply osx/*.defaults.sh in separate subshells so failures can be counted.
# Non-Safari failures return 2 after all settings run; Safari is best-effort.

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

# apply CMD... -> runs CMD for a defaults fragment; a failure is counted and
# warned about, never fatal. Only the fragments call it, from inside
# run_fragment's subshell, where `file` and `failures` are in scope.
apply () {
  if "$@"; then
    return 0
  fi
  failures=$((failures + 1))
  warn "failed: $* (from $(basename "$file"))"
  return 0
}

# run_fragment FILE -> sources FILE; returns the number of failed settings
# (capped at 255). A syntax error, or any command that fails outside `apply`
# (caught by an ERR trap, armed with set -E so it also fires inside helper
# functions a fragment defines), counts as a failure, so a broken fragment
# is never reported as applied. Invoked in a fresh Bash process: calling or
# sourcing this in an if/|| condition suppresses ERR traps in newer Bash.
run_fragment () {
  local file="$1"
  (
    set -E
    failures=0
    trap 'failures=$((failures + 1)); warn "a command failed outside apply in $(basename "$file") (see above); every setting must go through apply"' ERR
    # shellcheck source=/dev/null
    . "$file"
    if [ "$failures" -gt 255 ]; then
      failures=255
    fi
    exit "$failures"
  )
}

# restart_app NAME -> 0 when NAME was running and was restarted, 1 when it
# was not running, 2 when killall failed. killall exits 1 in both of the
# last two cases, so pgrep decides which it was and only a real failure is
# reported.
restart_app () {
  if ! pgrep -xq "$1"; then
    return 1
  fi
  if ! killall "$1" >/dev/null 2>&1; then
    warn "could not restart $1 (killall failed); restart it yourself"
    return 2
  fi
  return 0
}

restart_apps () {
  local app rc
  for app in Dock Finder SystemUIServer; do
    rc=0
    restart_app "$app" || rc=$?
    case "$rc" in
      0) success "restarted $app" ;;
      1) success "$app was not running; nothing to restart" ;;
    esac
  done
}

# safari_restart_mode SETTING INTERACTIVE -> prints prompt, always or never,
# resolving the NONINTERACTIVE rule and rejecting bad values.
safari_restart_mode () {
  local setting="${1:-prompt}" interactive="$2"
  case "$setting" in
    prompt|always|never) ;;
    *)
      warn "DOTFILES_SAFARI_RESTART must be prompt, always or never, not '$setting'; not restarting Safari"
      setting=never
      ;;
  esac
  if [ "$interactive" != 1 ]; then
    setting=never
  fi
  printf '%s\n' "$setting"
}

restart_safari () {
  local mode answer interactive=0
  if is_interactive; then
    interactive=1
  fi
  mode="$(safari_restart_mode "${DOTFILES_SAFARI_RESTART:-prompt}" "$interactive")"
  if [ "$mode" = prompt ]; then
    if pgrep -xq Safari; then
      user "Restart Safari so its settings apply? [y/N]"
      IFS= read -r answer || answer=""
      case "$answer" in
        y|Y|yes) mode=always ;;
        *) mode=never ;;
      esac
    else
      mode=never
    fi
  fi
  if [ "$mode" = always ] && restart_app Safari; then
    if open -a Safari >/dev/null 2>&1; then
      success "restarted Safari"
    else
      warn "quit Safari but could not reopen it (open -a Safari failed); open it yourself"
    fi
  fi
}

main () {
  local file name status="$STATUS_OK" failures
  if ! is_macos; then
    fail "osx/set-defaults.sh is macOS only"
  fi
  require_valid_noninteractive
  for file in "$DOTFILES_ROOT"/osx/*.defaults.sh; do
    if [ ! -f "$file" ]; then
      continue
    fi
    name="$(basename "$file")"
    info "osx/$name"
    failures=0
    /bin/bash "$DOTFILES_ROOT/osx/set-defaults.sh" --fragment "$file" || failures=$?
    if [ "$failures" -eq 0 ]; then
      success "osx/$name applied"
    elif [ "$name" = safari.defaults.sh ]; then
      warn "osx/$name: $failures setting(s) failed; Safari settings need Full Disk Access for your terminal and are best-effort"
    else
      warn "osx/$name: $failures setting(s) failed (listed above)"
      status="$STATUS_PARTIAL"
    fi
  done
  restart_apps
  restart_safari
  case "$status" in
    "$STATUS_OK") success "macOS defaults applied" ;;
    *) warn "macOS defaults applied with failures. Retry with: $(shell_quote "$DOTFILES_ROOT/osx/set-defaults.sh")" ;;
  esac
  return "$status"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  # No -e: every setting's failure is counted and aggregated into the exit
  # status, so there is no unchecked exit for the backstop to report.
  set -uo pipefail
  case "${1:-}" in
    --fragment) run_fragment "$2" ;;
    *) main "$@" ;;
  esac
fi
