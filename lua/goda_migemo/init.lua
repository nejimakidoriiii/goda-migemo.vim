local parse = require("goda_migemo.input")
local rpc = require("goda_migemo.rpc")
local M = {}

function M.convert()
  local direction = vim.fn.getcmdtype()
  if direction ~= "/" and direction ~= "?" then
    return
  end

  local word, case = parse(vim.fn.getcmdline())
  if not word then
    return
  end
  local ok, err = pcall(function()
    local expression = rpc.pattern(word, case)
    assert(vim.fn.setcmdline(expression) == 0, "could not replace search line")
  end)
  if not ok then
    rpc.notify(err)
  end
  return ok
end

function M.jump(opts)
  require("goda_migemo.jump")(opts)
end

return M
