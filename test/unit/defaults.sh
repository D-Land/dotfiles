# shellcheck shell=bash
#
# test/unit/defaults.sh -- osx/set-defaults.sh: apply aggregation, exit
# policy, restarts, fragment sandbox.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

# make_defaults_fixture HOME -> a fake checkout with the real
# osx/set-defaults.sh and helpers and no fragments yet. Prints the root.
make_defaults_fixture () {
  local home="$1" root="$1/dot files"
  mkdir -p "$root/osx" "$root/script"
  cp "$DOTFILES_ROOT/osx/set-defaults.sh" "$root/osx/"
  cp "$DOTFILES_ROOT/script/log.sh" "$DOTFILES_ROOT/script/lib.sh" "$root/script/"
  printf '%s\n' "$root"
}

# run_defaults ROOT LOG -> sources the fixture's set-defaults.sh with the
# platform gate and app restarts stubbed, then runs main under NONINTERACTIVE
# and the options the script itself runs with (-u and pipefail, not -e).
run_defaults () {
  local root="$1" log="$2"
  (
    set -uo pipefail
    DOTFILES_ROOT="$root"; export DOTFILES_ROOT
    NONINTERACTIVE=1; export NONINTERACTIVE
    # shellcheck source=osx/set-defaults.sh
    . "$root/osx/set-defaults.sh"
    is_macos () { return 0; }
    restart_app () { echo "restart $1" >> "$log"; }
    main
  ) 2>&1
}

unit_defaults_apply_aggregation () {
  local home root out rc=0
  home="$(mk_tmphome)"
  root="$(make_defaults_fixture "$home")"
  cat > "$root/osx/scratch.defaults.sh" <<FRAG
apply touch "$home/first"
apply false deliberately-failing
apply touch "$home/later"
FRAG
  out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "one failing non-Safari setting returns 2" 2 "$rc"
  assert_contains "warning names the command" "failed: false deliberately-failing" "$out"
  assert_file "$home/first"
  assert_file "$home/later"
  assert_contains "orchestrator counted the failure" "1 setting(s) failed" "$out"
  assert_contains "Dock restarted" "restart Dock" "$(cat "$home/log")"
  assert_contains "Finder restarted" "restart Finder" "$(cat "$home/log")"
  assert_not_contains "Safari never restarted under NONINTERACTIVE" "restart Safari" "$(cat "$home/log")"
  rm -rf "$home"
}

unit_defaults_exit_policy () {
  local home root out rc
  # Safari-only failure: 0
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  printf 'apply false safari-write\napply touch "%s/safari-later"\n' "$home" > "$root/osx/safari.defaults.sh"
  printf 'apply touch "%s/other"\n' "$home" > "$root/osx/other.defaults.sh"
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "Safari-only failure returns 0" 0 "$rc"
  assert_contains "Safari failure still reported" "failed: false safari-write" "$out"
  assert_file "$home/safari-later"
  assert_file "$home/other"
  rm -rf "$home"
  # all good: 0
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  printf 'apply touch "%s/ok"\n' "$home" > "$root/osx/ok.defaults.sh"
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "no failures returns 0" 0 "$rc"
  assert_contains "fragment reported applied" "osx/ok.defaults.sh applied" "$out"
  rm -rf "$home"
  # Safari failure plus another fragment failure: 2
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  printf 'apply false safari-write\n' > "$root/osx/safari.defaults.sh"
  printf 'apply false other-write\n' > "$root/osx/other.defaults.sh"
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "non-Safari failure alongside Safari returns 2" 2 "$rc"
  rm -rf "$home"
}

unit_defaults_safari_restart_mode () {
  local out
  out="$(in_script osx/set-defaults.sh safari_restart_mode prompt 1)"
  assert_eq "prompt interactive stays prompt" "prompt" "$out"
  out="$(in_script osx/set-defaults.sh safari_restart_mode prompt 0)"
  assert_eq "prompt under NONINTERACTIVE is never" "never" "$out"
  out="$(in_script osx/set-defaults.sh safari_restart_mode always 0)"
  assert_eq "always under NONINTERACTIVE is never" "never" "$out"
  out="$(in_script osx/set-defaults.sh safari_restart_mode always 1)"
  assert_eq "always interactive is always" "always" "$out"
  out="$(in_script osx/set-defaults.sh safari_restart_mode bogus 1 | tail -n 1)"
  assert_eq "invalid value resolves to never" "never" "$out"
}

