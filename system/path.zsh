# PATH: the dotfiles bin first, then ~/.local/bin (where linux/install.sh puts
# Neovim on Ubuntu), then whatever was inherited, then /usr/local/{bin,sbin}
# at the end. `typeset -U` keeps the first occurrence of each entry, so the
# list stays the same however many times this file is loaded.
typeset -U path
path=("$DOTFILES_ROOT/bin" "$HOME/.local/bin" $path /usr/local/bin /usr/local/sbin)
export PATH
