-- tenkz2, codes: points and the corners of checks are qubits, faces are checks.
-- The types are declared in tenkz2-code.tex.
--
--   mark    .paulis      for every check that the face stands for, a letter for each corner
--   check   .mark        the face
--           .x .z        the sets of qubits at which it has a factor X, a factor Z; Y is both
--   code    .n .k        the numbers of qubits and of logical qubits
--           .index       the number of every tensor that is a qubit
--           .checks      all of them, and  .clashes , what does not commute
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local N = require_tenkz 'net'
require_tenkz 'tiling'
local Q = {}
W.word 'letters'
W.text 'checks'
W.quantity 'least'

-- checks={X,Z}  is two checks,  checks=XZZX  one with a letter for each corner
local function read_paulis(mark)
  local out, count = {}, #mark.corners
  for i, word in ipairs(S.list(mark.look.checks)) do
    if not word:match '^[IXYZ]+$' then S.fail('checks=%s has letters other than I, X, Y, Z', word) end
    if #word == 1 then word = word:rep(count) end
    if #word ~= count then S.fail('checks=%s on a face with %d corners', word, count) end
    out[i] = word
  end
  return out
end

local function letters_at(words, k)
  local out = {}
  for i, word in ipairs(words) do out[i] = word:sub(k, k) end
  return table.concat(out)
end

-- A check keeps only the corners at which there is a qubit, so it ends at the boundary of a
-- patch and at holes; one with less than two corners, or  least=3 , is none.
local function cut_off(mark)
  local corners, qubits, texts, words = {}, {}, {}, read_paulis(mark)
  mark.paulis = {}
  for i in ipairs(words) do mark.paulis[i] = {} end
  for k, p in ipairs(mark.corners) do if mark.at[k] then
    corners[#corners + 1], qubits[#qubits + 1] = p, mark.at[k]
    texts[#texts + 1] = letters_at(words, k)
    for i, word in ipairs(words) do table.insert(mark.paulis[i], word:sub(k, k)) end
  end end
  mark.bulge = #corners < #mark.corners
  mark.corners, mark.at = corners, qubits
  if mark.look.letters then mark.corner_texts = texts end
  return #corners >= (mark.look.least or 2)
end

N.hook('join', function(net)
  local kept = {}
  for _, m in ipairs(net.remarks) do
    if not (m.corners and m.look.checks) or cut_off(m) then kept[#kept + 1] = m
    elseif not m.cell.repeated then
      S.fail('there are no qubits at the corners of  %s', S.trim(m.cell.source))
    end
  end
  net.remarks = kept
end)

-- ---------------------------------------------------------------- the code of a picture
-- the number of qubits, the checks, and the numbers of the qubits
local function checks_of(net)
  local index, n, checks = {}, 0, {}
  local function count(q) if not index[q] then n = n + 1; index[q] = n end end
  for _, q in ipairs(net.nodes) do if q.look.shape == 'dot' then count(q) end end
  for _, m in ipairs(net.remarks) do for _, letters in ipairs(m.paulis or {}) do
    local c = { mark = m, x = {}, z = {} }
    for k, q in ipairs(m.at) do
      count(q)
      c.x[index[q]] = letters[k] == 'X' or letters[k] == 'Y' or nil
      c.z[index[q]] = letters[k] == 'Z' or letters[k] == 'Y' or nil
    end
    checks[#checks + 1] = c
  end end
  return n, checks, index
end

-- do two products of Pauli operators commute
function Q.commute(a, b)
  local even = true
  for q in pairs(a.x) do if b.z[q] then even = not even end end
  for q in pairs(a.z) do if b.x[q] then even = not even end end
  return even
end

-- the rank of the checks as rows of zeros and ones, first the x and then the z
function Q.rank(checks, n)
  local rank, rows = 0, {}                         -- rows[k] has its first entry at k
  for _, c in ipairs(checks) do
    local r = {}
    for q = 1, n do r[q], r[n + q] = c.x[q] or false, c.z[q] or false end
    for k = 1, 2 * n do if r[k] then
      if not rows[k] then rows[k], rank = r, rank + 1; break end
      for j = k, 2 * n do r[j] = r[j] ~= rows[k][j] end
    end end
  end
  return rank
end

-- the middle of the qubits of a check, for messages
function Q.place(check)
  local x, y, at = 0, 0, check.mark.at
  for _, q in ipairs(at) do x, y = x + q.middle[1] / #at, y + (q.middle[2] + q.middle[3]) / #at end
  return ('(%.3g,%.3g)'):format(x, y)
end

-- the code of a picture; nothing if it is in another language or has no checks
function Q.read(net)
  if net.scope ~= 'code' then return nil end
  local n, checks, index = checks_of(net)
  if #checks == 0 then return nil end
  local clashes = {}
  for i, a in ipairs(checks) do for j = 1, i - 1 do if not Q.commute(a, checks[j]) then
    clashes[#clashes + 1] = ('the checks at %s and %s do not commute'):format(Q.place(checks[j]), Q.place(a))
  end end end
  return { n = n, k = n - Q.rank(checks, n), index = index, checks = checks, clashes = clashes }
end

return Q
