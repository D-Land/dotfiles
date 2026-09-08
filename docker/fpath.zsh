# Docker Desktop generates zsh completions under ~/.docker/completions and
# offers to append that directory to ~/.zshrc. That file is a symlink into
# this checkout, so the append would land in the repo with a hardcoded home
# path. This does the same thing portably, and loads before compinit so the
# completions are found on a fresh shell; leave Docker's own edit declined.
if [[ -d "$HOME/.docker/completions" ]]; then
  fpath=("$HOME/.docker/completions" $fpath)
fi
