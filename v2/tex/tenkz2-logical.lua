-- tenkz2, logical operators: a line in a code whose name is  \bar X ,  \bar Y  or  \bar Z  has this letter
-- on every qubit that it runs through.
--
--   \wire (1,3), (5,3) : start=\bar X_1       \bar Z \wire (3,3), (6,3), (6,6), (3,6), cycle
--
-- It commutes with every check and is no product of checks, and  \bar X_1  commutes with every
-- \bar Z_k  but  \bar Z_1 .
--
--   op      .name .letter .rest     \bar X_1 ,  X  and what follows it
--           .x .z                   the sets of qubits, as of a check  (see code)
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Q = require_tenkz 'code'
local Logical = {}

-- the letter of a name and what stands behind it; nothing if it is no name of an operator
local function letter_of(text)
  local letter, rest = (text or ''):match '^%s*\\bar%s*{?([XYZ])}?%s*(.-)%s*$'
  if not letter then letter, rest = (text or ''):match '^%s*\\overline%s*{?([XYZ])}?%s*(.-)%s*$' end
  if letter and not rest:find '\\' then return letter, rest end
end

local function length(p, q)
  local d = Space.sub(p, q)
  return math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
end

-- the sites of a line from corner to corner, and the qubits on the straight ways between them
local function qubits_on(line, index)
  local stops, look, out = line.stops, line.look, {}
  local straight = not (look.smooth or look.bend)
  for i, a in ipairs(stops) do
    local b = stops[i + 1] or stops.cyclic and stops[1] or a
    for node, q in pairs(index) do
      local off = length(a.p, node.middle) + length(node.middle, b.p) - length(a.p, b.p)
      if off < Space.EPS and (straight or length(a.p, node.middle) < Space.EPS) then out[q] = true end
    end
  end
  return out
end

local function read(line, code)
  for _, text in ipairs { line.text or '', line.look.start or '', line.look['end'] or '' } do
    local letter, rest = letter_of(text)
    if letter then
      local qubits = qubits_on(line, code.index)
      return { name = S.trim(text), letter = letter, rest = rest,
               x = letter ~= 'Z' and qubits or {}, z = letter ~= 'X' and qubits or {} }
    end
  end
end

-- what is wrong with one operator, and with two
local function alone(op, code)
  if not (next(op.x) or next(op.z)) then return op.name .. ' runs through no qubit' end
  for _, c in ipairs(code.checks) do
    if not Q.commute(op, c) then return op.name .. ' does not commute with the check at ' .. Q.place(c) end
  end
  local more = table.move(code.checks, 1, #code.checks, 1, {})
  more[#more + 1] = op
  if Q.rank(more, code.n) == Q.rank(code.checks, code.n) then return op.name .. ' is a product of checks' end
end

local function together(a, b)
  if a.letter == b.letter then return nil end
  local commute = Q.commute(a, b)
  if a.rest == b.rest and commute then return ('%s commutes with %s'):format(a.name, b.name) end
  if a.rest ~= b.rest and not commute then return ('%s does not commute with %s'):format(a.name, b.name) end
end

-- the names of the logical operators in a picture, and what is wrong with them
function Logical.operators(net, code)
  local ops, names, wrong = {}, {}, {}
  for _, line in ipairs(net.drawn) do
    local op = read(line, code)
    if op then
      wrong[#wrong + 1] = alone(op, code)
      for _, b in ipairs(ops) do wrong[#wrong + 1] = together(b, op) end
      ops[#ops + 1], names[#names + 1] = op, op.name
    end
  end
  return names, wrong
end

return Logical
