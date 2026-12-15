#!/usr/bin/env bash
#
# test/tart-assert.sh -- runs inside the macOS VM over a non-login ssh
# session after bootstrap. Locates brew itself and evals shellenv, checks
# links, identity, tools and defaults, then runs bootstrap a second time
# and checks that it changed nothing.
# Safari settings are best-effort: unset is a skip (no Full Disk Access),
# present-but-wrong is a failure.

set -uo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT
export NONINTERACTIVE=1 DOTFILES_INSTALL_APPS="${DOTFILES_INSTALL_APPS:-0}"

# shellcheck source=test/lib-assert.sh
. "$DOTFILES_ROOT/test/lib-assert.sh"

cd "$DOTFILES_ROOT" || exit 1

# Test the same login path as Terminal before preparing this SSH session.
# shellcheck disable=SC2016  # zsh expands its own variables
assert_eq "clean login initializes Homebrew and selects its Git" "/opt/homebrew:/opt/homebrew/bin/git" \
  "$(env -i HOME="$HOME" USER="$(id -un)" SHELL=/bin/zsh PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    /bin/zsh -lic 'print -r -- "$HOMEBREW_PREFIX:$commands[git]"')"

for prefix in /opt/homebrew /usr/local; do
  if [ -x "$prefix/bin/brew" ]; then
    eval "$("$prefix/bin/brew" shellenv)"
    break
  fi
done
PATH="$HOME/.local/bin:$DOTFILES_ROOT/bin:$PATH"; export PATH

printf '\n=== assertions after bootstrap ===\n'
assert_runs "xcode-select -p" xcode-select -p
assert_command brew
assert_symlink "$HOME/.zshrc" "$DOTFILES_ROOT/zsh/zshrc.symlink"
assert_not_symlink "$HOME/.gitconfig"
assert_symlink "$HOME/.gitconfig.shared" "$DOTFILES_ROOT/git/gitconfig.shared.symlink"
assert_eq "global Git reads included email" "$GIT_AUTHOREMAIL" "$(git config --global --includes user.email)"
assert_symlink "$HOME/.gitignore" "$DOTFILES_ROOT/git/gitignore.symlink"
assert_symlink "$HOME/.config/nvim" "$DOTFILES_ROOT/nvim"
assert_symlink "$HOME/.config/ghostty/config" "$DOTFILES_ROOT/ghostty/config"
assert_not_symlink "$HOME/.gitconfig.local"
assert_eq "user.name" "${GIT_AUTHORNAME:-}" "$(git config --file "$HOME/.gitconfig.local" user.name)"
assert_eq "credential.helper" "osxkeychain" "$(git config --file "$HOME/.gitconfig.local" credential.helper)"
assert_zsh_loads "$HOME"
zsh_path="$(zsh -i -c 'printf %s "$PATH"' 2>/dev/null)"
assert_path_component "$DOTFILES_ROOT/bin" "$zsh_path"
assert_path_component "$HOME/.local/bin" "$zsh_path"
for cmd in ack gls fd git gitleaks grc jq nvim pygmentize rg shellcheck tmux tree-sitter; do
  assert_command "$cmd"
done
assert_min_version nvim "$NVIM_MIN_VERSION" "$(nvim_version nvim)"
assert_runs "tree-sitter CLI works before Neovim starts" tree-sitter --version
expected_lock="$(mktemp)" || exit 1
cp nvim/lazy-lock.json "$expected_lock" || exit 1
assert_runs "LazyVim installs pinned plugins and builds parsers" \
  env EXPECTED_LOCK="$expected_lock" GIT_TERMINAL_PROMPT=0 nvim --headless README.md -c 'luafile test/nvim-first-launch.lua'
