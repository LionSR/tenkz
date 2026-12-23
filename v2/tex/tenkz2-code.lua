-- tenkz2, codes: faces are checks, tensors at their corners are qubits.
-- The types are declared in tenkz2-code.tex.
local W = require_tenkz 'world'
local N = require_tenkz 'net'
W.word('checks')
local Q = {}

-- A check keeps only the corners at which there is a qubit, so it ends at the boundary of a
-- patch and at holes.
N.hook('join', function(net)
  for i = #net.marks, 1, -1 do
    local m = net.marks[i]
    if m.corners and m.look.checks then
      local kept, qubits = {}, {}
      for k, p in ipairs(m.corners) do if m.at[k] then kept[#kept + 1] = p; qubits[#qubits + 1] = m.at[k] end end
      if #kept < #m.corners then m.bulge = true end
      m.corners, m.qubits = kept, qubits
      if #kept < 2 then table.remove(net.marks, i) end
    end
  end
end)

-- The stabilizer code of a picture: tensors at the corners of checks are qubits.  Returns
-- the numbers of qubits and of logical qubits and the pairs of checks that do not commute.
function Q.parameters(net)
  local index, n, checks = {}, 0, {}
  for _, m in ipairs(net.marks) do if m.look.checks then
    for _, q in ipairs(m.qubits) do if not index[q] then n = n + 1; index[q] = n end end
  end end
  for _, m in ipairs(net.marks) do if m.look.checks then
    for kind in m.look.checks:gmatch('[XZ]') do
      local c = { kind = kind, at = m }
      for _, q in ipairs(m.qubits) do c[index[q]] = true end
      checks[#checks + 1] = c
    end
  end end
  if #checks == 0 then return end
  local bad, rank = {}, 0
  for i, a in ipairs(checks) do for j = 1, i - 1 do
    local b, common = checks[j], 0
    if a.kind ~= b.kind then for q = 1, n do if a[q] and b[q] then common = common + 1 end end end
    if common % 2 == 1 then bad[#bad + 1] = { a.at, b.at } end
  end end
  for _, kind in ipairs { 'X', 'Z' } do    -- the rank over the field with two elements
    local rows = {}
    for _, c in ipairs(checks) do if c.kind == kind then
      local r = {}; for q = 1, n do r[q] = c[q] or false end
      for q = 1, n do if r[q] then
        if rows[q] then for k = q, n do r[k] = r[k] ~= rows[q][k] end else rows[q] = r; rank = rank + 1; break end
      end end
    end end
  end
  return n, n - rank, bad
end

return Q
