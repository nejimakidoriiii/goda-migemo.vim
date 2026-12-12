local root = vim.fn.getcwd()
local profile = vim.env.MIGEMO_TEST_PROFILE
local tests = {}

local function eq(expected, actual, label)
  assert(vim.deep_equal(expected, actual),
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local function with_editor(run, diagnostics)
  local home = vim.fn.tempname()
  vim.fn.mkdir(home)
  local argv = { vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" }
  if diagnostics == "startup" then
    table.insert(argv, "-V2")
  end
  local channel = vim.fn.jobstart(argv, {
    rpc = true,
    env = {
      HOME = home,
      XDG_CONFIG_HOME = home .. "/config",
      XDG_DATA_HOME = home .. "/data",
      XDG_STATE_HOME = home .. "/state",
      XDG_CACHE_HOME = home .. "/cache",
    },
  })
  assert(channel > 0, "could not start embedded Neovim")
  local function exec(code, ...)
    return vim.rpcrequest(channel, "nvim_exec_lua", code, { ... })
  end
  local ok, err = xpcall(function()
    exec([[
      _G.test_notices = {}
      vim.notify = function(message)
        table.insert(test_notices, tostring(message))
      end
      vim.api.nvim_create_autocmd("CmdlineLeave", {
        pattern = { "/", "?" },
        callback = function()
          if not vim.v.event.abort then
            _G.test_confirmed = vim.fn.getcmdline()
            if test_requests then
              table.insert(test_requests, { "confirm", test_confirmed })
            end
          end
        end,
      })
      vim.o.wrapscan = false
      vim.o.incsearch = false
    ]])
    run(exec, channel)
  end, debug.traceback)
  vim.fn.jobstop(channel)
  vim.fn.jobwait({ channel }, 2000)
  vim.fn.delete(home, "rf")
  if not ok then
    error(err, 0)
  end
end

local function buffer(exec, lines, row)
  exec([[
    local lines, row = ...
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { row, 0 })
  ]], lines, row)
end

local function keys(exec, input)
  return exec([[
    vim.v.errmsg = ""
    _G.test_confirmed = nil
    local keys = vim.api.nvim_replace_termcodes(..., true, false, true)
    vim.api.nvim_feedkeys(keys, "mx", false)
    return {
      cursor = vim.api.nvim_win_get_cursor(0),
      history = vim.fn.histget("search", -1),
      pattern = vim.fn.getreg("/"),
      confirmed = test_confirmed,
      forward = vim.v.searchforward,
      error = vim.v.errmsg,
      notices = vim.deepcopy(test_notices),
    }
  ]], input)
end

local function enable(exec, scenario, diagnostics)
  exec([[
    local root, profile, scenario, diagnostics = ...
    vim.opt.runtimepath:prepend(root)
    assert(loadfile(profile))(scenario)
    local verbose = vim.o.verbose
    if diagnostics then
      assert(vim.o.verbosefile == "")
      assert(verbose == (diagnostics == "startup" and 2 or 0))
      if diagnostics == "load" then
        vim.o.verbose = 16
      end
    end
    vim.cmd.runtime("plugin/goda_migemo.lua")
    if diagnostics then
      assert(vim.o.verbose == (diagnostics == "load" and 16 or verbose) and vim.o.verbosefile == "")
      vim.o.verbose = verbose
    end
  ]], root, assert(profile, "run bash tests/run.sh /absolute/path/to/goda.vim"), scenario or "ready", diagnostics)
end

local function result(exec, input, lines, row)
  buffer(exec, lines, row or 1)
  return keys(exec, input)
end

local function typed_confirm(exec, channel, input)
  vim.rpcrequest(channel, "nvim_input", input)
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdline()]]) ~= ""
  end), "command line did not open")
  vim.rpcrequest(channel, "nvim_input", "<CR>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() == ""]])
  end), "command line did not close")
  return exec([[return { vim.api.nvim_win_get_cursor(0), vim.v.errmsg, vim.g.abbrev_ran or 0 }]])
end

local function command_line_display(exec)
  return exec([[
    local cells = {}
    for column = 1, vim.o.columns do
      cells[column] = vim.fn.screenstring(vim.o.lines, column)
    end
    return (table.concat(cells):gsub(" +$", ""):gsub(" +%[%d+/%d+%]$", ""))
  ]])
end

local function observe_search_leave(exec)
  exec([[
    _G.test_search_leaves = 0
    vim.api.nvim_create_autocmd("CmdlineLeave", {
      pattern = { "/", "?" },
      callback = function()
        vim.schedule(function()
          vim.schedule(function()
            test_search_leaves = test_search_leaves + 1
          end)
        end)
      end,
    })
  ]])
  return function(action)
    local previous = exec([[return test_search_leaves]])
    local observed = action()
    assert(vim.wait(3000, function()
      return exec([[return test_search_leaves > ... and vim.fn.getcmdtype() == ""]], previous)
    end), "search did not finish its scheduled callbacks")
    return command_line_display(exec), observed
  end
end

local function confirm_display(exec, channel, input)
  local direction, original, edited, row = unpack(input)
  vim.rpcrequest(channel, "nvim_input", direction .. edited .. "<Home><Del>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. original
  end), "edited search did not open")
  eq(direction .. original, command_line_display(exec), "display before Enter")
  vim.rpcrequest(channel, "nvim_input", "<CR>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() == "" and vim.fn.line(".") == ...]], row)
  end), "Migemo search did not reach the expected match")
  local display
  vim.wait(500, function()
    display = command_line_display(exec)
    return display == direction .. original
  end)
  local confirmed, history, pattern = unpack(exec([[
    return { test_confirmed, vim.fn.histget("search", -1), vim.fn.getreg("/") }
  ]]))
  assert(confirmed and confirmed ~= original and confirmed ~= "", "expected a converted expression")
  eq(confirmed, history, "search history after confirmation")
  eq(confirmed, pattern, "search register after confirmation")
  return display
end

local function check_confirmed_display(use_plug)
  local expected, actual = {}, {}
  for _, first in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      if use_plug then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      enable(exec)
      buffer(exec, { "東京", "記?号", "開始", "記?号", "東京" }, 3)
      local second = first == "/" and "?" or "/"
      local first_display = confirm_display(exec, channel, { first, "kana", "Xkana", first == "/" and 4 or 2 })
      local second_display = confirm_display(exec, channel,
        { second, [[\ctoukyou]], [[X\ctoukyou]], second == "/" and 5 or 1 })
      vim.list_extend(expected, { first .. "kana", second .. [[\ctoukyou]] })
      vim.list_extend(actual, { first_display, second_display })
    end)
  end
  eq(expected, actual, "confirmed command-line displays without Converted")
end

function tests.default_enter_displays_current_original()
  check_confirmed_display(false)
end

function tests.public_plug_displays_current_original()
  check_confirmed_display(true)
end

local function search_with_leave_handler(exec, channel, direction, cancel, nested, expression, numeric_abort, after_display_check)
  exec([[
    local cancel, nested, numeric_abort, after_display_check = ...
    vim.g.test_cancel_search = cancel
    if nested then
      vim.api.nvim_create_autocmd("DirChanged", {
        callback = function()
          vim.g.test_dir_changed = vim.v.event.cwd
        end,
      })
    end
    local options = {
      pattern = { "/", "?" },
      nested = nested,
      command = "let g:test_abort_before = v:event.abort | "
        .. (nested and "execute 'lcd ' .. fnameescape($HOME) | let g:test_abort_restored = v:event.abort | " or "")
        .. (numeric_abort and "let v:event.abort = v:event.abort || g:test_cancel_search | "
          or "if g:test_cancel_search | let v:event.abort = v:true | endif | ")
        .. "let g:test_abort_after = v:event.abort",
    }
    if after_display_check then
      vim.api.nvim_create_autocmd("CmdlineLeavePre", {
        pattern = options.pattern,
        once = true,
        callback = function()
          vim.api.nvim_create_autocmd("CmdlineLeave", options)
        end,
      })
    else
      vim.api.nvim_create_autocmd("CmdlineLeave", options)
    end
  ]], cancel, nested, numeric_abort, after_display_check)
  local after_leave = observe_search_leave(exec)
  buffer(exec, { "東京", "開始", "東京" }, 2)
  vim.rpcrequest(channel, "nvim_input", direction .. "toukyou")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. "toukyou"
  end), "search did not open")
  if expression then
    eq(0, exec([[return vim.fn.setcmdline(...)]], expression), "set native search expression")
  end
  local display = after_leave(function()
    vim.rpcrequest(channel, "nvim_input", "<CR>")
  end)
  local abort = exec([[return { vim.g.test_abort_before, vim.g.test_abort_after }]])
  if after_display_check then
    eq({ false, cancel }, vim.tbl_map(function(value)
      return value == true or value == 1
    end, abort), "abort before and after the later handler")
  else
    eq({ false, numeric_abort and (cancel and 1 or 0) or cancel }, abort, "abort before and after the later handler")
  end
  if nested then
    eq({ true, false }, exec([[return {
      vim.g.test_dir_changed == vim.env.HOME, vim.g.test_abort_restored,
    }]]), "DirChanged ran and the outer abort value was restored")
  end
  eq(cancel and 2 or (direction == "/" and 3 or 1), exec([[return vim.fn.line(".")]]),
    "native cancellation or search movement")
  return display
end

