# shellcheck shell=bash
#
# script/lib.sh -- helpers shared by every bash entrypoint. Sourced after
# script/log.sh, never executed. Everything here runs under bash 3.2, where
# ${arr[@]+"${arr[@]}"} expands a possibly empty array under set -u.

# Exit statuses: 0 done, 1 a core step failed and nothing after it ran,
# 2 all core work finished but an optional step failed (the warning names
# the retry command).
# shellcheck disable=SC2034  # read by the scripts that source this file
STATUS_OK=0
STATUS_FAIL=1
STATUS_PARTIAL=2

# Exit backstop. Under set -e a command that fails outside an explicit
# check ends the script with only its own stderr; the EXIT trap below adds
# the script name and line. fail and abort set DOTFILES_EXIT_REPORTED so
# deliberate exits stay quiet, as does a main that returns a status.
DOTFILES_EXIT_REPORTED=0

# abort -> exits with STATUS_FAIL after a failure that a $(...) subshell
# already reported (its fail ended only the subshell).
abort () {
  DOTFILES_EXIT_REPORTED=1
  exit "$STATUS_FAIL"
}

exit_backstop () {
  local rc="$1" where
  if [ "$rc" -eq 0 ] || [ "${DOTFILES_EXIT_REPORTED:-0}" = 1 ]; then
    return 0
  fi
  where="${BASH_SOURCE[1]:-$0}"
  where="${where#"$DOTFILES_ROOT"/}"
  case "$rc" in
    130) printf '  [FAIL] %s interrupted\n' "$where" >&2 ;;
    143) printf '  [FAIL] %s terminated\n' "$where" >&2 ;;
    *) printf '  [FAIL] %s stopped unexpectedly with status %s near line %s: a command failed outside any check (see its error above). Fix the cause and rerun.\n' "$where" "$rc" "${BASH_LINENO[0]:-?}" >&2 ;;
  esac
}

arm_exit_backstop () {
  trap 'exit_backstop $?' EXIT
}

# arm_cleanup FN -> runs the function FN on every exit path (normal exit,
# interrupt, termination) ahead of the exit backstop. disarm_cleanup puts
# the plain backstop back; the caller runs FN itself once the work is done.
CLEANUP_FN=""
arm_cleanup () {
  CLEANUP_FN="$1"
  trap 'rc=$?; "$CLEANUP_FN"; exit_backstop $rc' EXIT
  trap '"$CLEANUP_FN"; exit 130' INT
  trap '"$CLEANUP_FN"; exit 143' TERM
}

disarm_cleanup () {
  trap - INT TERM
  arm_exit_backstop
}

# require_valid_noninteractive -> fails unless NONINTERACTIVE is unset, empty,
# 0 or 1, so "true" or "yes" is refused instead of read as interactive.
require_valid_noninteractive () {
  case "${NONINTERACTIVE:-0}" in
    0|1) return 0 ;;
    *) fail "NONINTERACTIVE must be 0 or 1, not '${NONINTERACTIVE}'" ;;
  esac
}

# is_interactive -> 0 unless NONINTERACTIVE requests an unattended run. Any
# value other than empty or 0 counts as unattended.
is_interactive () {
  case "${NONINTERACTIVE:-0}" in
    0) return 0 ;;
    *) return 1 ;;
  esac
}

is_macos () {
  [ "$(uname -s)" = Darwin ]
}

# sudo_mode -> root, sudo (passwordless), or interactive; fails when an
# unattended run cannot elevate. The caller supplies the remedy.
sudo_mode () {
  if [ "$(id -u)" = 0 ]; then
    printf 'root\n'
  elif sudo -n true 2>/dev/null; then
    printf 'sudo\n'
  elif is_interactive; then
    printf 'interactive\n'
  else
    return 1
  fi
}

# backup_name PATH -> a unique timestamped name next to PATH.
backup_name () {
  local base candidate n=1
  base="$1.backup.$(date +%Y%m%d%H%M%S)"
  candidate="$base"
  while [ -e "$candidate" ] || [ -L "$candidate" ]; do
    candidate="$base.$n"
    n=$((n + 1))
  done
  printf '%s\n' "$candidate"
}

# version_ge A B -> 0 when dotted version A is greater than or equal to B.
# Non-numeric fragments count as 0.
version_ge () {
  local a="$1" b="$2" i ai bi
  local -a as bs
  IFS=. read -r -a as <<< "$a"
  IFS=. read -r -a bs <<< "$b"
  for (( i = 0; i < ${#as[@]} || i < ${#bs[@]}; i++ )); do
    ai="${as[i]:-0}"
    bi="${bs[i]:-0}"
    ai="${ai%%[!0-9]*}"
    bi="${bi%%[!0-9]*}"
    ai="${ai:-0}"
    bi="${bi:-0}"
    if (( 10#$ai > 10#$bi )); then return 0; fi
    if (( 10#$ai < 10#$bi )); then return 1; fi
  done
  return 0
}

# The Neovim LazyVim needs, and how to read a binary's version.
NVIM_MIN_VERSION="0.11.2"

# nvim_version BIN -> the dotted version from a first line of the form
# "NVIM vX.Y.Z", or nothing.
nvim_version () {
  "$1" --version 2>/dev/null | head -n 1 | sed -nE 's/^NVIM v([0-9]+\.[0-9]+\.[0-9]+).*$/\1/p' || true
}

# links_to LINK TARGET -> 0 when LINK is a symlink to exactly TARGET.
links_to () {
  [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ]
}

# shell_quote STRING -> STRING single-quoted for pasting into a shell.
shell_quote () {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# link_config TARGET LINK LABEL -> installs LINK -> TARGET for a config
# directory or file: creates LINK's parent, leaves an already-correct link
# untouched, moves anything else in the way to a timestamped backup.
link_config () {
  local target="$1" link="$2" label="$3" backup
  [ -e "$target" ] || fail "$target is missing from the checkout"
  mkdir -p "$(dirname "$link")" || fail "could not create $(dirname "$link")"
  if links_to "$link" "$target"; then
    success "$label already linked: $link"
    return 0
  fi
  if [ -e "$link" ] || [ -L "$link" ]; then
    backup="$(backup_name "$link")"
    mv -- "$link" "$backup" || fail "could not move $link to $backup"
    success "moved existing $link to $backup"
  fi
  ln -s -- "$target" "$link" || fail "could not link $link to $target"
  success "linked $link to $target"
}

# Git identity values that are never real: empty, or what an unedited
# .localrc.template produces. bootstrap refuses to finish while one remains.
git_is_placeholder () {
  case "$1" in
    ""|"Your Name"|"you@example.com") return 0 ;;
    *) return 1 ;;
  esac
}
