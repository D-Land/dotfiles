# shellcheck shell=bash
#
# test/unit/helpers.sh -- fixtures and the runner shared by test/unit/*.sh.
#
# `script/test unit` sources every file here, then run_unit_tests runs each
# unit_* function in name order. Cases touch nothing outside a temp HOME
# and never hit the network. bootstrap and the installers run nothing when
# sourced, so a case sources one in a subshell under the options the
# production scripts run with and calls the function under test there;
# `fail` then ends only that subshell.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

mk_tmphome () {
  mktemp -d "${TMPDIR:-/tmp}/dotfiles-unit.XXXXXX"
}

# in_bootstrap HOME CMD... -> runs CMD in a subshell that has sourced
# script/bootstrap with HOME set. Prints combined output; returns CMD's exit.
in_bootstrap () {
  local home="$1"
  shift
  (
    set -euo pipefail
    HOME="$home"
    export HOME
    cd "$home" || exit 99
    # shellcheck source=script/bootstrap
    . "$DOTFILES_ROOT/script/bootstrap"
    "$@"
  ) 2>&1
}

# in_script FILE CMD... -> like in_bootstrap for another script that runs
# nothing when sourced.
in_script () {
  local file="$1"
  shift
  (
    set -euo pipefail
    # shellcheck source=/dev/null
    . "$DOTFILES_ROOT/$file"
    "$@"
  ) 2>&1
}

run_unit_tests () {
  local fn
  # Each case supplies its own bootstrap settings. In particular, the
  # Docker fixture exports NONINTERACTIVE=1 for bootstrap, but prompt tests
  # must still start interactive. Keep isolation inside the unit suite.
  unset NONINTERACTIVE DOTFILES_INSTALL_APPS DOTFILES_SAFARI_RESTART
  unset GIT_AUTHORNAME GIT_AUTHOREMAIL GIT_CREDENTIAL_HELPER
  for fn in $(declare -F | awk '{print $3}' | grep '^unit_' | LC_ALL=C sort); do
    printf '\n  %s\n' "$fn"
    "$fn"
  done
}
