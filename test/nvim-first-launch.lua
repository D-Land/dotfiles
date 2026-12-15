-- Run after startup in a fresh VM. A successful nvim exit alone can hide
-- plugin errors, and quitting immediately interrupts the parser builds.
local function check()
  local data = vim.fn.stdpath("data")
  local pins = vim.json.decode(table.concat(vim.fn.readfile(vim.env.EXPECTED_LOCK), "\n"))
  for name, pin in pairs(pins) do
    local dir = data .. "/lazy/" .. name
    local head = vim.system({ "git", "-C", dir, "rev-parse", "HEAD" }, { text = true }):wait()
    assert(head.code == 0 and vim.trim(head.stdout) == pin.commit, "Wrong or missing revision for " .. name)
  end

  local parsers = require("nvim-treesitter")
  local ready = vim.wait(180000, function()
    local installed = parsers.get_installed("parsers")
    return vim.tbl_contains(installed, "bash") and vim.tbl_contains(installed, "markdown")
  end, 500)
  assert(ready, "First launch did not install the Bash and Markdown parsers")
end

vim.schedule(function()
  local ok, err = pcall(check)
  if not ok then
    vim.api.nvim_err_writeln(tostring(err))
    vim.cmd("cquit")
  end
  vim.cmd("qa!")
end)
