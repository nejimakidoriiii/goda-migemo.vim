vim.opt.runtimepath:prepend(vim.fn.getcwd())
local parse = require("goda_migemo.input")

for _, case in ipairs({
  { "Toukyou", "Toukyou" },
  { "n", "n" },
  { "-", "-" },
  { [[\v\ctoukyou]], "toukyou", [[\c]] },
  { [[\C\Vtoukyou]], "toukyou", [[\C]] },
  { "", nil },
  { "abc", nil },
  { "東京", nil },
  { "toukyou.*", nil },
  { [[toukyou\c]], nil },
  { [[\c\Ctoukyou]], nil },
  { [[\v\mtoukyou]], nil },
}) do
  local word, modifier = parse(case[1])
  assert(word == case[2] and modifier == case[3], vim.inspect(case))
end

local convert = require("goda_migemo").convert
local calls = 0
local function unexpected()
  calls = calls + 1
  error("unexpected call to goda.vim")
end
vim.fn["goda#register"] = unexpected
vim.fn["goda#request"] = unexpected
vim.keymap.set("c", "<F5>", convert)
for _, input in ipairs({ ":let g:ordinary_command = 1<F5><CR>", [=[/toukyou\c<F5><C-c>]=] }) do
  vim.api.nvim_feedkeys(vim.keycode(input), "mx", false)
end
assert(vim.g.ordinary_command == 1 and calls == 0, "non-search or excluded input reached goda.vim")
