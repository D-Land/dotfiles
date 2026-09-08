# GRC colorizes nifty unix tools all over the place.
#
# grc ships its own grc.zsh: under <Homebrew prefix>/etc on macOS and under
# /etc on Ubuntu. Derive the prefix from the grc binary's location rather than
# calling `brew --prefix`, which costs tens of milliseconds per shell start.
if (( $+commands[grc] )); then
  for _grc_rc in "${commands[grc]:h:h}/etc/grc.zsh" /etc/grc.zsh; do
    if [[ -r "$_grc_rc" ]]; then
      source "$_grc_rc"
      break
    fi
  done
  unset _grc_rc
fi
