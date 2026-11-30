local M = {}

function M.parse(input)
  local n = tonumber(input)
  return n
end

function M.check(n)
  if n == nil then
    return false
  end
  return n > 0
end

function M.run(input)
  local n = M.parse(input)
  if not M.check(n) then
    return "invalid"
  end
  return "ok " .. n
end

return M