local function check_later_cancellation(nested, diagnostics, numeric_abort, after_display_check)
  local expected, actual = {}, {}
  local confirmed_expected, confirmed_actual = {}, {}
  for _, use_plug in ipairs({ false, true }) do
    for _, direction in ipairs({ "/", "?" }) do
      local cancelled_expression
      for _, cancel in ipairs({ false, true }) do
        with_editor(function(exec, channel)
          if use_plug then
            exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
          end
          enable(exec, "ready", diagnostics)
          local display = search_with_leave_handler(exec, channel, direction, cancel, nested, nil, numeric_abort,
            after_display_check)
          local events = exec([[return test_requests]])
          eq({ "request", "response", "confirm" }, vim.tbl_map(function(event) return event[1] end, events),
            "conversion before the later handler")
          local expression = events[3][2]
          assert(expression ~= "" and expression ~= "toukyou" and vim.endswith(expression, events[2][3]),
            "search line was not replaced by the RPC expression")
          if cancel then
            cancelled_expression = expression
            table.insert(actual, display)
          else
            table.insert(confirmed_expected, direction .. "toukyou")
            table.insert(confirmed_actual, display)
          end
        end, diagnostics)
      end
      with_editor(function(exec, channel)
        local native = search_with_leave_handler(exec, channel, direction, true, nested, cancelled_expression,
          numeric_abort, after_display_check)
        table.insert(expected, after_display_check and actual[#actual] == direction .. "toukyou"
          and direction .. "toukyou" or native)
      end, diagnostics)
    end
  end
  eq(expected, actual, "cancelled search display")
  eq(confirmed_expected, confirmed_actual, "display after non-cancelled search")
end

function tests.cancellation_after_display_check_allows_original_display()
  check_later_cancellation(false, nil, nil, true)
end

function tests.later_cmdline_leave_cancellation_does_not_display_original()
  check_later_cancellation(false)
end

function tests.nested_cmdline_leave_cancellation_does_not_display_original()
  check_later_cancellation(true)
end

function tests.numeric_cmdline_leave_abort_preserves_search_display()
  check_later_cancellation(false, nil, true)
end

function tests.startup_diagnostics_preserve_search_display()
  check_later_cancellation(false, "startup")
end

function tests.load_diagnostics_preserve_search_display()
  check_later_cancellation(false, "load")
end

function tests.cancelled_conversion_does_not_replace_next_plain_display()
  local lines = { "開始", "東京", "abc" }
  local standard, standard_cancelled
  with_editor(function(exec, channel)
    buffer(exec, lines, 1)
    local after_leave = observe_search_leave(exec)
    vim.rpcrequest(channel, "nvim_input", "/toukyou")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == "/" and vim.fn.getcmdline() == "toukyou"]])
    end), "native search did not open")
    standard_cancelled = after_leave(function()
      vim.rpcrequest(channel, "nvim_input", "<Esc>")
    end)
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "native search")
    standard = command_line_display(exec)
  end)
  with_editor(function(exec, channel)
    enable(exec)
    local after_leave = observe_search_leave(exec)
    exec([[vim.keymap.set("c", "<F5>", ...)]], assert(vim.env.MIGEMO_TEST_PLUG))
    buffer(exec, lines, 1)
    vim.rpcrequest(channel, "nvim_input", "/toukyou<F5>")
    assert(vim.wait(3000, function()
      return exec([[
        local expression = vim.fn.getcmdline()
        return vim.fn.getcmdtype() == "/" and #test_requests == 2
          and test_requests[2][1] == "response" and expression ~= "" and expression ~= "toukyou"
      ]])
    end), "public mapping did not convert the search before cancellation")
    local cancelled = after_leave(function()
      vim.rpcrequest(channel, "nvim_input", "<Esc>")
    end)
    eq(standard_cancelled, cancelled, "display immediately after cancellation")
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "plain search after cancellation")
    eq(standard, command_line_display(exec), "cancelled Original must not replace the plain display")
  end)
end

function tests.failed_conversion_does_not_replace_next_plain_display()
  local lines = { "開始", "東京", "kana" }
  local standard
  with_editor(function(exec, channel)
    buffer(exec, lines, 2)
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/kana"), "native search")
    standard = command_line_display(exec)
  end)
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, lines, 1)
    eq("/toukyou", confirm_display(exec, channel, { "/", "toukyou", "Xtoukyou", 2 }), "previous display")
    exec([[
      vim.fn["goda#request"] = function()
        return ""
      end
    ]])
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/kana"), "plain search after failed conversion")
    assert(vim.wait(3000, function()
      return exec([[return #test_notices == 1]])
    end), "no failure notification")
    eq(standard, command_line_display(exec), "previous Original must not replace the plain display")
  end)
end

function tests.enter_preserves_standard_abbreviations()
  for _, case in ipairs({
    { ":toukyou", "cabbrev toukyou let g:abbrev_ran = 1", 3, 1 },
    { "/abc", "cabbrev abc 東京", 5, 0 },
    { "?abc", "cabbrev abc 東京", 1, 0 },
  }) do
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec)
        end
        exec([[vim.cmd(...)]], case[2])
        buffer(exec, { "東京", "abc", "開始", "abc", "東京" }, 3)
        eq({ { case[3], 0 }, "", case[4] }, typed_confirm(exec, channel, case[1]), case[1])
        eq({}, exec([[return test_notices]]), "no notices")
        if enabled then
          eq({ { "confirm", case[1]:sub(1, 1) == ":" and "let g:abbrev_ran = 1" or "東京" } },
            exec([[return test_requests]]), "standard confirmation only")
        end
      end)
    end
  end
  with_editor(function(exec, channel)
    enable(exec)
    exec([[vim.cmd("cabbrev toukyou let g:abbrev_ran = 1")]])
    buffer(exec, { "開始", "東京" }, 1)
    eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), "eligible search still converts")
    local events = exec([[return test_requests]])
    eq({ "request", "response", "confirm" }, vim.tbl_map(function(event) return event[1] end, events),
      "eligible search confirms only once")
  end)
end

local function macro_result(exec, channel, input)
  local function send(keys)
    vim.rpcrequest(channel, "nvim_input", keys)
  end
  local function wait_for(code)
    assert(vim.wait(3000, function() return exec(code) end), "macro did not reach expected state")
  end
  local function reset()
    exec([[vim.g.macro_count = 0; vim.v.errmsg = ""; vim.api.nvim_win_set_cursor(0, { 1, 0 })]])
  end
  local function snapshot()
    return exec([[return { vim.g.macro_count, vim.api.nvim_win_get_cursor(0), vim.v.errmsg }]])
  end
  local command = input:sub(1, 1) == ":"
  reset()
  send("qa")
  wait_for([[return vim.fn.reg_recording() == "a"]])
  local expected = command and { { 1, 0 }, "", 0 } or { { 2, 0 }, "", 0 }
  eq(expected, typed_confirm(exec, channel, input), "recorded operation")
  local recorded = snapshot()
  send("q")
  wait_for([[return vim.fn.reg_recording() == ""]])
  local register = exec([[return vim.fn.getreg("a")]])
  eq(input .. "\r", register, "one Enter in recorded keys")
  reset()
  send("@a")
  wait_for(command and [[return vim.g.macro_count == 1]] or [[return vim.fn.line(".") >= 2]])
  return { register, recorded, snapshot() }
end

function tests.enter_preserves_macro_recording_and_replay()
  for _, case in ipairs({
    { ":let g:macro_count += 1", "let g:macro_count = 0" },
    { "/abc", "cabbrev abc 通常" },
    { "/toukyou", "cabbrev toukyou 通常", "missing-binary" },
  }) do
    local standard
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec, case[3])
        end
        exec([[vim.cmd(...)]], case[2])
        buffer(exec, { "開始", "通常", "abc", "toukyou", "東京" }, 1)
        local observed = macro_result(exec, channel, case[1])
        if enabled then
          eq(standard, observed, case[1] .. ": recording and replay match native Enter")
        else
          standard = observed
        end
      end)
    end
  end
end

function tests.enter_after_excluded_and_cancelled_search()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "abc", "東京" }, 1)
    eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "excluded search")
    vim.rpcrequest(channel, "nvim_input", "/toukyou")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdline() == "toukyou"]])
    end), "search to cancel did not open")
    vim.rpcrequest(channel, "nvim_input", "<Esc>")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == ""]])
    end), "cancelled search did not close")
    eq({ { "confirm", "abc" } }, exec([[return test_requests]]), "no RPC or confirmation on cancellation")
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), "next search still converts")
  end)
end

local function compare(input, lines, row, expected_cursor)
  local standard
  with_editor(function(exec)
    standard = result(exec, input, lines, row)
    if expected_cursor then
      eq(expected_cursor, standard.cursor, input .. ": expected standard match")
    end
  end)
  with_editor(function(exec)
    enable(exec)
    eq(standard, result(exec, input, lines, row), input .. ": standard search")
  end)
end

function tests.native_confirm_after_replacing_search_line()
  with_editor(function(exec)
    exec([[
      vim.keymap.set("c", "<CR>", '<Cmd>call setcmdline("東京")<CR><CR>')
    ]])
    local found = result(exec, "/toukyou<CR>", { "東京", "開始", "東京" }, 2)
    eq({ 3, 0 }, found.cursor, "native forward search")
    eq("東京", found.history, "native search history")
    eq("東京", found.pattern, "native search register")
    eq("東京", found.confirmed, "native confirmed pattern")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", { "東京", "開始", "東京" }, 2).cursor,
      "native backward search")
  end)
end

function tests.forward_search()
  with_editor(function(exec)
    eq("", exec([[return vim.fn.maparg("<CR>", "c")]]), "initial Enter map")
    enable(exec, "default-binary")
    local found = result(exec, "/toukyou<CR>", { "東京", "開始", "東京" }, 2)
    eq({ 3, 0 }, found.cursor, "forward match")
    assert(found.history ~= "toukyou", "history retained Original")
    eq(found.confirmed, found.history, "search history")
    eq(found.confirmed, found.pattern, "search register")
    eq(0, exec([[return vim.fn.match("東京", ...)]], found.pattern), "saved expression matches 東京")
  end)
end

