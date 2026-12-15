#!/usr/bin/env bash
#
# ghostty/install.sh -- link ~/.config/ghostty/config to the Ghostty config in
# this checkout, the path Ghostty reads on macOS and Linux. The linking rules
# live in link_config in script/lib.sh, shared with nvim/install.sh.

set -euo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

link_config "$DOTFILES_ROOT/ghostty/config" "$HOME/.config/ghostty/config" "Ghostty config"
