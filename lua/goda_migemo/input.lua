local word_pattern = vim.regex([[\m\c^\(\(\(\([bdfghjklmnpstrzwx]\)\4\=\)\=y\=\([ei]\|[aou]h\=\)\)\|\%(ss\=\|dd\=\)\=h[aiuo]\|cc\=h[aio]\|tt\=su\|n\|-\)\+$]])

return function(line)
  local magic, case
  while line:sub(1, 1) == "\\" do
    local modifier = line:sub(2, 2)
    if not magic and modifier:match("^[vmMV]$") then
      magic = true
    elseif not case and modifier:match("^[cC]$") then
      case = "\\" .. modifier
    else
      return
    end
    line = line:sub(3)
  end
  if word_pattern:match_str(line) ~= nil then
    return line, case
  end
end