function tests.backward_search()
  with_editor(function(exec)
    enable(exec)
    local lines = { "東京", "開始", "東京" }
    eq(0, exec([[return vim.fn["goda#is_running"]("goda_migemo")]]), "before first request")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", lines, 2).cursor, "first backward search")
    eq(1, exec([[return vim.fn["goda#is_running"]("goda_migemo")]]), "after first request")
    local host_pid = [[
      for _, item in ipairs(vim.api.nvim_list_chans()) do
        if item.mode == "rpc" and item.argv and item.argv[1] == vim.g.goda_migemo_bin then
          return vim.fn.jobpid(item.id)
        end
      end
    ]]
    local pid = exec(host_pid)
    assert(type(pid) == "number" and pid > 0, "missing Go process PID")
    eq({ 3, 0 }, result(exec, "/toukyou<CR>", lines, 2).cursor, "next forward search")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", lines, 2).cursor, "next backward search")
    eq(pid, exec(host_pid), "Go process must be reused")
  end)
end

if vim.env.GODA_TEST_STARTUP_DICT then
  function tests.explicit_startup_before_first_conversion()
    with_editor(function(exec)
      enable(exec)
      local channel, pid = unpack(exec([[
        vim.env.GODA_MIGEMO_DICT = vim.env.GODA_TEST_STARTUP_DICT
        local bin = vim.g.goda_migemo_bin
        assert(vim.fn["goda#is_running"]("goda_migemo") == 0)
        vim.fn["goda#start"](bin)
        for _, item in ipairs(vim.api.nvim_list_chans()) do
          if item.mode == "rpc" and item.argv and item.argv[1] == bin then
            return { item.id, vim.fn.jobpid(item.id) }
          end
        end
        error("no running Migemo RPC channel")
      ]]))
      assert(pid > 0)
      eq({}, exec([[return test_requests]]), "no conversion at startup")
      eq({ 2, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京" }).cursor, "first conversion")
      eq(pid, exec([[return vim.fn.jobpid(...)]], channel), "first conversion uses the same host")
      eq(0, exec([[return vim.fn.writefile({ tostring(...) }, vim.env.GODA_TEST_STARTUP_PID)]], pid), "record host PID")
    end)
  end
end

function tests.magic_modes()
  with_editor(function(exec)
    enable(exec)
    for _, magic in ipairs({ true, false }) do
      exec([[vim.o.magic = ...]], magic)
      for _, prefix in ipairs({ "", [[\v]], [[\m]], [[\M]], [[\V]] }) do
        eq({ 2, 0 }, result(exec, "/" .. prefix .. "toukyou<CR>", { "開始", "東京" }).cursor,
          ("magic=%s %s"):format(tostring(magic), prefix))
      end
    end
  end)
end

function tests.dictionary_punctuation_is_literal()
  with_editor(function(exec)
    enable(exec)
    for _, pair in ipairs({
      { "記?号", "記X号" }, { "記/号", "記X号" }, { "記-号", "記X号" }, { "例~文", "例X文" },
      { "東/|", "東/X" }, { "東?|", "東?X" }, { "東-|", "東-X" }, { "\\[]", "\\[X" },
    }) do
      for _, direction in ipairs({ "/", "?" }) do
        local lines = { pair[1], pair[2], "開始", pair[2], pair[1] }
        eq({ direction == "/" and 5 or 1, 0 },
          result(exec, direction .. "kana<CR>", lines, 3).cursor, direction .. pair[1])
      end
    end
  end)
end

function tests.hyphen_is_literal_with_or_without_cpo_l()
  for _, manual in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
      end
      enable(exec)
      local after_leave = observe_search_leave(exec)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      for _, enabled in ipairs({ false, true }) do
        local cpo = exec([[vim.opt.cpoptions:remove("l"); if ... then vim.opt.cpoptions:append("l") end
          return vim.o.cpoptions]], enabled)
        for _, direction in ipairs({ "/", "?" }) do
          local input = direction .. "-<CR>"
          local row = direction == "/" and 5 or 1
          local lines = { "0", "u", "開始", "0", "u" }
          local matching = vim.deepcopy(lines)
          matching[row] = "-"
          local display, found = after_leave(function()
            return result(exec, input, matching, 3)
          end)
          eq({ row, 0 }, found.cursor, "ASCII hyphen")
          eq(direction .. "-", display, "display with a matching hyphen")
          eq({ row, 0 }, result(exec, input, { "－", "u", "開始", "0", "－" }, 3).cursor, "fullwidth hyphen")
          buffer(exec, lines, 3)
          exec([[_G.test_confirmed = nil; vim.v.errmsg = ""]])
          vim.rpcrequest(channel, "nvim_input", direction .. "-")
          assert(vim.wait(3000, function()
            return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. "-"
          end), "hyphen search did not open")
          local absent_display = after_leave(function()
            vim.rpcrequest(channel, "nvim_input", "<CR>")
          end)
          local absent = exec([[return {
            confirmed = test_confirmed,
            pattern = vim.fn.getreg("/"),
            cursor = vim.api.nvim_win_get_cursor(0),
            error = vim.v.errmsg,
          }]])
          assert(type(absent.confirmed) == "string" and absent.confirmed ~= "" and absent.confirmed ~= "-",
            "current search did not confirm a converted expression")
          eq(absent.confirmed, absent.pattern, "current converted search register")
          eq({ 3, 0 }, absent.cursor, "non-candidates must not match")
          eq({ -1, -1 }, exec([[local pattern = vim.regex(...)
            return { pattern:match_str("0") or -1, pattern:match_str("u") or -1 }]], absent.pattern),
            "expression must not match non-candidates")
          eq({ -1, -1, -1, -1, -1 }, exec([[local pattern = vim.regex(...)
            return vim.tbl_map(function(line) return pattern:match_str(line) or -1 end,
              vim.api.nvim_buf_get_lines(0, 0, -1, false))]], absent.confirmed),
            "converted expression must not match any buffer line")
          eq(direction .. "-", absent_display, "display without a matching hyphen: " .. absent.error)
          eq(cpo, exec([[return vim.o.cpoptions]]), "cpoptions unchanged")
        end
      end
    end)
  end
end

function tests.regex_mixture_stays_original()
  compare("/toukyou.*<CR>", { "開始", "東京", "toukyou123" }, 1, { 3, 0 })
end

function tests.permitted_body_examples()
  with_editor(function(exec)
    enable(exec)
    for _, input in ipairs({ "Toukyou", "n", "-" }) do
      local found = result(exec, "/" .. input .. "<CR>", { "開始", input, "東京", "ん", "ー" })
      eq("", found.error, input .. ": valid search")
      assert(found.confirmed and found.confirmed ~= input and found.confirmed ~= "", input .. ": no Converted pattern")
    end
  end)
end

function tests.prefixes_in_both_orders()
  with_editor(function(exec)
    enable(exec)
    for _, prefix in ipairs({ [[\v\c]], [[\c\v]], [[\m\C]], [[\C\m]], [[\M\c]], [[\c\M]], [[\V\C]], [[\C\V]] }) do
      local found = result(exec, "/" .. prefix .. "toukyou<CR>", { "開始", "東京" })
      eq({ 2, 0 }, found.cursor, prefix .. ": converted match")
      local case = assert(prefix:match("\\[cC]"))
      assert(found.pattern:find(case, 1, true), prefix .. ": Converted did not retain " .. case)
    end
  end)
end

function tests.invalid_prefixes_and_excluded_bodies()
  for _, input in ipairs({ [[toukyou\c]], [[toukyou\v]], [[\v\mtoukyou]], [[\v\vtoukyou]], [[\c\Ctoukyou]],
    [[\]], [[\v]], [[\itoukyou]], "abc", "東京" }) do
    compare("/" .. input .. "<CR>", { "開始", "toukyou", "abc", "東京" })
  end
end

function tests.search_offset_stays_original()
  compare("/toukyou/e<CR>", { "開始", "東京", "toukyou" }, 1, { 3, 6 })
end

function tests.valid_prefix_search_without_notice()
  with_editor(function(exec)
    enable(exec)
    local found = result(exec, [[/\ctoukyou<CR>]], { "開始", "東京", "toukyou" })
    eq({ 2, 0 }, found.cursor, "explicit prefix selects Migemo")
    eq({}, found.notices, "notifications from successful search")
  end)
end

function tests.excluded_search_without_binary()
  with_editor(function(exec)
    enable(exec, "missing-binary")
    local found = result(exec, [[/toukyou\c<CR>]], { "開始", "東京", "TOUKYOU" })
    eq({ 3, 0 }, found.cursor, "standard search accepts trailing case modifier")
    eq([[toukyou\c]], found.confirmed, "original search line")
    eq([[toukyou\c]], found.pattern, "original pattern")
    eq({}, found.notices, "notifications from excluded search")
    eq({ { "confirm", [[toukyou\c]] } }, exec([[return test_requests]]), "excluded search must not request")
  end)
  compare([[/toukyou\c<CR>]], { "開始", "東京", "toukyou" }, 1, { 3, 0 })
end

local function check_case(exec, input, ic, sc, insensitive, explicit)
  exec([[vim.o.ignorecase, vim.o.smartcase = ...]], ic, sc)
  local found = result(exec, "/" .. input .. "<CR>", { "開始", "tokyo", "TOKYO", "東京" })
  eq({ insensitive and 2 or 3, 0 }, found.cursor, input .. ": case comparison")
  if explicit then
    assert(found.pattern:find(explicit, 1, true), input .. ": case modifier not retained")
  end
end

function tests.explicit_case_overrides_options()
  with_editor(function(exec)
    enable(exec)
    check_case(exec, [[\ctoukyou]], false, true, true, [[\c]])
    check_case(exec, [[\Ctoukyou]], true, false, false, [[\C]])
  end)
end

function tests.smartcase_uses_original_word()
  with_editor(function(exec)
    enable(exec)
    check_case(exec, "toukyou", false, false, false)
    check_case(exec, "Toukyou", false, true, false)
    check_case(exec, "toukyou", true, false, true)
    check_case(exec, "Toukyou", true, false, true)
    check_case(exec, "toukyou", true, true, true)
    check_case(exec, "Toukyou", true, true, false)
  end)
end

function tests.user_enter_mapping_is_preserved()
  for _, local_map in ipairs({ false, true }) do
    with_editor(function(exec)
      local before = exec([[
        vim.keymap.set("c", "<CR>", '<Cmd>call setcmdline("custom")<CR><CR>', { buffer = ... })
        return vim.fn.maparg("<CR>", "c", false, true)
      ]], local_map)
      enable(exec)
      eq(before, exec([[return vim.fn.maparg("<CR>", "c", false, true)]]), "existing Enter mapping")
      eq({ 3, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京", "custom" }).cursor, "existing Enter effect")
    end)
  end
end

function tests.user_enter_mapping_can_compose_plug()
  local plug = assert(vim.env.MIGEMO_TEST_PLUG, "set MIGEMO_TEST_PLUG to the documented conversion mapping")
  with_editor(function(exec)
    exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
    enable(exec)
    exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], plug)
    eq({ 2, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京" }).cursor, "user-selected conversion")
  end)
end

function tests.control_j_stays_plain()
  with_editor(function(exec)
    enable(exec)
    eq("", exec([[return vim.fn.maparg("<C-j>", "c")]]), "Ctrl-J map")
    local found = result(exec, "/toukyou<C-j>", { "開始", "東京", "toukyou" })
    eq({ 3, 0 }, found.cursor, "plain confirmation")
    eq("toukyou", found.pattern, "plain search pattern")
    eq({ { "confirm", "toukyou" } }, exec([[return test_requests]]), "plain search must not request")
  end)
end

local function preview(exec, channel, incsearch, direction)
  exec([[vim.o.incsearch = ...]], incsearch)
  buffer(exec, { "応答専用", "toukyou", "東京", "開始", "東京", "toukyou", "応答専用" }, 4)
  local function input(keys)
    vim.rpcrequest(channel, "nvim_input", keys)
  end
  local function snapshot(word, row)
    local observed
    assert(vim.wait(3000, function()
      observed = exec([[
        return { vim.fn.getcmdline(), vim.fn.getcmdtype(), vim.fn.line("."), vim.o.incsearch }
      ]])
      return observed[1] == word and observed[3] == row
    end), "unexpected input/preview state: " .. vim.inspect(observed))
    return observed
  end
  input(direction .. "touXkyou")
  local initial = snapshot("touXkyou", 4)
  input("<Home><Right><Right><Right><Del>")
  local edited = snapshot("toukyou", incsearch and (direction == "/" and 6 or 2) or 4)
  return { initial, edited }, function()
    input("<CR>")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == ""]])
    end), "Enter did not finish search")
    return exec([[return vim.api.nvim_win_get_cursor(0)]])
  end
