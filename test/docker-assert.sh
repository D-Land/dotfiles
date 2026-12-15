#!/usr/bin/env bash
#
# test/docker-assert.sh -- runs inside the Linux fixture container. Runs
# bootstrap twice with stdin from /dev/null: checks links, identity, shell
# startup and tools after the first run, checks that the second run changed
# nothing, then runs lint with the shellcheck bootstrap installed.
#
# Runs as a bare command, not a login shell, so it sets up its own PATH.
# If a command assertion fails, suspect PATH before suspecting bootstrap.

set -uo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT
export NONINTERACTIVE=1
PATH="$HOME/.local/bin:$DOTFILES_ROOT/bin:$PATH"; export PATH

# shellcheck source=test/lib-assert.sh
. "$DOTFILES_ROOT/test/lib-assert.sh"

cd "$DOTFILES_ROOT" || exit 1

log1="${TMPDIR:-/tmp}/bootstrap-1.log"
log2="${TMPDIR:-/tmp}/bootstrap-2.log"

printf '\n=== bootstrap, first run ===\n'
"$DOTFILES_ROOT/script/bootstrap" </dev/null 2>&1 | tee "$log1"
rc="${PIPESTATUS[0]}"  # read before anything else runs; bootstrap's status, not tee's
assert_exit "first bootstrap run" 0 "$rc"
if [ "$rc" -ne 0 ]; then
  t_summary "docker-assert" ; exit 1
fi

printf '\n=== assertions after the first run ===\n'
assert_symlink "$HOME/.zshrc" "$DOTFILES_ROOT/zsh/zshrc.symlink"
assert_not_symlink "$HOME/.gitconfig"
assert_symlink "$HOME/.gitconfig.shared" "$DOTFILES_ROOT/git/gitconfig.shared.symlink"
assert_eq "global Git reads included email" "$GIT_AUTHOREMAIL" "$(git config --global --includes user.email)"
assert_symlink "$HOME/.gitignore" "$DOTFILES_ROOT/git/gitignore.symlink"
assert_symlink "$HOME/.config/nvim" "$DOTFILES_ROOT/nvim"
assert_symlink "$HOME/.config/ghostty/config" "$DOTFILES_ROOT/ghostty/config"
assert_not_symlink "$HOME/.gitconfig.local"
assert_eq "user.name" "$GIT_AUTHORNAME" "$(git config --file "$HOME/.gitconfig.local" user.name)"
assert_eq "user.email" "$GIT_AUTHOREMAIL" "$(git config --file "$HOME/.gitconfig.local" user.email)"
assert_eq "credential.helper" "cache" "$(git config --file "$HOME/.gitconfig.local" credential.helper)"
# A plain lookup, not --global: git 2.43 does not follow [include] for a
# single-scope read, and a plain lookup is what commits use anyway.
assert_eq "git sees the included identity" "$GIT_AUTHORNAME" "$(cd / && git config user.name)"
assert_zsh_loads "$HOME"
zsh_path="$(zsh -i -c 'printf %s "$PATH"' 2>/dev/null)"
assert_path_component "$DOTFILES_ROOT/bin" "$zsh_path"
assert_path_component "$HOME/.local/bin" "$zsh_path"
assert_eq "DOTFILES_ROOT from zsh" "$DOTFILES_ROOT" "$(zsh -i -c 'printf %s "$DOTFILES_ROOT"' 2>/dev/null)"
assert_eq "PROJECTS default" "$HOME/code" "$(zsh -i -c 'printf %s "$PROJECTS"' 2>/dev/null)"
assert_eq "EDITOR default" "nvim" "$(zsh -i -c 'printf %s "$EDITOR"' 2>/dev/null)"
for cmd in zsh git curl gcc ack fdfind fd grc jq pygmentize rg shellcheck tmux nvim; do
  assert_command "$cmd"
done
assert_symlink "$HOME/.local/bin/nvim" "$HOME/.local/nvim/bin/nvim"
assert_min_version nvim "$NVIM_MIN_VERSION" "$(nvim_version nvim)"
assert_runs "pygmentize -V" pygmentize -V
assert_runs "fd --version" fd --version
assert_runs "catt on a file" "$DOTFILES_ROOT/bin/catt" "$DOTFILES_ROOT/README.md"
assert_contains "homebrew installer skipped" "skipped homebrew/install.sh" "$(cat "$log1")"
assert_not_contains "macOS defaults never ran" "set-defaults" "$(cat "$log1")"
assert_not_contains "no symlink prompt survived" "File already exists" "$(cat "$log1")"
assert_not_contains "no identity prompt survived" "What is your git author" "$(cat "$log1")"
assert_contains "final line reports success" "All installed" "$(cat "$log1")"

printf '\n=== bootstrap, second run ===\n'
touch -t 200001010000 "$HOME/.gitconfig.local"
marker="${TMPDIR:-/tmp}/inert-marker"; touch "$marker"
# Snapshots for the inert set: every link under $HOME and ~/.config with its
# target (snapshot_links in test/lib-assert.sh), and the installed package
# set, compared after the second run.
snapshot_packages () {
  dpkg-query -W -f '${Package}\n' 2>/dev/null | LC_ALL=C sort
}
links_before="$(snapshot_links)"
packages_before="$(snapshot_packages)"
"$DOTFILES_ROOT/script/bootstrap" </dev/null 2>&1 | tee "$log2"
rc="${PIPESTATUS[0]}"
assert_exit "second bootstrap run" 0 "$rc"

printf '\n=== inert set after the second run ===\n'
assert_eq "no new backups under HOME or ~/.config" "" "$(find "$HOME" -maxdepth 3 -name '*.backup.*' -not -path "$HOME/.local/*")"
assert_eq "every link and its target unchanged" "$links_before" "$(snapshot_links)"
assert_eq "apt package set unchanged" "$packages_before" "$(snapshot_packages)"
assert_untouched "$HOME/.gitconfig.local untouched" "$HOME/.gitconfig.local" "$marker"
assert_contains "neovim not re-downloaded" "neovim present" "$(cat "$log2")"
assert_untouched "$HOME/.local/nvim untouched" "$HOME/.local/nvim" "$marker"
assert_contains "fd link left alone" "fd present" "$(cat "$log2")"

printf '\n=== lint inside the container ===\n'
assert_runs "script/test lint" "$DOTFILES_ROOT/script/test" lint

printf '\n=== unit tests inside the container ===\n'
assert_runs "script/test unit" /bin/bash "$DOTFILES_ROOT/script/test" unit

t_summary "docker-assert"
