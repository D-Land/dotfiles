# shellcheck shell=bash
#
# test/lib-assert.sh -- shared assertion helpers for the test suites.
# Sourced, never executed. Pulls script/lib.sh in itself so the assert
# scripts need nothing else sourced.

# shellcheck source=script/lib.sh
. "$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)/script/lib.sh"

PASS=0
FAIL=0
SKIP=0

t_pass () {
  PASS=$((PASS + 1))
  printf '  [ OK ] %s\n' "$1"
}

t_fail () {
  FAIL=$((FAIL + 1))
  printf '  [FAIL] %s\n' "$1" >&2
}

t_skip () {
  SKIP=$((SKIP + 1))
  printf '  [SKIP] %s\n' "$1"
}

# t_summary [LABEL] -> prints the counters and returns 1 when anything failed.
t_summary () {
  local label="${1:-tests}"
  printf '\n  %s: %d passed, %d failed, %d skipped\n' "$label" "$PASS" "$FAIL" "$SKIP"
  if [ "$FAIL" -gt 0 ]; then
    printf '  %s FAILED\n' "$label" >&2
    return 1
  fi
  printf '  %s passed\n' "$label"
  return 0
}

# assert_symlink LINK TARGET -> LINK is a symlink whose readlink equals TARGET.
assert_symlink () {
  local link="$1" target="$2" actual
  if [ ! -L "$link" ]; then
    t_fail "$link is not a symlink"
    return
  fi
  actual="$(readlink "$link")"
  if [ "$actual" = "$target" ]; then
    t_pass "$link -> $target"
  else
    t_fail "$link -> $actual (expected $target)"
  fi
}

# assert_not_symlink PATH -> PATH exists and is not a symlink.
assert_not_symlink () {
  if [ -L "$1" ]; then
    t_fail "$1 is a symlink (expected a regular file or directory)"
  elif [ -e "$1" ]; then
    t_pass "$1 is not a symlink"
  else
    t_fail "$1 does not exist"
  fi
}

# assert_file PATH -> PATH is a regular file (through symlinks).
assert_file () {
  if [ -f "$1" ]; then
    t_pass "$1 exists"
  else
    t_fail "$1 missing"
  fi
}

# assert_no_file PATH -> nothing exists at PATH.
assert_no_file () {
  if [ -e "$1" ] || [ -L "$1" ]; then
    t_fail "$1 exists (expected absent)"
  else
    t_pass "$1 absent"
  fi
}

# assert_dir PATH -> PATH is a directory.
assert_dir () {
  if [ -d "$1" ]; then
    t_pass "$1 is a directory"
  else
    t_fail "$1 is not a directory"
  fi
}

# assert_command NAME -> NAME resolves on PATH.
assert_command () {
  if command -v "$1" >/dev/null 2>&1; then
    t_pass "$1 on PATH ($(command -v "$1"))"
  else
    t_fail "$1 not on PATH"
  fi
}

# assert_runs LABEL CMD... -> CMD exits 0. Output is discarded on success and
# printed on failure.
assert_runs () {
  local label="$1" out
  shift
  if out="$("$@" 2>&1)"; then
    t_pass "$label"
  else
    t_fail "$label: exit $? running: $*"
    printf '%s\n' "$out" >&2
  fi
}

# assert_min_version NAME MIN ACTUAL -> ACTUAL is at least MIN.
assert_min_version () {
  local name="$1" min="$2" actual="$3"
  if [ -z "$actual" ]; then
    t_fail "$name version unknown (expected >= $min)"
  elif version_ge "$actual" "$min"; then
    t_pass "$name $actual >= $min"
  else
    t_fail "$name $actual < $min"
  fi
}

# assert_eq LABEL EXPECTED ACTUAL
assert_eq () {
  if [ "$2" = "$3" ]; then
    t_pass "$1"
  else
    t_fail "$1: expected '$2', got '$3'"
  fi
}

