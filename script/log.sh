# shellcheck shell=bash
# Shared, line-oriented logging. Color follows the destination stream and
# is disabled when NO_COLOR is nonempty.

_log_line () {
  local color="$1" label="$2" message="$3"
  if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    printf '  [\033[%sm%s\033[0m] %s\n' "$color" "$label" "$message"
  else
    printf '  [%s] %s\n' "$label" "$message"
  fi
}

info () {
  _log_line '0;34' ' .. ' "$1"
}

# The caller reads the answer after this prompt.
user () {
  _log_line '0;33' ' ?  ' "$1"
}

success () {
  _log_line '0;32' ' OK ' "$1"
}

warn () {
  _log_line '0;33' WARN "$1" >&2
}

section () {
  printf '\n  > %s\n' "$1"
}

fail () {
  _log_line '0;31' FAIL "$1" >&2
  # shellcheck disable=SC2034  # suppress the shared exit backstop's report
  DOTFILES_EXIT_REPORTED=1
  exit 1
}
