local scenario = ...
vim.opt.runtimepath:prepend(assert(vim.env.GODA_TEST_RUNTIME))
vim.g.goda_migemo_bin = assert(vim.env.GODA_TEST_BIN)
vim.env.GODA_MIGEMO_DICT = assert(vim.env.GODA_TEST_DICT)
if scenario == "missing-binary" then
  vim.g.goda_migemo_bin = vim.g.goda_migemo_bin .. ".missing"
elseif scenario == "missing-dictionary" then
  vim.env.GODA_MIGEMO_DICT = vim.env.GODA_MIGEMO_DICT .. ".missing"
elseif scenario == "default-binary" then
  vim.g.goda_migemo_bin = nil
  vim.env.XDG_DATA_HOME = assert(vim.env.GODA_TEST_DATA)
end

_G.test_requests = {}
local request = vim.fn["goda#request"]
vim.fn["goda#request"] = function(plugin, method, ...)
  if method ~= "query" then
    return request(plugin, method, ...)
  end
  local word = ...
  table.insert(test_requests, { "request", vim.fn.getcmdline(), word })
  local argument = scenario == "rpc-error" and 42 or word
  local response = request(plugin, method, argument)
  if scenario == "response-candidate" then
    response = [[\%(応答専用\)]]
  end
  table.insert(test_requests, { "response", vim.fn.getcmdline(), response })
  return response
end
