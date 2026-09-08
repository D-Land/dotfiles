-- Bootstrap lazy.nvim (stable branch) and load LazyVim plus the specs in
-- lua/plugins/. lazy-lock.json is tracked, so every machine restores the
-- same plugin commits; update it deliberately with :Lazy update and commit.
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system({
    "git", "clone", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- LazyVim records the extras you enable in lazyvim.json next to the config.
-- ~/.config/nvim is a symlink into the checkout, so that file would land in
-- the repository as an untracked, machine-local artifact. Keep it under the
-- XDG state directory instead (~/.local/state/nvim on both platforms).
vim.g.lazyvim_json = vim.fn.stdpath("state") .. "/lazyvim.json"

require("lazy").setup({
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    { import = "plugins" },
  },
  defaults = {
    -- LazyVim's own plugins are lazy-loaded where it makes sense; custom
    -- plugins load at startup unless they say otherwise.
    lazy = false,
    -- Always use the commits in lazy-lock.json, never a release tag.
    version = false,
  },
  install = { colorscheme = { "tokyonight", "habamax" } },
  checker = { enabled = false },
  change_detection = { notify = false },
  performance = {
    rtp = {
      -- Built-ins nothing here uses.
      disabled_plugins = {
        "gzip",
        "matchit",
        "matchparen",
        "netrwPlugin",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})