# assert_contains LABEL NEEDLE HAYSTACK -> HAYSTACK contains NEEDLE as a substring.
assert_contains () {
  case "$3" in
    *"$2"*) t_pass "$1" ;;
    *) t_fail "$1: output did not contain '$2'"
       printf '%s\n' "$3" | sed 's/^/      | /' >&2 ;;
  esac
}

# assert_not_contains LABEL NEEDLE HAYSTACK
assert_not_contains () {
  case "$3" in
    *"$2"*) t_fail "$1: output contained '$2'"
            printf '%s\n' "$3" | sed 's/^/      | /' >&2 ;;
    *) t_pass "$1" ;;
  esac
}

# assert_exit LABEL EXPECTED ACTUAL -> exit statuses match.
assert_exit () {
  if [ "$2" -eq "$3" ]; then
    t_pass "$1 (exit $3)"
  else
    t_fail "$1: expected exit $2, got $3"
  fi
}

# assert_untouched LABEL FILE MARKER -> FILE is not newer than MARKER.
assert_untouched () {
  if [ "$2" -nt "$3" ]; then
    t_fail "$1: $2 was rewritten"
  else
    t_pass "$1"
  fi
}

# assert_path_component DIR [PATHVAR] -> DIR is exactly one component of PATH
# (or of the variable named by PATHVAR), not a substring of a longer one.
assert_path_component () {
  local dir="$1" path="${2:-$PATH}"
  case ":$path:" in
    *:"$dir":*) t_pass "PATH contains $dir" ;;
    *) t_fail "PATH lacks exact component $dir: $path" ;;
  esac
}

# assert_zsh_loads ZDOTDIR-or-HOME -> `zsh -i -c true` with HOME set to the
# given directory produces no output on stderr and exits 0.
assert_zsh_loads () {
  local home="$1" out
  if ! command -v zsh >/dev/null 2>&1; then
    t_skip "zsh not installed; cannot check shell startup"
    return
  fi
  if out="$(HOME="$home" ZDOTDIR="$home" zsh -i -c true 2>&1)" && [ -z "$out" ]; then
    t_pass "zsh starts cleanly from $home"
  else
    t_fail "zsh startup from $home produced errors:"
    printf '%s\n' "$out" | sed 's/^/      | /' >&2
  fi
}

# snapshot_links -> every symlink directly under $HOME and up to two levels
# under ~/.config, with its target, sorted. The fixtures take one before
# the second bootstrap run and compare afterwards for the inert check.
snapshot_links () {
  local l
  { find "$HOME" -maxdepth 1 -type l; find "$HOME/.config" -maxdepth 2 -type l 2>/dev/null; } \
    | LC_ALL=C sort | while IFS= read -r l; do printf '%s -> %s\n' "$l" "$(readlink "$l")"; done
}

# _defaults_read DOMAIN KEY -> prints the value, or returns 1 when unset.
_defaults_read () {
  defaults read "$1" "$2" 2>/dev/null
}

# assert_defaults DOMAIN KEY EXPECTED -> `defaults read` returns EXPECTED.
assert_defaults () {
  local domain="$1" key="$2" expected="$3" actual
  if ! actual="$(_defaults_read "$domain" "$key")"; then
    t_fail "defaults $domain $key is unset (expected $expected)"
  elif [ "$actual" = "$expected" ]; then
    t_pass "defaults $domain $key = $expected"
  else
    t_fail "defaults $domain $key = $actual (expected $expected)"
  fi
}

# assert_defaults_optional DOMAIN KEY EXPECTED -> like assert_defaults, but
# an unset key is a skip. For the TCC-gated com.apple.Safari domain only:
# unset means no Full Disk Access, present-but-wrong is a bug.
assert_defaults_optional () {
  local domain="$1" key="$2" expected="$3" actual
  if ! actual="$(_defaults_read "$domain" "$key")"; then
    t_skip "defaults $domain $key unset (best-effort setting; needs Full Disk Access)"
  elif [ "$actual" = "$expected" ]; then
    t_pass "defaults $domain $key = $expected"
  else
    t_fail "defaults $domain $key = $actual (expected $expected)"
  fi
}
