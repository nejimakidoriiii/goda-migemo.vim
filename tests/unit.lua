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

local rpc = require("goda_migemo.rpc")
local registrations, words = 0, {}
vim.fn["goda#register"] = function(plugin)
  assert(plugin == "goda_migemo")
  registrations = registrations + 1
end
vim.fn["goda#request"] = function(plugin, method, word)
  assert(plugin == "goda_migemo" and method == "query")
  words[#words + 1] = word
  return [[\%(東京\|TOKYO\)]]
end
vim.o.ignorecase, vim.o.smartcase = true, true
assert(vim.regex(rpc.pattern("Toukyou")):match_str("tokyo") == nil, "smartcase keeps an uppercase query sensitive")
assert(vim.regex(rpc.pattern("Toukyou", [[\c]])):match_str("tokyo") == 0, "explicit case overrides smartcase")
assert(registrations == 1 and vim.deep_equal(words, { "Toukyou", "Toukyou" }), "shared registration and raw word")

local candidates = require("goda_migemo.candidates")
vim.fn["goda#request"] = function()
  return "X"
end
local origin = { win = 1, buf = 1, row = 10, col = 6 }
local lines = {
  { win = 1, buf = 1, row = 9, order = 1, text = "   X  X" },
  { win = 1, buf = 1, row = 10, order = 1, text = "X     X  X" },
  { win = 1, buf = 1, row = 11, order = 1, text = "      X  X" },
  { win = 2, buf = 2, row = 1, order = 2, text = "X" },
  { win = 2, buf = 2, row = 2, order = 2, text = "X  X" },
  { win = 3, buf = 3, row = 1, order = 3, text = "X" },
  { win = 4, buf = 1, row = 10, order = 4, text = "X     X  X" },
}
local positions = vim.tbl_map(function(hit) return { hit.win, hit.row, hit.col } end,
  candidates.find("toukyou", origin, lines))
assert(vim.deep_equal({
  { 1, 10, 9 }, { 1, 10, 0 }, { 1, 9, 6 }, { 1, 11, 6 }, { 1, 9, 3 }, { 1, 11, 9 },
  { 2, 1, 0 }, { 2, 2, 0 }, { 2, 2, 3 }, { 3, 1, 0 }, { 1, 10, 6 },
}, positions), "Migemo distance, tie-break, window order and duplicate origin: " .. vim.inspect(positions))

vim.fn["goda#request"] = function()
  return [[\(]]
end
assert(not pcall(rpc.pattern, "toukyou"), "a malformed Vim expression must not reach consumers")
