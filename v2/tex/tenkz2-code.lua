-- tenkz2, codes: faces are checks, tensors at their corners are qubits.
-- The types are declared in tenkz2-code.tex.
local W = require_tenkz 'world'
local N = require_tenkz 'net'
local Q = {}
W.word('checks')

-- A check keeps only the corners at which there is a qubit, so it ends at the boundary of a
-- patch and at holes.
N.hook('join', function(net)
  for i = #net.marks, 1, -1 do
    local m = net.marks[i]
    if m.corners and m.look.checks then
      local kept, qubits = {}, {}
      for k, p in ipairs(m.corners) do if m.at[k] then
        kept[#kept + 1], qubits[#qubits + 1] = p, m.at[k]
      end end
      m.bulge = #kept < #m.corners
      m.corners, m.qubits = kept, qubits
      if #kept < 2 then table.remove(net.marks, i) end
    end
  end
end)

-- ---------------------------------------------------------------- the code of a picture
-- the number of qubits, and the checks as sets of qubits: { kind, mark, [q] = true }
local function checks_of(net)
  local index, n, checks = {}, 0, {}
  for _, m in ipairs(net.marks) do
    for kind in (m.look.checks or ''):gmatch '[XZ]' do
      local c = { kind = kind, mark = m }
      for _, q in ipairs(m.qubits) do
        if not index[q] then n = n + 1; index[q] = n end
        c[index[q]] = true
      end
      checks[#checks + 1] = c
    end
  end
  return n, checks
end

local function commute(a, b, n)
  if a.kind == b.kind then return true end
  local common = 0
  for q = 1, n do if a[q] and b[q] then common = common + 1 end end
  return common % 2 == 0
end

-- the rank of the checks of one kind over the field with two elements
local function rank_of(checks, kind, n)
  local rank, rows = 0, {}                         -- rows[q] has its first entry at q
  for _, c in ipairs(checks) do if c.kind == kind then
    local r = {}
    for q = 1, n do r[q] = c[q] or false end
    for q = 1, n do if r[q] then
      if not rows[q] then rows[q], rank = r, rank + 1; break end
      for k = q, n do r[k] = r[k] ~= rows[q][k] end
    end end
  end end
  return rank
end

-- the numbers of qubits and of logical qubits, and the pairs of checks that do not commute;
-- nothing for a picture without checks
function Q.parameters(net)
  local n, checks = checks_of(net)
  if #checks == 0 then return nil end
  local bad = {}
  for i, a in ipairs(checks) do for j = 1, i - 1 do
    if not commute(a, checks[j], n) then bad[#bad + 1] = { a.mark, checks[j].mark } end
  end end
  return n, n - rank_of(checks, 'X', n) - rank_of(checks, 'Z', n), bad
end

return Q