end

function tests.native_preview_follows_incsearch()
  for _, incsearch in ipairs({ true, false }) do
    with_editor(function(exec, channel)
      local observed, finish = preview(exec, channel, incsearch, "/")
      eq({ { "touXkyou", "/", 4, incsearch }, { "toukyou", "/", incsearch and 6 or 4, incsearch } },
        observed, "standard preview before Enter")
      eq({ 6, 0 }, finish(), "normal confirmation")
    end)
  end
end

function tests.edited_search_line_changes_only_on_enter()
  for _, incsearch in ipairs({ true, false }) do
    for _, direction in ipairs({ "/", "?" }) do
      local standard
      with_editor(function(exec, channel)
        local finish
        standard, finish = preview(exec, channel, incsearch, direction)
        finish()
      end)
      for _, scenario in ipairs({ "ready", "response-candidate" }) do
        with_editor(function(exec, channel)
          enable(exec, scenario)
          local observed, finish = preview(exec, channel, incsearch, direction)
          eq(standard, observed, "standard preview before Enter")
          eq({}, exec([[return test_requests]]), "no request during editing")
          local replaced = scenario == "response-candidate"
          local row = replaced and 7 or 5
          eq({ direction == "/" and row or 8 - row, 0 }, finish(), "search follows RPC response")
          local events = exec([[return test_requests]])
          eq(3, #events, "request, response and confirmation")
          eq({ "request", "toukyou", "toukyou" }, events[1], "request uses final Original")
          eq({ "response", "toukyou" }, { events[2][1], events[2][2] }, "Original persists until response")
          eq("confirm", events[3][1], "confirmation follows response")
          eq({ 0, -1 }, exec([[local selected, rejected, pattern = ...
            return { vim.fn.match(selected, pattern), vim.fn.match(rejected, pattern) }]],
            replaced and "応答専用" or "東京", replaced and "東京" or "応答専用", events[3][2]),
            "confirmed expression follows response semantics")
        end)
      end
    end
  end
end

function tests.search_repeats_use_native_state()
  for _, direction in ipairs({ "/", "?" }) do
    for _, keys_after in ipairs({ "n", "N", "/<CR>", "?<CR>" }) do
      local lines = { "東京", "中間", "東京", "開始", "東京", "中間", "東京" }
      local initial = { direction == "/" and 5 or 3, 0 }
      local pattern, actual
      with_editor(function(exec)
        enable(exec)
        local found = result(exec, direction .. "toukyou<CR>", lines, 4)
        eq(initial, found.cursor, "initial Migemo search")
        pattern = found.pattern
        actual = keys(exec, keys_after)
      end)
      with_editor(function(exec)
        eq(initial, result(exec, direction .. pattern .. "<CR>", lines, 4).cursor, "standard seed search")
        eq(keys(exec, keys_after), actual, direction .. " then " .. keys_after .. ": search after Converted")
      end)
    end
  end
end

function tests.word_search_stays_native()
  for _, input in ipairs({ "*", "#" }) do
    compare(input, { "word", "word", "word" }, 2)
  end
end

local function check_failure(scenario)
  local lines = { "toukyou", "東京", "開始", "東京", "toukyou" }
  for _, direction in ipairs({ "/", "?" }) do
    local standard
    with_editor(function(exec)
      standard = result(exec, direction .. "toukyou<CR>", lines, 3)
    end)
    with_editor(function(exec)
      enable(exec, scenario)
      local actual = result(exec, direction .. "toukyou<CR>", lines, 3)
      assert(exec([[return vim.wait(3000, function() return #test_notices > 0 end)]]),
        scenario .. ": no failure notification")
      actual.notices = {}
      eq(standard, actual, scenario .. ": Original confirmed by standard search")
    end)
  end
end

function tests.failure_preserves_standard_abbreviation()
  for _, scenario in ipairs({ "missing-binary", "missing-dictionary", "rpc-error" }) do
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec, scenario)
        end
        exec([[vim.cmd("cabbrev toukyou 通常")]])
        buffer(exec, { "開始", "通常", "toukyou", "東京" }, 1)
        eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), scenario)
        eq("通常", exec([[return vim.fn.getreg("/")]]), "expanded original")
        if enabled then
          assert(exec([[return vim.wait(3000, function() return #test_notices > 0 end)]]), scenario)
          eq({ { "request", "toukyou", "toukyou" }, { "confirm", "通常" } },
            exec([[return test_requests]]), "failed request then standard confirmation")
        end
      end)
    end
  end
end

function tests.start_failure_confirms_original()
  check_failure("missing-binary")
end

function tests.dictionary_failure_confirms_original()
  check_failure("missing-dictionary")
end

function tests.rpc_failure_confirms_original()
  check_failure("rpc-error")
end

function tests.search_preserves_leading_and_trailing_case_modifiers_in_both_directions()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec)
      enable(exec)
      local lines = { "toukyou", "東京", "開始", "東京", "toukyou" }
      local leading = result(exec, direction .. [[\ctoukyou<CR>]], lines, 3)
      eq({ direction == "/" and 4 or 2, 0 }, leading.cursor, "leading modifier selects the Japanese match")
      assert(leading.confirmed and leading.confirmed ~= [[\ctoukyou]], "expected a converted expression")
      eq({ leading.confirmed, leading.confirmed, "" },
        { leading.history, leading.pattern, leading.error }, "converted search state")
      local trailing = result(exec, direction .. [[toukyou\c<CR>]], lines, 3)
      eq({ direction == "/" and 5 or 1, 0 }, trailing.cursor, "trailing modifier selects the literal match")
      eq({ [[toukyou\c]], [[toukyou\c]], [[toukyou\c]], "" },
        { trailing.confirmed, trailing.history, trailing.pattern, trailing.error }, "unconverted search state")
      eq({}, trailing.notices, "neither search reports an error")
    end)
  end
end

local function send_jump_keys(channel, input)
  eq(#input, vim.rpcrequest(channel, "nvim_input", input), "queued input " .. input)
end

local function jump_position(exec)
  return exec([[return { vim.api.nvim_get_current_win(), vim.api.nvim_win_get_cursor(0) }]])
end

local function jump_screen_row(exec, win, row)
  return exec([[
    local win, row = ...
    local pos = vim.fn.screenpos(win, row, 1)
    assert(pos.row > 0, "fixture line is not on screen")
    local text, attrs = {}, {}
    local last = math.min(vim.o.columns, vim.fn.win_screenpos(win)[2] + vim.api.nvim_win_get_width(win) - 1)
    for col = pos.col, last do
      text[#text + 1] = vim.fn.screenstring(pos.row, col)
      attrs[#attrs + 1] = vim.fn.screenattr(pos.row, col)
    end
    return { table.concat(text), attrs }
  ]], win, row)
end

local function jump_cell(exec, win, row, col)
  return exec([[
    local pos = vim.fn.screenpos(...)
    return { vim.fn.screenstring(pos.row, pos.col), vim.fn.screenattr(pos.row, pos.col) }
  ]], win, row, col)
end

local function wait_jump_display(check, label)
  assert(vim.wait(1500, check), label)
end

local function jump_label(exec, win, row, label)
  return jump_screen_row(exec, win, row)[1]:find(label, 1, true) ~= nil
end

local function start_jump(exec, channel, entry, mode, prefix)
  if type(entry) == "string" then
    local command = entry:match("^%S+")
    eq(2, exec([[return vim.fn.exists(":" .. (...))]], command), command .. " is registered")
  else
    eq("function", exec([[return type(require("goda_migemo").jump)]]), "public Lua jump")
  end
  exec([[
    local entry, mode = ...
    _G.test_jump_outcome = nil
    vim.keymap.set(mode, "<F6>", function()
      local ok, err = pcall(function()
        if type(entry) == "string" then
          vim.cmd(entry)
        else
          require("goda_migemo").jump(entry)
        end
      end)
      _G.test_jump_outcome = { ok, ok and "" or tostring(err) }
    end)
    vim.cmd.redraw()
  ]], entry, mode or "n")
  send_jump_keys(channel, (prefix or "") .. "<F6>")
  return function(input)
    send_jump_keys(channel, input)
    local outcome
    wait_jump_display(function()
      outcome = exec([[return test_jump_outcome]])
      return outcome ~= nil and outcome ~= vim.NIL
    end, "jump did not finish after " .. input)
    eq({ true, "" }, outcome, "jump completion")
  end
end

local function wait_label(exec, win, row, label)
  if not vim.wait(1500, function() return jump_label(exec, win, row, label) end) then
    error(("label %s did not appear on line %d; rendered %q; notices %s; outcome %s"):format(
      label, row, jump_screen_row(exec, win, row)[1], vim.inspect(exec([[return test_notices]])),
      vim.inspect(exec([[return test_jump_outcome]]))))
  end
end

function tests.jump_commands_and_lua_options_use_initial_input()
  with_editor(function(exec, channel)
    exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
    enable(exec)
    buffer(exec, { "toukyou", "前東京後" }, 1)
    exec([[vim.fn.setreg("z", "toukyou")]])
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump")
    wait_jump_display(function() return command_line_display(exec) ~= "" end, "empty jump did not open")
    assert(not command_line_display(exec):find("toukyou", 1, true), "no argument should start with empty input")
    send_jump_keys(channel, "toukyou")
    wait_label(exec, win, 2, "J")
    finish("<Esc>")
    for _, entry in ipairs({
      "GodaMigemoJump toukyou", "GodaMigemoJumpReg z", "GodaMigemoJumpExpand <cword>",
      "GodaMigemoJumpRepeat", { input = "toukyou" }, { input = { reg = "z" } },
      { input = { expand = "<cword>" } }, { do_repeat = true },
    }) do
      finish = start_jump(exec, channel, entry)
      wait_label(exec, win, 2, "J")
      assert(command_line_display(exec):find("toukyou", 1, true), "prompt did not show the original input")
      finish("<Esc>")
    end
  end)
end

function tests.jump_repeat_reconverts_search_register_input_against_the_new_buffer()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "あん", "中間" }, 1)
    exec([[vim.fn.histadd("search", "previous"); vim.fn.setreg("/", "an")]])
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJumpReg /")
    wait_label(exec, win, 2, "J")
    finish("J")
    eq({ win, { 2, 0 } }, jump_position(exec), "register input selected the first match")
    buffer(exec, { "開始", "中間", "前あん後" }, 1)
    finish = start_jump(exec, channel, "GodaMigemoJumpRepeat")
    wait_label(exec, win, 3, "J")
    assert(command_line_display(exec):find("an", 1, true), "repeat did not show the raw input")
    finish("<CR>")
    eq({ win, { 3, 3 } }, jump_position(exec), "repeat selected a position in the updated buffer")
    local events = exec([[return test_requests]])
    eq({ "request", "response", "request", "response" },
      vim.tbl_map(function(event) return event[1] end, events), "repeat converted again")
    eq({ "an", "an" }, { events[1][3], events[3][3] }, "repeat requested the same raw input")
    assert(events[2][3] ~= "an", "fixture must generate an expression different from the raw input")
    eq({ "previous", "an" }, exec([[return { vim.fn.histget("search", -1), vim.fn.getreg("/") }]]),
      "jump from the search register does not change either search value")
  end)
end

function tests.jump_leading_modifiers_select_japanese_match_at_byte_start()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前東京後" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = [[\C\Vtoukyou]], debug = false })
    wait_label(exec, win, 2, "J")
    finish("<CR>")
    eq({ win, { 2, 3 } }, jump_position(exec), "default best key moves to the match's first byte")
  end)
end

function tests.jump_debug_output_is_opt_in()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "東京" }, 1)
    local win = jump_position(exec)[1]
    local function rendered(opts)
      opts.input = "toukyou"
      local finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "J")
      local row = jump_screen_row(exec, win, 2)
      finish("<Esc>")
      return row
    end
    local default = rendered({})
    eq(default, rendered({ debug = false }), "debug is disabled by default")
    assert(not vim.deep_equal(default, rendered({ debug = true })), "debug output was not enabled")
  end)
