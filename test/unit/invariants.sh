# shellcheck shell=bash
#
# test/unit/invariants.sh -- log output in a pipe.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

unit_log_pipe_has_no_ansi () {
  local out
  out="$(
    # shellcheck source=script/log.sh
    . "$DOTFILES_ROOT/script/log.sh"
    info "one"; success "two"; warn "three" 2>&1; user "four"; (fail "five") 2>&1; true
  )"
  assert_not_contains "log.sh writes no ANSI escapes into a pipe" $'\033' "$out"
  assert_not_contains "log.sh writes no carriage returns into a pipe" $'\r' "$out"
  assert_eq "each helper emits one complete line" "5" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
}
