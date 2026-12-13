# macOS path_helper can put brew on PATH after /usr/bin without setting
# Homebrew's environment. A login shell can also reorder an inherited PATH.
if (( $+commands[brew] )); then
  _brew_prefix="${commands[brew]:h:h}"
else
  _brew_prefix=""
  for _candidate in /opt/homebrew /usr/local; do
    if [[ -x "$_candidate/bin/brew" ]]; then
      _brew_prefix="$_candidate"
      break
    fi
  done
  unset _candidate
fi

if [[ -n "$_brew_prefix" ]]; then
  typeset -U path fpath
  if [[ "$HOMEBREW_PREFIX" != "$_brew_prefix" ]]; then
    eval "$("$_brew_prefix/bin/brew" shellenv zsh)"
  fi
  path=("$_brew_prefix/bin" "$_brew_prefix/sbin" $path)
  if [[ -d "$_brew_prefix/share/zsh/site-functions" ]]; then
    fpath=("$_brew_prefix/share/zsh/site-functions" $fpath)
  fi
fi
unset _brew_prefix