end

function tests.jump_excluded_modifiers_use_the_entire_input_for_fuzzy()
  for _, input in ipairs({ [[toukyou\c]], [[\v\mtoukyou]], [[\c\Ctoukyou]], "toukyou\\" }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京", "toukyou", "前" .. input }, 1)
      local origin = jump_position(exec)
      local japanese = jump_screen_row(exec, origin[1], 2)
      local stripped = jump_screen_row(exec, origin[1], 3)
      local finish = start_jump(exec, channel, { input = input })
      wait_label(exec, origin[1], 4, "J")
      eq(japanese, jump_screen_row(exec, origin[1], 2), "excluded input did not decorate the Japanese match")
      eq(stripped, jump_screen_row(exec, origin[1], 3), "excluded input did not match without its modifiers")
      eq({}, exec([[return test_requests]]), "excluded input did not request conversion")
      eq({}, exec([[return test_notices]]), "excluded input did not notify")
      finish("J")
      eq({ origin[1], { 4, 3 } }, jump_position(exec), "selected the entire unconverted input")
    end)
  end
end

function tests.jump_does_not_join_regex_matches_across_lines()
  with_editor(function(exec, channel)
    enable(exec)
    exec([=[
      local request = vim.fn["goda#request"]
      vim.fn["goda#request"] = function(plugin, method, ...)
        local response = request(plugin, method, ...)
        if method == "query" then
          return [[\%(東京\|東\n京\)]]
        end
        return response
      end
    ]=])
    buffer(exec, { "開始", "前東", "京後", "前東京後" }, 1)
    eq({ 2, 4 }, exec([[return vim.fn.searchpos("東\\n京", "nW")]]), "fixture contains a whole-buffer match")
    local origin = jump_position(exec)
    local before_left = jump_screen_row(exec, origin[1], 2)
    local before_right = jump_screen_row(exec, origin[1], 3)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, origin[1], 4, "J")
    eq(before_left, jump_screen_row(exec, origin[1], 2), "no candidate at the end of the first line")
    eq(before_right, jump_screen_row(exec, origin[1], 3), "no candidate at the start of the second line")
    finish("J")
    eq({ origin[1], { 4, 3 } }, jump_position(exec), "same-line match was selectable")
  end)
end

local function search_state(exec)
  return exec([[
    local entries = {}
    for i = 1, vim.fn.histnr("search") do
      entries[i] = vim.fn.histget("search", i)
    end
    return { entries, vim.fn.getreg("/") }
  ]])
end

function tests.jump_edit_replaces_display_and_selection_in_the_same_session()
  for _, restore in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京", "", "toukyou." }, 1)
      exec([[vim.fn.histadd("search", "older"); vim.fn.histadd("search", "newer"); vim.fn.setreg("/", "saved")]])
      local original_search = search_state(exec)
      local origin = jump_position(exec)
      local win = origin[1]
      local japanese = jump_screen_row(exec, win, 2)
      local roman = jump_screen_row(exec, win, 4)
      local kyou = jump_cell(exec, win, 2, 4)
      local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
      wait_label(exec, win, 2, "J")
      local match = jump_cell(exec, win, 2, 4)
      eq("京", match[1], "Migemo match cell not covered by the label")
      assert(kyou[2] ~= match[2], "Migemo match was not highlighted")
      eq(origin, jump_position(exec), "origin during Migemo editing")
      eq(original_search, search_state(exec), "search state during Migemo editing")

      send_jump_keys(channel, ".")
      wait_label(exec, win, 4, "J")
      eq(japanese, jump_screen_row(exec, win, 2), "obsolete Migemo label and highlighting were removed")
      eq(origin, jump_position(exec), "origin during fuzzy editing")
      eq(original_search, search_state(exec), "search state during fuzzy editing")

      if restore then
        send_jump_keys(channel, "<BS>")
        wait_label(exec, win, 2, "J")
        send_jump_keys(channel, "<C-u>")
        wait_jump_display(function()
          return vim.deep_equal(japanese, jump_screen_row(exec, win, 2))
            and vim.deep_equal(roman, jump_screen_row(exec, win, 4))
            and not command_line_display(exec):find("toukyou", 1, true)
        end, "clear did not remove the input and both candidate displays")
        send_jump_keys(channel, "toukyou")
        wait_label(exec, win, 2, "J")
        finish("<Esc>")
        eq(origin, jump_position(exec), "origin after Escape")
      else
        finish("J")
        eq({ win, { 4, 0 } }, jump_position(exec), "J selected the newly displayed fuzzy candidate")
      end
      eq(japanese, jump_screen_row(exec, win, 2), "Japanese line restored at termination")
      eq(roman, jump_screen_row(exec, win, 4), "Roman line restored at termination")
      eq("", command_line_display(exec), "prompt cleared at termination")
      eq(original_search, search_state(exec), "terminal search state")
      if not restore then
        exec([[vim.api.nvim_win_set_cursor(0, {1, 0})]])
        finish = start_jump(exec, channel, "GodaMigemoJumpRepeat")
        wait_label(exec, win, 4, "J")
        assert(command_line_display(exec):find("toukyou.", 1, true), "repeat did not restore the edited input")
        eq(japanese, jump_screen_row(exec, win, 2), "repeat did not restore the obsolete Migemo candidate")
        finish("J")
        eq({ win, { 4, 0 } }, jump_position(exec), "repeat selected the fuzzy candidate")
      end
    end)
  end
