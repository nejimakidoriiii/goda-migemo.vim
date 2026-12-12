local parse = require("goda_migemo.input")
local rpc = require("goda_migemo.rpc")
local M = {}

local function visible_rows(win, buf)
  local info = vim.fn.getwininfo(win)[1]
  local last = info.botline
  if last < vim.api.nvim_buf_line_count(buf) and vim.fn.screenpos(win, last + 1, 1).row > 0 then
    last = last + 1
  end
  return vim.api.nvim_win_call(win, function()
    local rows = {}
    local row = info.topline
    while row <= last do
      local first = vim.fn.foldclosed(row)
      if first == -1 or row == first then
        rows[#rows + 1] = row
      end
      row = first == -1 and row + 1 or vim.fn.foldclosedend(row) + 1
    end
    return rows
  end)
end

function M.visible(origin, multi_window)
  local windows = multi_window and vim.api.nvim_tabpage_list_wins(0) or { origin.win }
  local lines = {}
  for order, win in ipairs(windows) do
    if vim.api.nvim_win_get_config(win).focusable then
      local buf = vim.api.nvim_win_get_buf(win)
      for _, row in ipairs(visible_rows(win, buf)) do
        local text = vim.api.nvim_buf_get_lines(buf, row - 1, row, true)[1]
        lines[#lines + 1] = { win = win, buf = buf, row = row, order = order, text = text }
      end
    end
  end
  return lines
end

local function boundary(text, col)
  local byte = text:byte(col + 1)
  return col >= 0 and col <= #text and (not byte or byte < 128 or byte >= 192)
end

local function next_col(text, col)
  return col + #vim.fn.strcharpart(text:sub(col + 1), 0, 1)
end

local function migemo_rank(origin, candidate)
  if candidate.buf == origin.buf and candidate.row == origin.row and candidate.col == origin.col then
    return { 2, candidate.win == origin.win and 0 or candidate.order, candidate.row, candidate.col }
  end
  if candidate.win == origin.win then
    return { 0, math.abs(candidate.row - origin.row), math.abs(candidate.col - origin.col), candidate.row,
      candidate.col }
  end
  return { 1, candidate.order, candidate.row, candidate.col }
end

local function migemo_hits(expression, origin, lines)
  local hits = {}
  for _, line in ipairs(lines) do
    local offset = 0
    while offset < #line.text do
      local _, first, last = unpack(vim.fn.matchstrpos(line.text, expression, offset))
      if first < 0 or first == #line.text then
        break
      end
      if last > first and boundary(line.text, first) and boundary(line.text, last) then
        local hit = { win = line.win, buf = line.buf, row = line.row, order = line.order, col = first,
          spans = { { first, last } } }
        hit.rank = migemo_rank(origin, hit)
        hits[#hits + 1] = hit
      end
      offset = last > first and last or next_col(line.text, first)
    end
  end
  table.sort(hits, function(a, b)
    for i, value in ipairs(a.rank) do
      if value ~= b.rank[i] then
        return value < b.rank[i]
      end
    end
    return false
  end)
  return hits
end

local function fuzzy_hits(input, origin, lines)
  local by_window = {}
  for _, line in ipairs(lines) do
    by_window[line.win] = by_window[line.win] or {}
    by_window[line.win][line.row] = line
  end
  local hits = rpc.request("fuzzy", input, { win = origin.win, row = origin.row, col = origin.col }, lines)
  assert(vim.islist(hits), "invalid fuzzy response from the Go process")
  for _, hit in ipairs(hits) do
    local line = by_window[hit.win] and by_window[hit.win][hit.row]
    assert(line and vim.islist(hit.columns) and hit.col == hit.columns[1], "invalid fuzzy hit")
    hit.buf = line.buf
    hit.spans = {}
    for _, col in ipairs(hit.columns) do
      assert(type(col) == "number" and col % 1 == 0 and col < #line.text and boundary(line.text, col),
        "invalid fuzzy match column")
      hit.spans[#hit.spans + 1] = { col, next_col(line.text, col) }
    end
  end
  return hits
end

function M.find(input, origin, lines)
  if input == "" or #lines == 0 then
    return {}
  end
  local hits
  local word, case = parse(input)
  if word then
    local ok, expression = pcall(rpc.pattern, word, case)
    if ok then
      hits = migemo_hits(expression, origin, lines)
    else
      rpc.notify(expression)
    end
  end
  if not hits then
    local ok, result = pcall(fuzzy_hits, input, origin, lines)
    if not ok then
      rpc.notify(result)
      return {}
    end
    hits = result
  end
  local seen, candidates = {}, {}
  for _, hit in ipairs(hits) do
    local key = ("%d:%d:%d"):format(hit.buf, hit.row, hit.col)
    local candidate = seen[key]
    if candidate then
      candidate.alternatives = candidate.alternatives or {}
      candidate.alternatives[#candidate.alternatives + 1] = hit
    else
      seen[key] = hit
      candidates[#candidates + 1] = hit
    end
  end
  return candidates
end

return M
