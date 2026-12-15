# Neovim is the editor everywhere. Only defaulted when unset, so a value
# from ~/.localrc or the environment wins.
export EDITOR="${EDITOR:-nvim}"
export VISUAL="${VISUAL:-nvim}"

if (( $+commands[nvim] )); then
  alias vim='nvim'
fi

# e-dot -- open the dotfiles checkout in the editor. bin/e resolves VISUAL,
# EDITOR, then nvim, and handles a setting that carries arguments.
e-dot() {
  e "$DOTFILES_ROOT"
}