end

function tests.jump_scores_multibyte_gaps_before_selecting_the_best()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { "f・b", 2 }, { "f_b", 1 } }) do
      buffer(exec, { case[1], "foo_bar", "", "", "origin" }, 5)
      local finish = start_jump(exec, channel, "GodaMigemoJump fb")
      wait_label(exec, win, case[2], "J")
      finish("<CR>")
      eq({ win, { case[2], 0 } }, jump_position(exec), "best candidate after proximity adjustment")
    end
  end)
end

function tests.jump_respects_window_local_folds()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", "", case[2], "", "" }, 1)
      local origin = jump_position(exec)
      local other = exec([[
        vim.cmd("split")
        local other = vim.api.nvim_get_current_win()
        vim.cmd("2,4fold")
        vim.cmd("2foldopen")
        vim.api.nvim_set_current_win(...)
        vim.cmd("2,4fold")
        return other
      ]], origin[1])
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, other, 3, "J")
      finish("J")
      eq({ other, { 3, 0 } }, jump_position(exec), "only the open window offers a folded match")
      exec([[
        vim.cmd("2foldclose")
        vim.api.nvim_set_current_win(...)
      ]], origin[1])
      finish = start_jump(exec, channel, { input = case[1] })
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with closed folds did not start")
      send_jump_keys(channel, "<CR>.")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. ".", 1, true) end,
        "Enter selected a folded match")
      finish("<Esc>")
      eq(origin, jump_position(exec), "closed folds exclude their interior")
      exec([[vim.cmd("2foldopen")]])
      finish = start_jump(exec, channel, { input = case[1], multi_window = false })
      wait_label(exec, origin[1], 3, "J")
      finish("J")
      eq({ origin[1], { 3, 0 } }, jump_position(exec), "opening the fold restores the match")
    end)
  end
end

function tests.jump_includes_partially_displayed_wrapped_lines()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", "", "", case[2] .. ("z"):rep(240), "" }, 1)
      local win = exec([[
        vim.o.display = "lastline"
        vim.cmd("split")
        vim.wo.wrap = true
        vim.api.nvim_win_set_height(0, 3)
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], multi_window = false }
      local finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with offscreen line did not start")
      eq(0, exec([[return vim.fn.screenpos(0, 4, 1).row]]), "wrapped line is completely offscreen")
      send_jump_keys(channel, "<CR>.")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. ".", 1, true) end,
        "Enter selected a wholly offscreen line")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "offscreen line was not selected")
      exec([[vim.api.nvim_win_set_height(0, 4); vim.cmd.redraw({bang = true})]])
      eq(3, exec([[return vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].botline]]),
        "wrapped line is not fully displayed")
      eq(vim.fn.strcharpart(case[2], 0, 1), jump_cell(exec, win, 4, 1)[1], "partially visible match")
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "J")
      finish("J")
      eq({ win, { 4, 0 } }, jump_position(exec), "partially visible line selected")
    end)
  end
end

function tests.jump_labels_only_displayable_candidates()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      local prefix = (" "):rep(30)
      buffer(exec, { "origin", prefix .. case[2], "", case[2] }, 1)
      local win = exec([[
        vim.cmd("vsplit")
        vim.wo.wrap = false
        vim.api.nvim_win_set_width(0, 40)
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], accept_keys = "XY", multi_window = false }
      local finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "X")
      wait_label(exec, win, 4, "Y")
      finish("X")
      eq({ win, { 2, #prefix } }, jump_position(exec), "visible first label selected")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.cmd("normal! 0")
        vim.api.nvim_win_set_width(0, 20)
      ]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      assert(not jump_label(exec, win, 4, "Y"), "second label must not be displayed")
      send_jump_keys(channel, "Y")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "Y", 1, true) end,
        "undisplayed label key did not edit the input")
      eq({ win, { 1, 0 } }, jump_position(exec), "undisplayed label did not select")
      finish("<Esc>")
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      finish("X")
      eq({ win, { 4, 0 } }, jump_position(exec), "first label goes to the next visible candidate")
      exec([[vim.api.nvim_win_set_cursor(0, {1, 0})]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      finish("<CR>")
      eq({ win, { 2, #prefix } }, jump_position(exec), "Enter still selects the highest ranked candidate")
      buffer(exec, { "origin", prefix .. case[2] }, 1)
      exec([[vim.cmd("normal! 0")]])
      finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with an offscreen match did not start")
      send_jump_keys(channel, "X")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
        "first label was assigned to an offscreen match")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "offscreen label did not select")
      local other = exec([[
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if win ~= vim.api.nvim_get_current_win() then
            vim.wo[win].wrap = false
            return win
          end
        end
      ]])
      opts.multi_window = true
      finish = start_jump(exec, channel, opts)
      wait_label(exec, other, 2, "X")
      assert(not jump_label(exec, other, 2, "Y"), "the same position has only one label")
      finish("X")
      eq({ other, { 2, #prefix } }, jump_position(exec), "label selects the window where it is visible")
    end)
  end
end

function tests.jump_labels_respect_closed_fold_display()
  for _, case in ipairs({ { "fb", "fb" }, { "toukyou", "東京" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", (" "):rep(30) .. case[2], "", "" }, 1)
      local other = jump_position(exec)[1]
      local win = exec([[
        vim.cmd("vsplit")
        vim.wo.wrap = false
        vim.api.nvim_win_set_width(0, 20)
        vim.cmd("2,4fold")
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], accept_keys = "XY", multi_window = false }
      for _, command in ipairs({ "2foldopen", "2foldclose" }) do
        exec([[vim.cmd(...)]], command)
        local finish = start_jump(exec, channel, opts)
        wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
          "jump did not start")
        assert(not jump_label(exec, win, 2, "X"), "no label for hidden text")
        send_jump_keys(channel, "X")
        wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
          "hidden label key did not edit")
        finish("<Esc>")
        eq({ win, { 1, 0 } }, jump_position(exec), "hidden label did not move")
      end
      exec([[vim.api.nvim_win_set_width(0, 40)]])
      local finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end, "jump did not start")
      assert(not jump_label(exec, win, 2, "X"), "fold summary does not expose the match")
      finish("<CR>")
      eq({ win, { 2, 30 } }, jump_position(exec), "best key still selects the folded match")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.wo.foldtext = ""
      ]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, 30 } }, jump_position(exec), "empty foldtext displays the original match")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.api.nvim_win_set_width(0, 20)
      ]])
      opts.multi_window = true
      finish = start_jump(exec, channel, opts)
      wait_label(exec, other, 2, "X")
      assert(not jump_label(exec, win, 2, "X"), "only the visible window has a label")
      finish("X")
      eq({ other, { 2, 30 } }, jump_position(exec), "label selects the visible window")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.cmd("2,4fold")
        vim.api.nvim_set_current_win(...)
      ]], win)
      finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end, "jump did not start")
      assert(not jump_label(exec, win, 2, "X") and not jump_label(exec, other, 2, "X"),
        "neither window displays the match")
      send_jump_keys(channel, "X")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
        "invisible alternatives must not register a label")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "no hidden alternative selected")
    end)
  end
end

function tests.jump_keeps_near_zero_fuzzy_hit_in_another_window()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "origin", "" }, 1)
    local origin = jump_position(exec)
    local other = exec([[
      vim.cmd("belowright new")
      local win = vim.api.nvim_get_current_win()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "", "f東京01bar" })
      vim.api.nvim_set_current_win(...)
      return win
    ]], origin[1])
    local finish = start_jump(exec, channel, { input = "fb", accept_keys = "XY" })
    wait_label(exec, other, 2, "X")
    finish("X")
    eq({ other, { 2, 0 } }, jump_position(exec), "positive score survived filtering")
    exec([[
      vim.api.nvim_buf_set_lines(0, 1, 2, false, { "f東京012bar" })
      vim.api.nvim_set_current_win(...)
    ]], origin[1])
    finish = start_jump(exec, channel, { input = "fb", accept_keys = "XY" })
    wait_jump_display(function() return command_line_display(exec):find("fb", 1, true) end, "jump did not start")
    send_jump_keys(channel, "X")
    wait_jump_display(function() return command_line_display(exec):find("fbX", 1, true) end, "negative score survived")
    finish("<Esc>")
    eq(origin, jump_position(exec), "excluded candidate did not move")
  end)
end

function tests.jump_selects_nonconsecutive_japanese_fuzzy_match()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { "関東から京都", 3 }, { "東から京都", 0 } }) do
      buffer(exec, { "開始", case[1] }, 1)
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, case[2] } }, jump_position(exec), "jump reached the first matched character")
    end
  end)
end

function tests.jump_restores_japanese_fuzzy_match_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({
      { "東/JR東京", 0 },
      { "西/JR東京", 6 },
      { "東JR東京", 0 },
      { "西JR東京", 5 },
    }) do
      buffer(exec, { "開始", case[1] }, 1)
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, case[2] } }, jump_position(exec), case[1] .. " label destination")
    end
  end)
end

function tests.jump_restores_japanese_fuzzy_start_after_earlier_match()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "f東123_ff東x" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = "f東x", accept_keys = "XY" })
    wait_label(exec, win, 2, "X")
    finish("X")
    eq({ win, { 2, 9 } }, jump_position(exec), "label destination after earlier match")
  end)
end

