if vim.fn.has("nvim-0.12") == 0 or vim.g.loaded_goda_migemo then
  return
end
vim.g.loaded_goda_migemo = true

vim.api.nvim_create_user_command("GodaMigemoJump", function(args)
  require("goda_migemo").jump({ input = args.args })
end, { nargs = "*" })
vim.api.nvim_create_user_command("GodaMigemoJumpReg", function(args)
  require("goda_migemo").jump({ input = { reg = args.args } })
end, { nargs = 1 })
vim.api.nvim_create_user_command("GodaMigemoJumpExpand", function(args)
  require("goda_migemo").jump({ input = { expand = args.args } })
end, { nargs = 1 })
vim.api.nvim_create_user_command("GodaMigemoJumpRepeat", function()
  require("goda_migemo").jump({ do_repeat = true })
end, {})

local pending_display
local pending_leave
local cmdline_generation = 0
local converted

local function convert_search()
  local direction = vim.fn.getcmdtype()
  local original = vim.fn.getcmdline()
  local success = require("goda_migemo").convert() == true
  if success then
    pending_display = {
      direction = direction,
      original = original,
      expression = vim.fn.getcmdline(),
      generation = cmdline_generation,
    }
  end
  return success
end

vim.api.nvim_create_autocmd("CmdlineEnter", {
  callback = function()
    cmdline_generation = cmdline_generation + 1
    pending_display = nil
    if pending_leave then
      vim.api.nvim_del_autocmd(pending_leave)
      pending_leave = nil
    end
  end,
})
vim.api.nvim_create_autocmd("CmdlineLeavePre", {
  callback = function()
    converted = nil
    local display = pending_display
    pending_display = nil
    if not display then
      return
    end
    pending_leave = vim.api.nvim_create_autocmd("CmdlineLeave", {
      pattern = display.direction,
      once = true,
      callback = function()
        pending_leave = nil
        local abort = vim.v.event.abort
        if (abort and abort ~= 0) or display.direction ~= vim.fn.getcmdtype()
          or display.expression ~= vim.fn.getcmdline() then
          return
        end
        vim.schedule(function()
          if display.generation == cmdline_generation and vim.fn.getcmdtype() == "" then
            vim.api.nvim_echo({ { display.direction .. display.original } }, false, {})
          end
        end)
      end,
    })
  end,
})

local plug = "<Plug>(goda-migemo-convert)"
vim.keymap.set("c", plug, convert_search)

local enter = vim.keycode("<CR>")
for _, mapping in ipairs(vim.api.nvim_get_keymap("c")) do
  if mapping.lhsraw == enter or mapping.lhsrawalt == enter then
    return
  end
end
local confirm = "<Plug>(goda-migemo-confirm)"
local accept = "<Plug>(goda-migemo-accept)"
vim.keymap.set("c", confirm, function()
  converted = convert_search()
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
