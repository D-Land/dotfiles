# GNU ls from coreutils (`brew install coreutils` on macOS) when present.
if (( $+commands[gls] )); then
  alias ls='gls -F --color'
  alias ll='gls -lAh --color'
  alias l='gls -A -1 --color'
  alias la='gls -A --color'
fi

alias grep='grep --color'

# Numbered output on request.
alias catn='cat -n'