function tests.jump_ranks_restored_japanese_fuzzy_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { 0, 2 }, { 3, 1 } }) do
      buffer(exec, { "東JR東京", "東京" }, 1)
      exec("vim.api.nvim_win_set_cursor(0, { 1, ... })", case[1])
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, case[1] == 0 and "X" or "Y")
      finish("<CR>")
      eq({ win, { case[2], 0 } }, jump_position(exec), "best destination from column " .. case[1])
    end
  end)
end

function tests.jump_preserves_fuzzy_line_end_ranking_and_match_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({
      { "東", { "開始", "JR東日本", "JR東" }, 2 },
      { "fb", { "開始", "ffb" }, 0 },
    }) do
      buffer(exec, case[2], 1)
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, win, 2, "J")
      finish("<CR>")
      eq({ win, { 2, case[3] } }, jump_position(exec), "reference fuzzy destination")
    end
  end)
end

function tests.jump_respects_cmdheight_configuration()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "origin", "fb" }, 1)
    exec([[
      local getcharstr = vim.fn.getcharstr
      _G.test_jump_reads = 0
      vim.fn.getcharstr = function(...)
        test_jump_reads = test_jump_reads + 1
        return getcharstr(...)
      end
    ]])
    local win = jump_position(exec)[1]
    for index, case in ipairs({
      { 0, false, 0, "<Esc>" }, { 0, true, 1, "J" }, { 0, nil, 1, "<Esc>" }, { 2, nil, 2, "J" },
    }) do
      exec([[
        vim.o.cmdheight = ...
        vim.api.nvim_win_set_cursor(0, {1, 0})
      ]], case[1])
      local finish = start_jump(exec, channel, { input = "fb", increase_cmd_height_if_zero = case[2] })
      wait_jump_display(function() return exec([[return test_jump_reads]]) == index end, "not waiting for input")
      eq(case[3], exec([[return vim.o.cmdheight]]), "command height during input")
      finish(case[4])
      eq(case[1], exec([[return vim.o.cmdheight]]), "command height after input")
      eq({ win, { case[4] == "J" and 2 or 1, 0 } }, jump_position(exec), "jump or cancel")
    end
  end)
end

function tests.jump_edits_utf8_and_continues_without_candidates()
  with_editor(function(exec, channel)
    enable(exec)
    exec([[
      local getcharstr = vim.fn.getcharstr
      _G.test_jump_reads = 0
      vim.fn.getcharstr = function(...)
        test_jump_reads = test_jump_reads + 1
        return getcharstr(...)
      end
    ]])
    buffer(exec, { "開始", "前東京後" }, 1)
    local origin = jump_position(exec)
    local before = jump_screen_row(exec, origin[1], 2)
    local finish = start_jump(exec, channel, { input = "な" })
    local function prompt_has(input)
      wait_jump_display(function()
        return command_line_display(exec):find(input, 1, true) ~= nil
      end, "prompt did not show " .. input)
    end
    prompt_has("な")
    eq(before, jump_screen_row(exec, origin[1], 2), "no candidate for unrelated input")
    eq(origin, jump_position(exec), "origin without candidates")
    send_jump_keys(channel, "<C-h>")
    wait_jump_display(function() return not command_line_display(exec):find("な", 1, true) end, "input did not clear")
    send_jump_keys(channel, "<BS>東")
    prompt_has("東")
    wait_label(exec, origin[1], 2, "J")
    send_jump_keys(channel, "京")
    prompt_has("東京")
    local reads = exec([[return test_jump_reads]])
    local prompt = command_line_display(exec)
    local candidate = jump_screen_row(exec, origin[1], 2)
    eq(origin, jump_position(exec), "origin before unassigned control key")
    assert(candidate[1]:find("J", 1, true), "candidate before unassigned control key")
    send_jump_keys(channel, "<C-b>")
    wait_jump_display(function()
      return exec([[return test_jump_reads]]) > reads
    end, "jump did not return to input waiting after <C-b>")
    eq(prompt, command_line_display(exec), "input unchanged after <C-b>")
    eq(candidate, jump_screen_row(exec, origin[1], 2), "candidate label and highlight unchanged after <C-b>")
    eq(origin, jump_position(exec), "window and cursor unchanged after <C-b>")
    send_jump_keys(channel, "<C-h>")
    wait_jump_display(function()
      local display = command_line_display(exec)
      return display:find("東", 1, true) and not display:find("京", 1, true)
    end, "Ctrl-H did not remove the last UTF-8 character")
    send_jump_keys(channel, "京")
    prompt_has("東京")
    send_jump_keys(channel, "<BS>")
    wait_jump_display(function()
      local display = command_line_display(exec)
      return display:find("東", 1, true) and not display:find("京", 1, true)
    end, "Backspace did not remove the last UTF-8 character")
    finish("J")
    eq({ origin[1], { 2, 3 } }, jump_position(exec), "fuzzy UTF-8 byte boundary")
  end)
end

function tests.jump_dictionary_failure_notifies_and_selects_using_raw_input()
  with_editor(function(exec, channel)
    enable(exec, "missing-dictionary")
    exec([[
      vim.notify = function(message, severity)
        table.insert(test_notices, { tostring(message), severity })
      end
      vim.fn.histadd("search", "previous")
      vim.fn.setreg("/", "saved")
    ]])
    buffer(exec, { "開始", "東京", "toukyou", [[前\ctoukyou]] }, 1)
    local origin = jump_position(exec)
    local original_search = search_state(exec)
    local japanese = jump_screen_row(exec, origin[1], 2)
    local finish = start_jump(exec, channel, { input = [[\ctoukyou]] })
    wait_label(exec, origin[1], 4, "J")
    wait_jump_display(function() return #exec([[return test_notices]]) > 0 end, "no conversion error notification")
    local notices = exec([[return test_notices]])
    eq(1, #notices, "one conversion error notification")
    assert(vim.startswith(notices[1][1], "goda-migemo: "), "wrong notification prefix")
    eq(vim.log.levels.ERROR, notices[1][2], "notification severity")
    eq(japanese, jump_screen_row(exec, origin[1], 2), "failed conversion did not mark Japanese text")
    eq(origin, jump_position(exec), "origin after failed conversion, before selection")
    eq(original_search, search_state(exec), "search state after conversion failure")
    finish("<CR>")
    eq({ origin[1], { 4, 3 } }, jump_position(exec), "selection uses the raw query including its prefix")
    eq(original_search, search_state(exec), "search state after fallback selection")
  end)
end

function tests.jump_rejects_an_invalid_vim_expression_and_continues()
  with_editor(function(exec, channel)
    enable(exec)
    exec([=[
      local request = vim.fn["goda#request"]
      vim.fn["goda#request"] = function(plugin, method, ...)
        local response = request(plugin, method, ...)
        return method == "query" and [[\(]] or response
      end
      vim.notify = function(message, severity)
        table.insert(test_notices, { tostring(message), severity })
      end
    ]=])
    buffer(exec, { "開始", "東京", "toukyou" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 3, "J")
    wait_jump_display(function() return #exec([[return test_notices]]) == 1 end, "missing invalid expression notice")
    local notice = exec("return test_notices[1]")
    assert(vim.startswith(notice[1], "goda-migemo: "), "wrong notification prefix")
    eq(vim.log.levels.ERROR, notice[2], "notification severity")
    finish("J")
    eq({ win, { 3, 0 } }, jump_position(exec), "invalid expression did not interrupt fuzzy selection")
  end)
end

function tests.jump_custom_labels_follow_rank_and_deduplicate_window_hits()
  for _, duplicate in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京   東京" }, 1)
      local win = jump_position(exec)[1]
      if duplicate then
        exec([[vim.cmd.vsplit(); vim.api.nvim_set_current_win(...)]], win)
      end
      local finish = start_jump(exec, channel, { input = "toukyou", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      local rendered = jump_screen_row(exec, win, 2)[1]
      local x, y = rendered:find("X", 1, true), rendered:find("Y", 1, true)
      assert(x and y and x < y, "X and Y were not displayed in rank order on the two matches")
      finish("Y")
      eq({ win, { 2, 9 } }, jump_position(exec), "Y selects the distinct second match")
    end)
  end
end

function tests.jump_fuzzy_uses_reference_rank_and_rejects_reversed_subsequence()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "fb", "foo_bar", "foobar", "barfoo", "開始" }, 5)
    local win = jump_position(exec)[1]
    local below_cutoff = jump_screen_row(exec, win, 3)
    local wrong_order = jump_screen_row(exec, win, 4)
    local before = jump_cell(exec, win, 1, 2)
    local finish = start_jump(exec, channel, { input = "fb", accept_best_key = "<Tab>" })
    wait_label(exec, win, 1, "J")
    wait_label(exec, win, 2, "F")
    local match = jump_cell(exec, win, 1, 2)
    eq("b", match[1], "Fuzzy match cell not covered by the label")
    assert(before[2] ~= match[2], "Fuzzy match was not highlighted")
    eq(below_cutoff, jump_screen_row(exec, win, 3), "reference cutoff excludes foobar")
    eq(wrong_order, jump_screen_row(exec, win, 4), "a reversed subsequence is not a hit")
    finish("<Tab>")
    eq({ win, { 1, 0 } }, jump_position(exec), "custom best key selects fb")
  end)
end

local function split_jump_fixture(exec, text)
  buffer(exec, { "開始", "前" .. text .. "後" }, 1)
  return unpack(exec([[
    local origin = vim.api.nvim_get_current_win()
    vim.cmd("belowright new")
    local other = vim.api.nvim_get_current_win()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", ... })
    vim.api.nvim_set_current_win(origin)
    vim.cmd.redraw()
    return { origin, other }
  ]], text))
end

function tests.jump_restores_both_windows_after_every_termination()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    for _, ending in ipairs({ "F", "<CR>", "<Esc>" }) do
      with_editor(function(exec, channel)
        enable(exec)
        local win, other = split_jump_fixture(exec, case[2])
        buffer(exec, { "開始", case[2] }, 1)
        local left, right = jump_screen_row(exec, win, 2), jump_screen_row(exec, other, 2)
        local origin = jump_position(exec)
        local finish = start_jump(exec, channel, { input = case[1] })
        wait_label(exec, win, 2, "J")
        wait_label(exec, other, 2, "F")
        finish(ending)
        eq(left, jump_screen_row(exec, win, 2), "current window display after " .. ending)
        eq(right, jump_screen_row(exec, other, 2), "other window display after " .. ending)
        eq("", command_line_display(exec), "prompt after " .. ending)
        if ending == "<Esc>" then
          eq(origin, jump_position(exec), "position after cancellation")
        end
      end)
    end
  end
end

function tests.jump_default_search_can_select_the_label_in_another_window()
  with_editor(function(exec, channel)
    enable(exec)
    local win, other = split_jump_fixture(exec, "東京")
    local other_before = jump_screen_row(exec, other, 2)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 2, "J")
    wait_label(exec, other, 2, "F")
    finish("F")
    eq({ other, { 2, 0 } }, jump_position(exec), "selected the displayed label in another window")
    eq(other_before, jump_screen_row(exec, other, 2), "selected window's display was restored")
    assert(not jump_label(exec, win, 2, "J"), "old window kept its label")
  end)
end

function tests.jump_single_window_option_and_operator_pending_exclude_other_windows()
  for _, mode in ipairs({ "n", "o" }) do
    with_editor(function(exec, channel)
      enable(exec)
      local win, other = split_jump_fixture(exec, "東京")
      buffer(exec, { "前東京後" }, 1)
      local other_before = jump_screen_row(exec, other, 2)
      local finish = start_jump(exec, channel, { input = "toukyou", multi_window = mode == "o" },
        mode, mode == "o" and "d" or nil)
      wait_label(exec, win, 1, "J")
      eq(other_before, jump_screen_row(exec, other, 2), "other window is not decorated")
      finish("J")
      if mode == "o" then
        local line = exec([[return vim.api.nvim_get_current_line()]])
        assert(not line:find("前", 1, true) and vim.endswith(line, "京後"), "operator did not consume the motion")
      else
        eq({ win, { 1, 3 } }, jump_position(exec), "local candidate selected")
      end
    end)
  end
end

function tests.jump_visual_mode_preserves_anchor_and_moves_endpoint()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前東京後" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = "toukyou" }, "x", "v")
    wait_label(exec, win, 2, "J")
    finish("J")
    eq({ "v", 1, 1, { 2, 3 } }, exec([[
      return { vim.fn.mode(), vim.fn.line("v"), vim.fn.col("v"), vim.api.nvim_win_get_cursor(0) }
    ]]), "visual anchor and destination")
  end)
end

function tests.jump_searches_only_visible_rows()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      local win = exec([[
        local text = ...
        local lines = {}
        for i = 1, 30 do
          lines[i] = ""
        end
        for _, row in ipairs({ 9, 10, 20, 21 }) do
          lines[row] = text
        end
        vim.cmd("belowright new")
        vim.cmd("wincmd k")
        vim.cmd("resize 11")
        vim.wo.scrolloff = 0
        vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
        vim.fn.winrestview({ lnum = 11, col = 0, topline = 10 })
        vim.cmd.redraw()
        return vim.api.nvim_get_current_win()
      ]], case[2])
      eq({ 10, 20 }, exec([[return { vim.fn.line("w0"), vim.fn.line("w$") }]]), "visible fixture range")
      for _, rows in ipairs({ { 11, 10, 20 }, { 19, 20, 10 } }) do
        exec([[vim.fn.winrestview({ lnum = ..., col = 0, topline = 10 }); vim.cmd.redraw()]], rows[1])
        local finish = start_jump(exec, channel, { input = case[1], multi_window = false })
        wait_label(exec, win, rows[2], "J")
        wait_label(exec, win, rows[3], "F")
        finish("F")
        eq({ win, { rows[3], 0 } }, jump_position(exec), "screen edge remains selectable")
      end
    end)
  end
