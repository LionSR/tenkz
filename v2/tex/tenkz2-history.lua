-- tenkz2, history: the operations in the picture of a circuit, in the order of time.
--
-- Every tensor of a circuit has as many wires in as out, or it begins or ends a wire.  Tensors that are
-- joined by lines between the wires are one operation.  Which qubit a wire is says its height, so a
-- qubit that is prepared again is the same one.
--
--   history   .graph .net      the network, see meaning
--             .program         what has been read so far
--             .qubit[height]   the number of a qubit
--             .wire[end]       the qubit at an end of a wire
--             .bit[qubit]      the bit on its wire, behind a measurement
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Program = require_tenkz 'program'
local Graph = require_tenkz 'meaning'
local Space = require_tenkz 'space'
local History = {}
History.__index = History

local function key(text) return S.key(S.label(text)) end

-- states that everybody knows: the basis, and the gate that makes them from its first state
local STATE = {}
local HOW = { ['0'] = 'Z', ['1'] = 'Z x', ['+'] = 'X', ['-'] = 'X z', ['{+i}'] = 'Y', ['{-i}'] = 'Y z' }
for ket, how in pairs(HOW) do
  STATE[key('|' .. ket .. '\\rangle')] = how
end

-- ---------------------------------------------------------------- the ends of a tensor
-- Its ends towards the past and the future, from the first wire to the last.  The name of a port does not say
-- which it is, since a gate with a dagger is the conjugate with its ends exchanged; its leg does.
function History:ends(v)
  local out, sides = { ['in'] = {}, out = {} }, self.net.time.sides
  for _, port in ipairs(self.graph.ports[v]) do
    local e = v .. '.' .. port
    local word, index = self.graph.leg[e].word, tonumber(port:match '%d+$') or 1
    if word == sides['in'] then out['in'][index] = e elseif word == sides.out then out.out[index] = e end
  end
  return out
end

-- the height at which a leg leaves its tensor
function History:height(e) return Space.place(self.graph.leg[e])[self.net.time.across] end

-- does a wire begin at this end, as time goes, and not end there?
function History:begins(e)
  local sides = self.net.time.sides
  return self.graph.leg[e].word == (Graph.is_open(e) and sides['in'] or sides.out)
end

-- Where wires begin:  add(end, name) .  A wire that is bent has two ends in the future, so it is a pair of
-- qubits.
function History:beginnings(add)
  local G = self.graph
  for _, wire in ipairs(G:wires()) do if Graph.side(wire[1]) ~= 'link' then
    local a, b = wire[1], wire[2]
    local from_a, from_b = self:begins(a), self:begins(b)
    if from_a and from_b then S.fail 'a wire that comes back has no meaning in a circuit' end
    if not (from_a or from_b) then add(a); add(b)
    else
      if from_b then a, b = b, a end
      if Graph.is_open(a) then add(Graph.is_open(b) and a or b, G.name[a])
      else
        local v = Graph.split(a)
        if #self:ends(v)['in'] == 0 then add(a, not STATE[key(G.node[v].text)] and G.node[v].text) end
      end
    end
  end end
end