unit_defaults_broken_fragment_is_a_failure () {
  local home root out rc
  # A syntax error: the fragment cannot be sourced; that is one failure, 2.
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  printf 'apply touch "%s/before"\nif\n' "$home" > "$root/osx/broken.defaults.sh"
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "syntax error in a fragment returns 2" 2 "$rc"
  assert_not_contains "syntax error is not reported as applied" "broken.defaults.sh applied" "$out"
  rm -rf "$home"
  # A command that fails outside apply, here a typo: the ERR trap counts it
  # and the rest of the fragment still runs.
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  printf 'aply touch "%s/typo"\napply touch "%s/ok"\n' "$home" "$home" > "$root/osx/typo.defaults.sh"
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "misspelled apply returns 2" 2 "$rc"
  assert_not_contains "misspelled apply is not reported as applied" "typo.defaults.sh applied" "$out"
  assert_file "$home/ok"
  rm -rf "$home"
  # A bare failure inside a helper function the fragment defines is counted
  # too: the ERR trap is armed with errtrace, so it reaches into functions.
  home="$(mk_tmphome)"; root="$(make_defaults_fixture "$home")"
  cat > "$root/osx/helper.defaults.sh" <<FRAG
helper () {
  /usr/bin/false
  apply touch "$home/after-helper"
}
helper
apply touch "$home/ok"
FRAG
  rc=0; out="$(run_defaults "$root" "$home/log")" || rc=$?
  assert_exit "bare failure inside a fragment helper returns 2" 2 "$rc"
  assert_not_contains "helper failure is not reported as applied" "helper.defaults.sh applied" "$out"
  assert_file "$home/after-helper"
  assert_file "$home/ok"
  rm -rf "$home"
}

# unit_defaults_fragments_use_apply: every command a real fragment runs is
# `apply`, a helper the fragment defines, or a builtin. The sandbox stubs
# apply, empties PATH and sets -e, so any real
# command (defaults, chflags, a misspelled apply) aborts the source.
unit_defaults_fragments_use_apply () {
  local f out rc
  for f in "$DOTFILES_ROOT"/osx/*.defaults.sh; do
    # stderr is discarded: dock.defaults.sh warns about applications that
    # are not installed, which differs by host.
    rc=0; out="$(
      # shellcheck disable=SC2123  # emptied on purpose: no real command may run
      PATH=""; export PATH
      set -e
      # shellcheck disable=SC2317,SC2329  # invoked by the sourced fragment
      apply () { printf 'apply %s\n' "$*"; }
      # shellcheck source=/dev/null
      . "$f" 2>/dev/null
    )" || rc=$?
    assert_exit "$(rel "$f") runs every command through apply" 0 "$rc"
    assert_eq "$(rel "$f") emits only apply lines" "" "$(printf '%s\n' "$out" | grep -v '^apply ' | grep -v '^$' || true)"
  done
}

# unit_defaults_restart_reports_running_apps: only applications that were
# running are reported as restarted, and a killall failure is a warning.
unit_defaults_restart_reports_running_apps () {
  local out
  out="$(
    set -euo pipefail
    # shellcheck source=osx/set-defaults.sh
    . "$DOTFILES_ROOT/osx/set-defaults.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by restart_app
    pgrep () { [ "$2" = Dock ] || [ "$2" = Finder ]; }
    # shellcheck disable=SC2317,SC2329  # invoked by restart_app
    killall () { [ "$1" = Dock ]; }
    restart_apps 2>&1
  )"
  assert_contains "a running app that restarted is reported" "restarted Dock" "$out"
  assert_not_contains "an app that was not running is not reported" "SystemUIServer" "$(printf '%s' "$out" | grep -v 'not running')"
  assert_contains "a killall failure is a warning" "could not restart Finder" "$out"
  out="$(
    set -euo pipefail
    # shellcheck source=osx/set-defaults.sh
    . "$DOTFILES_ROOT/osx/set-defaults.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by restart_app
    pgrep () { [ "$2" = Finder ]; }
    # shellcheck disable=SC2317,SC2329  # invoked by restart_app
    killall () { return 1; }
    restart_apps 2>&1
  )"
  assert_contains "only running app failed: reports the failure" "could not restart Finder" "$out"
  assert_not_contains "failed restart is not reported as absent" "Finder was not running" "$out"
  assert_not_contains "failed restart is not reported as success" "restarted Finder" "$out"
  assert_not_contains "failed restart does not claim all apps were absent" "were not running" "$out"
  out="$(
    set -euo pipefail
    # shellcheck source=osx/set-defaults.sh
    . "$DOTFILES_ROOT/osx/set-defaults.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by restart_app
    pgrep () { return 1; }
    restart_apps 2>&1
  )"
  assert_contains "nothing running: says so instead of claiming a restart" "nothing to restart" "$out"
}
