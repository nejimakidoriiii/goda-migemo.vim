local root = vim.fn.getcwd()
local profile = vim.env.MIGEMO_TEST_PROFILE
local tests = {}

local function eq(expected, actual, label)
  assert(vim.deep_equal(expected, actual),
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local function with_editor(run)
  local home = vim.fn.tempname()
  vim.fn.mkdir(home)
  local channel = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" }, {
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

local function enable(exec, scenario)
  exec([[
    local root, profile, scenario = ...
    vim.opt.runtimepath:prepend(root)
    assert(loadfile(profile))(scenario)
    vim.cmd.runtime("plugin/goda_migemo.lua")
  ]], root, assert(profile, "run bash tests/run.sh /absolute/path/to/goda.vim"), scenario or "ready")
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
    with_editor(function(exec)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
      end
      enable(exec)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      for _, enabled in ipairs({ false, true }) do
        local cpo = exec([[vim.opt.cpoptions:remove("l"); if ... then vim.opt.cpoptions:append("l") end
          return vim.o.cpoptions]], enabled)
        for _, direction in ipairs({ "/", "?" }) do
          local input = direction .. "-<CR>"
          local row = direction == "/" and 5 or 1
          eq({ row, 0 }, result(exec, input, { "-", "u", "開始", "0", "-" }, 3).cursor, "ASCII hyphen")
          eq({ row, 0 }, result(exec, input, { "－", "u", "開始", "0", "－" }, 3).cursor, "fullwidth hyphen")
          local absent = result(exec, input, { "0", "u", "開始", "0", "u" }, 3)
          eq({ 3, 0 }, absent.cursor, "non-candidates must not match")
          eq({ -1, -1 }, exec([[local pattern = vim.regex(...)
            return { pattern:match_str("0") or -1, pattern:match_str("u") or -1 }]], absent.pattern),
            "expression must not match non-candidates")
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
    local found = result(exec, [[/\ctoukyou<CR>]], { "開始", "東京" })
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

local function preview(exec, channel, incsearch)
  exec([[vim.o.incsearch = ...]], incsearch)
  buffer(exec, { "開始", "東京", "toukyou", "応答専用" }, 1)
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
  input("/touXkyou")
  local initial = snapshot("touXkyou", 1)
  input("<Home><Right><Right><Right><Del>")
  local edited = snapshot("toukyou", incsearch and 3 or 1)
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
      local observed, finish = preview(exec, channel, incsearch)
      eq({ { "touXkyou", "/", 1, incsearch }, { "toukyou", "/", incsearch and 3 or 1, incsearch } },
        observed, "standard preview before Enter")
      eq({ 3, 0 }, finish(), "normal confirmation")
    end)
  end
end

function tests.edited_search_line_changes_only_on_enter()
  for _, incsearch in ipairs({ true, false }) do
    local standard
    with_editor(function(exec, channel)
      local finish
      standard, finish = preview(exec, channel, incsearch)
      finish()
    end)
    for _, scenario in ipairs({ "ready", "response-candidate" }) do
      with_editor(function(exec, channel)
        enable(exec, scenario)
        local observed, finish = preview(exec, channel, incsearch)
        eq(standard, observed, "standard preview before Enter")
        eq({}, exec([[return test_requests]]), "no request during editing")
        local replaced = scenario == "response-candidate"
        eq({ replaced and 4 or 2, 0 }, finish(), "search follows RPC response")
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
  local lines = { "開始", "東京", "toukyou" }
  local standard
  with_editor(function(exec)
    standard = result(exec, "/toukyou<CR>", lines)
  end)
  with_editor(function(exec)
    enable(exec, scenario)
    local actual = result(exec, "/toukyou<CR>", lines)
    assert(exec([[return vim.wait(3000, function() return #test_notices > 0 end)]]),
      scenario .. ": no failure notification")
    actual.notices = {}
    eq(standard, actual, scenario .. ": Original confirmed by standard search")
  end)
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