end

function tests.jump_migemo_orders_other_windows_and_ignores_other_tabs()
  with_editor(function(exec, channel)
    enable(exec)
    local win = exec([[
      vim.cmd.tabnew()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京" })
      vim.cmd.tabnew()
      local win = vim.api.nvim_get_current_win()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", "東京" })
      vim.cmd("belowright new")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京", "東京   東京" })
      vim.cmd("belowright new")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京" })
      vim.api.nvim_set_current_win(win)
      vim.cmd.redraw()
      return win
    ]])
    local windows = exec([[return vim.api.nvim_tabpage_list_wins(0)]])
    eq(win, windows[1], "fixture current window order")
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, windows[1], 2, "J")
    wait_label(exec, windows[2], 1, "F")
    wait_label(exec, windows[2], 2, "K")
    wait_label(exec, windows[2], 2, "D")
    local row = jump_screen_row(exec, windows[2], 2)[1]
    assert(row:find("K", 1, true) < row:find("D", 1, true), "matches in one row are ordered by column")
    wait_label(exec, windows[3], 1, "L")
    send_jump_keys(channel, "S")
    wait_jump_display(function() return command_line_display(exec):find("toukyouS", 1, true) end,
      "a match in another tab consumed a label")
    eq({ win, { 1, 0 } }, jump_position(exec), "no move to another tab")
    finish("<Esc>")
  end)
end

function tests.jump_does_not_select_a_match_in_a_nonfocusable_window()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始" }, 1)
      local origin = jump_position(exec)
      exec([[
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { ... })
        vim.api.nvim_open_win(buf, false, {
          relative = "editor", row = 2, col = 30, width = 20, height = 3, focusable = false,
        })
      ]], case[2])
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump did not open")
      send_jump_keys(channel, "J")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "J", 1, true) end,
        "J should be unassigned when only the nonfocusable window matches")
      eq(origin, jump_position(exec), "a match in a nonfocusable window was not selected")
      finish("<Esc>")
    end)
  end
end

function tests.jump_does_not_draw_in_a_nonfocusable_window_sharing_the_buffer()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      vim.rpcrequest(channel, "nvim_ui_attach", 80, 24, { rgb = true })
      enable(exec)
      buffer(exec, { "開始", case[2] }, 1)
      local win = jump_position(exec)[1]
      local floating = exec([[
        local floating = vim.api.nvim_open_win(0, false, {
          relative = "editor", row = 2, col = 30, width = 20, height = 3, focusable = false,
        })
        vim.cmd.redraw()
        return floating
      ]])
      local before = jump_screen_row(exec, floating, 2)
      assert(before[1]:find(case[2], 1, true), "floating fixture must display the shared match")
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, win, 2, "J")
      eq(before, jump_screen_row(exec, floating, 2), "nonfocusable window got a label or highlight")
      finish("<Esc>")
      vim.rpcrequest(channel, "nvim_ui_detach")
    end)
  end
end

function tests.jump_appends_printable_keys_that_have_termcode_names()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前a <後" }, 1)
    local origin = jump_position(exec)
    local finish = start_jump(exec, channel, { input = "a" })
    send_jump_keys(channel, "<Space><lt>")
    wait_jump_display(function() return command_line_display(exec):find("a <", 1, true) end,
      "printable space or less-than was not appended")
    wait_label(exec, origin[1], 2, "J")
    finish("J")
    eq({ origin[1], { 2, 3 } }, jump_position(exec), "selected the match after appending both keys")
  end)
end

function tests.jump_migemo_places_the_origin_after_other_windows()
  with_editor(function(exec, channel)
    enable(exec)
    local win, other = split_jump_fixture(exec, "東京")
    buffer(exec, { "東京", "前東京後", "東京" }, 1)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 2, "J")
    wait_label(exec, win, 3, "F")
    wait_label(exec, other, 2, "K")
    wait_label(exec, win, 1, "D")
    finish("D")
    eq({ win, { 1, 0 } }, jump_position(exec), "origin can be selected, but only after the other candidates")
  end)
end

function tests.jump_displays_the_full_default_label_sequence()
  with_editor(function(exec, channel)
    enable(exec)
    local matches = "東京   東京   東京   東京   東京"
    buffer(exec, { "開始", matches, matches, matches, matches, matches .. "   東京" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 6, "Z")
    local labels = {}
    for row = 2, 6 do
      labels[#labels + 1] = jump_screen_row(exec, win, row)[1]:gsub("[^A-Z]", "")
    end
    eq("JFKDLSAHGNUVRBYTMICEOXWPQZ", table.concat(labels), "default label order across all candidates")
    finish("<Esc>")
  end)
end

function tests.jump_does_not_install_default_mode_mappings_or_a_pounce_alias()
  with_editor(function(exec)
    exec([[
      _G.test_mode_maps = function()
        return vim.tbl_map(vim.api.nvim_get_keymap, { "n", "x", "o" })
      end
      _G.test_maps_before = test_mode_maps()
    ]])
    enable(exec)
    assert(exec([[return vim.deep_equal(test_maps_before, test_mode_maps())]]),
      "normal, Visual and operator-pending mappings changed")
    eq("function", exec([[return type(require("goda_migemo").jump)]]), "public Lua jump")
    eq({}, exec([[
      local aliases = {}
      for name in pairs(require("goda_migemo")) do
        if name:lower():find("pounce", 1, true) then
          table.insert(aliases, name)
        end
      end
      return aliases
    ]]), "no Lua pounce alias")
  end)
end

local names = arg
if #names == 0 then
  names = vim.tbl_keys(tests)
  table.sort(names)
end
local failed = false
for _, name in ipairs(names) do
  local test = assert(tests[name], "unknown test: " .. name)
  local ok, err = xpcall(test, debug.traceback)
  if ok then
    print("PASS " .. name)
  else
    failed = true
    print("FAIL " .. name .. "\n" .. err)
  end
end
if failed then
  vim.cmd.cquit()
end