assert_runs "first launch preserves lazy-lock.json" cmp "$expected_lock" nvim/lazy-lock.json
rm -f "$expected_lock"
assert_runs "pygmentize -V" pygmentize -V
assert_runs "catt on a file" "$DOTFILES_ROOT/bin/catt" "$DOTFILES_ROOT/README.md"
if [ "$DOTFILES_INSTALL_APPS" = 1 ]; then
  printf '\n=== applications (--apps) ===\n'
  assert_dir "/Applications/Ghostty.app"
  assert_dir "/Applications/Docker.app"
  assert_runs "Rosetta 2 usable" /usr/bin/arch -x86_64 /usr/bin/true
  assert_eq "Rectangle launches on login" "1" "$(defaults read com.knollsoft.Rectangle launchOnLogin 2>/dev/null)"
fi

printf '\n=== macOS defaults ===\n'
assert_defaults com.apple.dock orientation left
assert_defaults com.apple.dock autohide 1
assert_defaults com.apple.dock tilesize 24
assert_defaults com.apple.dock show-recents 0
assert_defaults com.apple.dock launchanim 0
assert_defaults com.apple.dock mru-spaces 0
assert_defaults com.apple.WindowManager StandardHideWidgets 1
assert_defaults com.apple.WindowManager StageManagerHideWidgets 1
assert_defaults com.apple.finder ShowPathbar 1
assert_defaults NSGlobalDomain KeyRepeat 1
assert_defaults NSGlobalDomain InitialKeyRepeat 15
assert_defaults com.apple.controlcenter BatteryShowPercentage 1
assert_defaults com.apple.finder FXPreferredViewStyle Nlsv
assert_defaults NSGlobalDomain AppleShowAllExtensions 1
assert_defaults NSGlobalDomain WebKitDeveloperExtras 1
assert_defaults_optional com.apple.Safari IncludeDevelopMenu 1
assert_defaults_optional com.apple.Safari IncludeInternalDebugMenu 1

printf '\n=== second run (inert set) ===\n'
log2="${TMPDIR:-/tmp}/bootstrap-2.log"
touch -t 200001010000 "$HOME/.gitconfig.local"
marker="${TMPDIR:-/tmp}/inert-marker"; touch "$marker"
# Snapshots for the inert set: links under $HOME and ~/.config with their
# targets (snapshot_links in test/lib-assert.sh), and the installed formula
# and cask sets, compared afterwards rather than inferred from Homebrew's
# wording.
snapshot_packages () {
  { brew list --formula 2>/dev/null; brew list --cask 2>/dev/null; } | LC_ALL=C sort
}
links_before="$(snapshot_links)"
packages_before="$(snapshot_packages)"
# Rectangle's login preference is written only when it is not already set,
# so its preferences file must survive the second run untouched.
rectangle_prefs="$HOME/Library/Preferences/com.knollsoft.Rectangle.plist"
prefs_before="$(stat -f '%N %m' "$rectangle_prefs" 2>/dev/null || true)"
/bin/bash "$DOTFILES_ROOT/script/bootstrap" </dev/null 2>&1 | tee "$log2"
rc="${PIPESTATUS[0]}"  # read before anything else runs
assert_exit "second bootstrap run" 0 "$rc"
assert_eq "no new backups under HOME or ~/.config" "" "$(find "$HOME" -maxdepth 3 -name '*.backup.*' -not -path "$HOME/Library/*")"
assert_eq "every link and its target unchanged" "$links_before" "$(snapshot_links)"
assert_eq "formula and cask set unchanged" "$packages_before" "$(snapshot_packages)"
assert_eq "Rectangle preference untouched" "$prefs_before" "$(stat -f '%N %m' "$rectangle_prefs" 2>/dev/null || true)"
assert_untouched "$HOME/.gitconfig.local untouched" "$HOME/.gitconfig.local" "$marker"
assert_contains "command line tools left alone" "command line tools present" "$(cat "$log2")"
assert_contains "login shell left alone" "login shell is zsh" "$(cat "$log2")"

t_summary "tart-assert"
