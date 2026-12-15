#!/usr/bin/env bash
#
# nvim/install.sh -- link ~/.config/nvim to the Neovim config in this checkout.
# The linking rules (create the parent, leave a correct link alone, back up
# anything else with a timestamped name, work with spaces on either side)
# live in link_config in script/lib.sh, shared with ghostty/install.sh.

set -euo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

link_config "$DOTFILES_ROOT/nvim" "$HOME/.config/nvim" "Neovim config"
