local plugin = "goda_migemo"
local registered = false
local M = {}

function M.request(method, ...)
  if not registered then
    local bin = vim.g.goda_migemo_bin or vim.fn.stdpath("data") .. "/goda-migemo/goda-migemo"
    vim.fn["goda#register"](plugin, bin)
    registered = true
  end
  return vim.fn["goda#request"](plugin, method, ...)
end

function M.notify(err)
  vim.schedule(function()
    vim.notify("goda-migemo: " .. tostring(err), vim.log.levels.ERROR)
  end)
end

function M.pattern(word, case)
  if not case then
    local ignore = vim.o.ignorecase and not (vim.o.smartcase and word:find("[A-Z]"))
    case = ignore and [[\c]] or [[\C]]
  end
  local expression = M.request("query", word)
  assert(type(expression) == "string" and expression ~= "" and not expression:find("[%z\r\n/?]"),
    "invalid search expression from the Go process")
  expression = [[\m]] .. case .. expression
  vim.regex(expression)
  return expression
end

return M