-- The qubits from the first wire to the last.  One that begins without a name, or with a state that
-- everybody knows, gets a number.
function History:find_qubits()
  local G, time, starts = self.graph, self.net.time, {}
  self:beginnings(function(e, name)
    local at = G.leg[e].node.lo[time.axis]
    starts[#starts + 1] = { height = self:height(e), time = time.sign * at, name = name }
  end)
  table.sort(starts, function(a, b)
    if a.height ~= b.height then return time.next * a.height < time.next * b.height end
    return a.time < b.time
  end)
  local names = self.program.qubits
  for _, start in ipairs(starts) do if not self.qubit[start.height] then
    names[#names + 1] = start.name and start.name ~= '' and start.name or Angle.indexed('q', #names)
    self.qubit[start.height] = #names
  end end
end

-- ---------------------------------------------------------------- operations
-- the tensors that are joined by lines, and these groups in the order of time
function History:groups()
  local G, time, group, out = self.graph, self.net.time, {}, {}
  for _, part in ipairs(G:parts(function(e) return e:find '%.link' end)) do
    out[#out + 1] = part
    part.time = math.huge
    for _, v in ipairs(part) do
      group[v], part.time = part, math.min(part.time, time.sign * G.node[v].lo[time.axis])
    end
    table.sort(part, function(a, b)
      return time.next * G.node[a].lo[time.across] < time.next * G.node[b].lo[time.across]
    end)
  end
  table.sort(out, function(a, b)
    if a.time ~= b.time then return a.time < b.time end
    return time.next * G.node[a[1]].lo[time.across] < time.next * G.node[b[1]].lo[time.across]
  end)
  return out
end

function History:prepare(text, q)
  local how = STATE[key(text)] or S.fail('nobody knows how to prepare  %s', text)
  local basis, gate = how:match '^(%u) ?(%l?)$'
  self.bit[q] = nil
  self.program:add { gate = 'reset', pauli = basis, on = { q } }
  if gate ~= '' then self.program:add { gate = gate, on = { q } } end
end

-- the qubits of a wire that is bent are a Bell pair
function History:pair(a, b)
  local p, q = self.qubit[self:height(a)], self.qubit[self:height(b)]
  if p == q then S.fail 'a bent wire has both ends on one qubit' end
  self:prepare('|+\\rangle', p)
  self:prepare('|0\\rangle', q)
  self.program:add { gate = 'x', on = { q }, controls = { p } }
  self.wire[a], self.wire[b] = q, p
end

-- ---------------------------------------------------------------- what a group of cells says
-- cell: .text .kind .on .look , the kind is the name of its type
local function arguments(cell) return cell.look.noise and S.split(cell.look.noise, '/') or {} end

local function all_qubits(cells)
  local on = {}
  for _, c in ipairs(cells) do table.move(c.on, 1, #c.on, #on + 1, on) end
  return on
end

function History:new_bit(cell)
  self.bits = self.bits + 1
  local bit = cell.look.bit or Angle.indexed('m', self.bits)
  self.known[key(bit)] = bit
  return bit
end

local READ = {}

function READ.measurement(self, cells)
  local c = cells[1]
  return { gate = 'measure', on = c.on, args = arguments(c), bit = self:new_bit(c),
           pauli = c.text:match '^M_{?([XYZ])}?$' or 'Z' }
end

function READ.pauli(self, cells)
  local op = { gate = 'measure', pauli = '', on = all_qubits(cells), args = arguments(cells[1]),
               bit = self:new_bit(cells[1]) }
  for _, c in ipairs(cells) do
    local sign, letter = c.text:match '^(%-?)%s*([XYZ])$'
    op.pauli = op.pauli .. (letter or S.fail('%s  is no Pauli operator', c.text))
    if sign == '-' then op.minus = not op.minus end
  end
  return op
end

local NOISE = { X = 'X_ERROR', Y = 'Y_ERROR', Z = 'Z_ERROR', D = 'DEPOLARIZE' }
function READ.fault(_, cells)
  local on, kind = all_qubits(cells), NOISE[cells[1].text:match '^\\mathcal%s*{?(%u)}?$' or '']
  if not kind then S.fail('%s  is no noise that has a name', cells[1].text) end
  if kind == 'DEPOLARIZE' then kind = kind .. #on end
  return { gate = 'noise', kind = kind, args = arguments(cells[1]), on = on }
end

-- a gate on all wires of some cells
local function merged(cells)
  local out = { text = cells[1].text, on = all_qubits(cells) }
  for _, c in ipairs(cells) do out.when = out.when or c.when end
  return out
end

-- The gates that these cells are.  The parts  U[1] U[2]  of a gate are one, in this order, and so are cells
-- with the name of a gate on so many qubits,  \times \times ; else every cell is a gate,  \oplus \oplus .
function History:gates(cells)
  local out, parts, same = {}, {}, true
  for k, c in ipairs(cells) do
    local base, bits = Set.power(c.text, self.known)
    local text = base or c.kind == 'not' and 'X' or c.text
    local head, part, tail = text:match '^(.-)%[(%d+)%]%f[%z(](.*)$'
    out[k] = { text = part and head .. tail or text, on = c.on, when = bits }
    if part then parts[tonumber(part)] = out[k] end
    same = same and key(out[k].text) == key(out[1].text)
  end
  if next(parts) then
    if #parts < #cells or not same then
      S.fail('the parts of  %s  are not  1  to  %d', out[1].text, #cells)
    end
    return { merged(parts) }
  end
  local one = merged(out)
  local known = Set.named[(Set.read(one.text, #one.on))]
  return same and known and known.qubits == #one.on and { one } or out
end

-- X^{c}  waits for the bit  c
local function read_gate(gate)
  local name, args = Set.read(gate.text, #gate.on)
  for k, a in ipairs(args) do args[k] = Angle.plain(a) end
  return { gate = name, args = args, on = gate.on, when = gate.when }
end

-- A dot is a control, on the wire of a bit one by this bit.  Dots alone are a controlled Z.
function History:controls(op, cells)
  for _, c in ipairs(cells) do
    local q = c.on[1]
    if self.bit[q] then
      if c.kind == 'opencontrol' then S.fail('a gate can wait for a bit that is 1, not for one that is 0') end
      op.when = op.when or {}
      table.insert(op.when, self.bit[q])
    else table.insert(c.kind == 'opencontrol' and op.open or op.controls, q) end
  end
end

function History:operation(cells)
  local controls, gates = {}, {}
  for _, c in ipairs(cells) do
    table.insert((c.kind == 'control' or c.kind == 'opencontrol') and controls or gates, c)
  end
  if #gates == 0 then
    local last = table.remove(controls)
    gates[1] = { text = 'Z', kind = 'op', on = last.on, look = {} }
  end
  if S.is_vector(gates[1].text) then return self:prepare(gates[1].text, gates[1].on[1]) end
  local read, ops = READ[gates[1].kind], {}
  if read then ops[1] = read(self, gates)
  else for k, gate in ipairs(self:gates(gates)) do ops[k] = read_gate(gate) end end
  for _, op in ipairs(ops) do
    op.controls, op.open = {}, {}
    self:controls(op, controls)
    self.program:add(op)
  end
  self:keep_bits(ops)
end

-- a bit is on its wire until a gate acts there
function History:keep_bits(ops)
  for _, op in ipairs(ops) do
    local bit = op.gate == 'measure' and #op.on == 1 and op.bit
    for _, q in ipairs(Program.touched(op)) do self.bit[q] = bit or nil end
  end
end

-- ---------------------------------------------------------------- following the wires
-- the cell of a tensor, on the qubits of the wires that come in; behind it they go out
function History:cell(v)
  local n, ends, on = self.graph.node[v], self:ends(v), {}
  local came, go = ends['in'], ends.out
  if #came ~= #go and #came > 0 and #go > 0 then
    S.fail('%s  has %d wires in and %d out, so this is no circuit', n.text, #came, #go)
  end
  for k = 1, math.max(#came, #go) do
    local far = came[k] and self.graph.mate[came[k]]
    if far and not self:begins(far) and not self.wire[far] then self:pair(far, came[k]) end
    on[k] = far and self.wire[far] or self.qubit[self:height(came[k] or go[k])]
    if go[k] then self.wire[go[k]] = on[k] end
  end
  return { text = n.text, kind = n.type.name, on = on, look = n.look, begins = #came == 0, ends = #go == 0 }
end

-- A tensor without wires says nothing, and one that begins a wire only if it is a state that is known.
function History:group(group)
  local cells = {}
  for _, v in ipairs(group) do
    local cell = self:cell(v)
    if cell.begins then
      if #cell.on > 0 and STATE[key(cell.text)] then self:prepare(cell.text, cell.on[1]) end
    elseif cell.kind == 'discard' then             -- whatever it is, it is lost: the same as a reset
      self:prepare('|0\\rangle', cell.on[1])
    elseif cell.ends and cell.kind ~= 'measurement' and cell.kind:find 'control' == nil then
      S.fail('a wire ends at  %s , which is no measurement', cell.text)
    else cells[#cells + 1] = cell end
  end
  if #cells > 0 then self:operation(cells) end
end

-- Wires that change their places on paper are renamed on the way; what is left of that at the end are swaps.
function History:last_places()
  local at, G = {}, self.graph
  for _, e in ipairs(G:open_ends()) do if G.leg[e].word == self.net.time.sides.out then
    local far = G.mate[e]
    at[self.qubit[self:height(e)]] = self.wire[far] or self.wire[e] or self.qubit[self:height(far)]
  end end
  for q in ipairs(self.program.qubits) do
    local from = at[q]
    if from and from ~= q and at[from] then
      self.program:add { gate = 'swap', on = { q, from } }
      for p, r in pairs(at) do if r == q then at[p] = from end end
      at[q] = q
    end
  end
end

-- the program of a network
function History.of(net)
  local self = setmetatable({ net = net, graph = Graph.of(net), program = Program.new(),
                              qubit = {}, wire = {}, bit = {}, bits = 0, known = {} }, History)
  self:find_qubits()
  for _, group in ipairs(self:groups()) do self:group(group) end
  for _, wire in ipairs(self.graph:wires()) do
    local a, b = wire[1], wire[2]
    local open = Graph.is_open(a) and Graph.is_open(b)
    if open and not self:begins(a) and not self:begins(b) then self:pair(a, b) end
  end
  self:last_places()
  return self.program
end

return History
