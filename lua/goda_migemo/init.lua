local parse = require("goda_migemo.input")
local plugin = "goda_migemo"
local registered = false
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
  if not case then
    local ignore = vim.o.ignorecase and not (vim.o.smartcase and word:find("[A-Z]"))
    case = ignore and [[\c]] or [[\C]]
  end

  local ok, err = pcall(function()
    if not registered then
      local bin = vim.g.goda_migemo_bin or vim.fn.stdpath("data") .. "/goda-migemo/goda-migemo"
      vim.fn["goda#register"](plugin, bin)
      registered = true
    end
    local expression = vim.fn["goda#request"](plugin, "query", word)
    assert(type(expression) == "string" and expression ~= "" and not expression:find("[%z\r\n/?]"),
      "invalid search expression from the Go process")
    expression = [[\m]] .. case .. expression
    vim.regex(expression)
    assert(vim.fn.setcmdline(expression) == 0, "could not replace search line")
  end)
  if not ok then
    vim.schedule(function()
      vim.notify("goda-migemo: " .. tostring(err), vim.log.levels.ERROR)
    end)
  end
  return ok
end

return M
