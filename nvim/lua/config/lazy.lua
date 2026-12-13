-- Make the entire plugin spec available on the first install. If lazy.nvim
-- installs LazyVim in a separate pass, it rewrites the lockfile before it
-- knows about LazyVim's dependencies and loses their pins.
local root = vim.fn.stdpath("data") .. "/lazy/"
local lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json"
local pins

local function bootstrap(repo)
  local name = repo:match("[^/]+$")
  local dest = root .. name
  if vim.uv.fs_stat(dest) then
    return dest
  end

  pins = pins or vim.json.decode(table.concat(vim.fn.readfile(lockfile), "\n"))
  local commit = assert(pins[name] and pins[name].commit, "Missing lockfile pin for " .. name)
  vim.fn.mkdir(root, "p")
  -- Publish only a complete checkout so a failed download can be retried.
  local tmp = assert(vim.uv.fs_mkdtemp(dest .. ".XXXXXX"))
  local function git(args)
    local result = vim.system(args, { text = true }):wait()
    if result.code ~= 0 then
      vim.fn.delete(tmp, "rf")
      error("Failed to install " .. name .. ": " .. result.stderr)
    end
  end
  git({ "git", "clone", "--filter=blob:none", "--no-checkout", "https://github.com/" .. repo .. ".git", tmp })
  git({ "git", "-C", tmp, "checkout", "--detach", commit })
  local ok, err = vim.uv.fs_rename(tmp, dest)
  if not ok then
    vim.fn.delete(tmp, "rf")
    assert(vim.uv.fs_stat(dest), err)
  end
  return dest
end

vim.opt.rtp:prepend(bootstrap("folke/lazy.nvim"))
bootstrap("LazyVim/LazyVim")

-- LazyVim records the extras you enable in lazyvim.json next to the config.
-- ~/.config/nvim is a symlink into the checkout, so that file would land in
-- the repository as an untracked, machine-local artifact. Keep it under the
-- XDG state directory instead (~/.local/state/nvim on both platforms).
vim.g.lazyvim_json = vim.fn.stdpath("state") .. "/lazyvim.json"

require("lazy").setup({
  lockfile = lockfile,
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    { import = "plugins" },
  },
  defaults = {
    -- LazyVim's own plugins are lazy-loaded where it makes sense; custom
    -- plugins load at startup unless they say otherwise.
    lazy = false,
    -- Follow branch commits instead of release tags on :Lazy update.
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
