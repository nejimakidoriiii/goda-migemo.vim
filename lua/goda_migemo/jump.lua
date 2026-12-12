local candidates = require("goda_migemo.candidates")
local api = vim.api
local ns = api.nvim_create_namespace("goda-migemo-jump")
local defaults = {
  multi_window = true,
  accept_keys = "JFKDLSAHGNUVRBYTMICEOXWPQZ",
  accept_best_key = "<Enter>",
  increase_cmd_height_if_zero = true,
  debug = false,
}
local last_input = ""
local drawing

api.nvim_set_hl(0, "GodaMigemoMatch", { default = true, link = "Search" })
api.nvim_set_hl(0, "GodaMigemoLabel", { default = true, link = "IncSearch" })

api.nvim_set_decoration_provider(ns, {
  on_win = function(_, win)
    return drawing and drawing[win] ~= nil or false
  end,
  on_range = function(_, win, buf, start_row, _, end_row, end_col)
    local rows = drawing[win]
    for row = start_row, end_row - (end_col == 0 and 1 or 0) do
      for _, hit in ipairs(rows[row] or {}) do
        for _, span in ipairs(hit.spans) do
          api.nvim_buf_set_extmark(buf, ns, row, span[1], {
            ephemeral = true, end_col = span[2], hl_group = "GodaMigemoMatch", priority = 200,
          })
        end
        if hit.label then
          api.nvim_buf_set_extmark(buf, ns, row, hit.col, {
            ephemeral = true, virt_text = { { hit.label, "GodaMigemoLabel" } }, virt_text_pos = "overlay",
            priority = 201,
          })
        end
        if hit.debug then
          api.nvim_buf_set_extmark(buf, ns, row, hit.col, {
            ephemeral = true, virt_text = { { hit.debug, "Comment" } }, virt_text_pos = "eol",
          })
        end
      end
    end
  end,
})

local function initial_input(opts)
  if opts.do_repeat then
    return last_input
  end
  local input = opts.input
  if type(input) == "table" then
    if input.reg then
      return vim.fn.getreg(input.reg)
    elseif input.expand then
      return vim.fn.expand(input.expand)
    end
  elseif type(input) == "string" then
    return input
  end
  return ""
end

local function is_on_screen(hit)
  local position = vim.fn.screenpos(hit.win, hit.row, hit.col + 1)
  if position.row == 0 or position.col == 0 then
    return false
  end
  return api.nvim_win_call(hit.win, function()
    if vim.fn.foldclosed(hit.row) == -1 then
      return true
    end
    if vim.wo.foldtext ~= "" then
      return hit.col == 0
    end
    local col = vim.fn.virtcol({ hit.row, hit.col + 1 }, true)[1]
    local left = vim.fn.winsaveview().leftcol
    local width = api.nvim_win_get_width(hit.win) - vim.fn.getwininfo(hit.win)[1].textoff
    return col > left and col <= left + width
  end)
end

local function visible_target(hit)
  if is_on_screen(hit) then
    return hit
  end
  for _, alternative in ipairs(hit.alternatives or {}) do
    if is_on_screen(alternative) then
      return alternative
    end
  end
end

local function display(hits, labels, best, debug)
  local marks, keys = {}, {}
  local next_label = 1
  for i, hit in ipairs(hits) do
    local target = visible_target(hit)
    local label = labels[next_label]
    while label and (keys[label] or label == best) do
      next_label = next_label + 1
      label = labels[next_label]
    end
    if target and label then
      keys[label] = target
      target.label = label
      next_label = next_label + 1
    end
    hit = target or hit
    if debug then
      hit.debug = hit.score and (" %.3f"):format(hit.score) or (" #%d"):format(i)
    end
    marks[hit.win] = marks[hit.win] or {}
    local row = hit.row - 1
    local rows = marks[hit.win]
    rows[row] = rows[row] or {}
    rows[row][#rows[row] + 1] = hit
  end
  if best then
    keys[best] = hits[1]
  end
  drawing = marks
  return keys
end

local function edit(input, key)
  if key == vim.keycode("<BS>") or key == "\b" then
    local last = vim.str_utfindex(input, "utf-32")
    return last == 0 and input or input:sub(1, vim.str_byteindex(input, "utf-32", last - 1))
  elseif key == "\21" then
    return ""
  elseif key ~= "" and key:byte() >= 32 and key:byte() ~= 127 and vim.fn.strchars(key) == 1 then
    return input .. key
  end
  return input
end

return function(opts)
  if drawing then
    return
  end
  opts = vim.tbl_extend("keep", opts or {}, defaults)
  local input = initial_input(opts)
  local labels = vim.fn.split(opts.accept_keys, [[\zs]])
  local best = opts.accept_best_key and vim.keycode(opts.accept_best_key)
  local win = api.nvim_get_current_win()
  local row, col = unpack(api.nvim_win_get_cursor(win))
  local origin = { win = win, buf = api.nvim_win_get_buf(win), row = row, col = col }
  local mode = api.nvim_get_mode().mode
  local multi_window = opts.multi_window and mode:sub(1, 2) ~= "no"
  local increased_height = vim.o.cmdheight == 0 and opts.increase_cmd_height_if_zero
  if increased_height then
    vim.o.cmdheight = 1
  end
  drawing = {}
  local ok, selected = pcall(function()
    repeat
      local lines = candidates.visible(origin, multi_window)
      local keys = display(candidates.find(input, origin, lines), labels, best, opts.debug)
      api.nvim_echo({ { "Jump> ", "Question" }, { input } }, false, {})
      vim.cmd.redraw({ bang = true })
      while true do
        local read, key = pcall(vim.fn.getcharstr)
        if not read or key == "\27" then
          return
        end
        if keys[key] then
          return keys[key]
        end
        local updated = edit(input, key)
        if updated ~= input then
          input = updated
          break
        end
      end
    until false
  end)
  last_input = input
  drawing = nil
  api.nvim_echo({}, false, {})
  if increased_height then
    vim.o.cmdheight = 0
  end
  vim.cmd.redraw({ bang = true })
  if not ok then
    error(selected, 0)
  end
  if selected then
    if mode:sub(1, 2) == "no" then
      vim.cmd.normal({ args = { "m'" }, bang = true })
    end
    api.nvim_set_current_win(selected.win)
    api.nvim_win_set_cursor(selected.win, { selected.row, selected.col })
  end
end
