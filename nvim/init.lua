-- Neovim entry point: bootstrap lazy.nvim and LazyVim (lua/config/lazy.lua).
-- Linked to ~/.config/nvim by nvim/install.sh. The first launch downloads
-- the plugins pinned in lazy-lock.json; that is not a hang.
require("config.lazy")
