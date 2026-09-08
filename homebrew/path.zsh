# Put Homebrew on PATH and its zsh completions on fpath. When brew is
# already on PATH (an inherited login environment) the `shellenv` eval is
# skipped, which saves 30 to 50 ms per shell; the fpath entry is still added
# so Homebrew's completions load through compinit.
if (( $+commands[brew] )); then
  _brew_prefix="${commands[brew]:h:h}"
else
  _brew_prefix=""
  for _candidate in /opt/homebrew /usr/local; do
    if [[ -x "$_candidate/bin/brew" ]]; then
      _brew_prefix="$_candidate"
      eval "$("$_candidate/bin/brew" shellenv)"
      break
    fi
  done
  unset _candidate
fi

if [[ -n "$_brew_prefix" && -d "$_brew_prefix/share/zsh/site-functions" ]]; then
  fpath=("$_brew_prefix/share/zsh/site-functions" $fpath)
fi
unset _brew_prefix
