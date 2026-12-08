if vim.fn.has("nvim-0.12") == 0 or vim.g.loaded_goda_migemo then
  return
end
vim.g.loaded_goda_migemo = true

local plug = "<Plug>(goda-migemo-convert)"
vim.keymap.set("c", plug, function()
  require("goda_migemo").convert()
end)

local enter = vim.keycode("<CR>")
for _, mapping in ipairs(vim.api.nvim_get_keymap("c")) do
  if mapping.lhsraw == enter or mapping.lhsrawalt == enter then
    return
  end
end
local converted
vim.api.nvim_create_autocmd("CmdlineLeave", {
  callback = function()
    converted = nil
  end,
})
local confirm = "<Plug>(goda-migemo-confirm)"
local accept = "<Plug>(goda-migemo-accept)"
vim.keymap.set("c", confirm, function()
  converted = require("goda_migemo").convert() == true
end)
vim.keymap.set("c", accept, "<CR>")
vim.keymap.set("c", "<CR>", function()
  if converted ~= nil then
    local success = converted
    converted = nil
    return success and accept or enter
  end
  local kind = vim.fn.getcmdtype()
  if kind ~= "/" and kind ~= "?" then
    return enter
  end
  return confirm .. "<CR>"
end, { expr = true, remap = true })
