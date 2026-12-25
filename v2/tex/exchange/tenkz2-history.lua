-- tenkz2, history: the operations in the picture of a circuit, in the order of time.
--
-- Every tensor of a circuit has as many wires in as out, or it begins or ends a wire.  Tensors that are
-- joined by lines between the wires are one operation.  Which qubit a wire is says its height, so a
-- qubit that is prepared again is the same one.
--
--   reader    .graph .net      the network, see meaning
--             .program         what has been read so far
--             .qubit[height]   the number of a qubit
--             .wire[end]       the qubit at an end of a wire
--             .bit[qubit]      the bit on its wire, behind a measurement
--             .bit_called[key] the bits by their names
--             .given[key]      the names of bits, also of those that come later
--             .used[bit]       when it was written or read last;  .time  is now
--             .measured        how many bits were written
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Notation = require_tenkz 'notation'
local Program = require_tenkz 'program'
local Graph = require_tenkz 'meaning'
local Space = require_tenkz 'space'
local History, Reader = {}, {}
Reader.__index = Reader

local function key(text) return S.key(S.label(text)) end

-- ---------------------------------------------------------------- the ends of a tensor
-- Its ends towards the past and the future, from the first wire to the last.  The name of a port does not say
-- which it is, since a gate with a dagger is the conjugate with its ends exchanged; its leg does.
function Reader:ends(v)
  local out, sides = { ['in'] = {}, out = {} }, self.net.time.sides
  for _, port in ipairs(self.graph.ports[v]) do
    local e = v .. '.' .. port
    local word, index = self.graph.leg[e].word, tonumber(port:match '%d+$') or 1
    if word == sides['in'] then out['in'][index] = e elseif word == sides.out then out.out[index] = e end
  end
  return out
end

-- the height at which a leg leaves its tensor
function Reader:height(e) return Space.place(self.graph.leg[e])[self.net.time.across] end

-- does a wire begin at this end, as time goes, and not end there?
function Reader:begins(e)
  local sides = self.net.time.sides
  return self.graph.leg[e].word == (Graph.is_open(e) and sides['in'] or sides.out)
end

-- Where wires begin:  add(end, name) .  A wire that is bent has two ends in the future, so it is a pair of
-- qubits.
function Reader:beginnings(add)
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
        if #self:ends(v)['in'] == 0 then add(a, not Notation.state(G.node[v].text) and G.node[v].text) end
      end
    end
  end end
end

-- a name for what has none, with the next number that no other name has:  q_0  m_1
local function number(letter, k, taken)
  while taken[key(Angle.indexed(letter, k))] do k = k + 1 end
  return Angle.indexed(letter, k)
end

-- The qubits from the first wire to the last.  One that begins without a name, or with a state that
-- everybody knows, gets a number.
function Reader:find_qubits()
  local G, time, starts, taken = self.graph, self.net.time, {}, {}
  self:beginnings(function(e, name)
    local at = G.leg[e].node.lo[time.axis]
    name = S.bare(name or '')
    starts[#starts + 1] = { height = self:height(e), time = time.sign * at, name = name }
    taken[key(name)] = true
  end)
  table.sort(starts, function(a, b)
    if a.height ~= b.height then return time.next * a.height < time.next * b.height end
    return a.time < b.time
  end)
  local names = self.program.qubits
  for _, start in ipairs(starts) do if not self.qubit[start.height] then
    local name = start.name ~= '' and start.name or number('q', #names, taken)
    names[#names + 1], taken[key(name)] = name, true
    self.qubit[start.height] = #names
  end end
end

-- ---------------------------------------------------------------- operations
-- the tensors that are joined by lines, and these groups in the order of time
function Reader:groups()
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

local LOST = {}                                    -- in place of a bit whose value nobody has any more

-- the operations that prepare a state
local function prepared(text, q)
  local how = Notation.state(text) or S.fail('nobody knows how to prepare  %s', text)
  local reset = { gate = 'reset', pauli = how.basis, on = { q } }
  return reset, how.gate and { gate = how.gate, on = { q } } or nil
end

function Reader:prepare(text, q)
  self.bit[q] = nil
  for _, op in ipairs { prepared(text, q) } do self.program:add(op) end
end

-- the qubits of a wire that is bent are a Bell pair
function Reader:pair(a, b)
  local p, q = self.qubit[self:height(a)], self.qubit[self:height(b)]
  if p == q then S.fail 'a bent wire has both ends on one qubit' end
  self:prepare('|+\\rangle', p)
  self:prepare('|0\\rangle', q)
  self.program:add { gate = 'x', on = { q }, controls = { p } }
  self.wire[a], self.wire[b] = q, p
end

-- ---------------------------------------------------------------- what a group of cells says
-- cell: .text .kind .on .look , the kind is the name of its type
local function all_qubits(cells)
  local on = {}
  for _, c in ipairs(cells) do table.move(c.on, 1, #c.on, #on + 1, on) end
  return on
end

-- What the cells of one operation say about it: it does not matter which of them does, but two may not
-- say different things.
local function said(cells, option)
  local value
  for _, c in ipairs(cells) do
    local this = c.look[option]
    if value and this and this ~= value then
      S.fail('%s  has  %s=%s  and  %s=%s', cells[1].text, option, value, option, this)
    end
    value = value or this
  end
  return value
end

function Reader:new_bit(cells)
  self.measured = self.measured + 1
  local bit = S.bare(said(cells, 'bit') or number('m', self.measured, self.given))
  if self.used[bit] == self.time then S.fail('the bit  %s  has two values in one column', bit) end
  self.bit_called[key(bit)], self.used[bit], self.given[key(bit)] = bit, self.time, true
  return bit
end

local READ = {}

function READ.state(_, cells)
  local ops = {}
  for _, c in ipairs(cells) do for _, op in ipairs { prepared(c.text, c.on[1]) } do ops[#ops + 1] = op end end
  return ops
end

function READ.measurement(self, cells)
  local ops = {}
  for k, c in ipairs(cells) do
    ops[k] = { gate = 'measure', on = c.on, args = Notation.args(c.look.noise), bit = self:new_bit { c },
               pauli = Notation.basis(c.text) }
  end
  return ops
end

function READ.pauli(self, cells)
  local op = { gate = 'measure', pauli = '', on = all_qubits(cells), bit = self:new_bit(cells),
               args = Notation.args(said(cells, 'noise')) }
  for _, c in ipairs(cells) do
    local sign, letter = c.text:match '^(%-?)%s*([XYZ])$'
    op.pauli = op.pauli .. (letter or S.fail('%s  is no Pauli operator', c.text))
    if sign == '-' then op.minus = not op.minus end
  end
  return { op }
end

function READ.fault(self, cells)
  local kind = Notation.noise_in(cells) or S.fail('%s  is no noise that has a name', cells[1].text)
  local args = Notation.args(said(cells, 'noise'))
  local op = { gate = 'noise', kind = kind, args = args, on = all_qubits(cells) }
  if Notation.is_heralded(kind) then op.bit = self:new_bit(cells)
  elseif said(cells, 'bit') then S.fail('%s  writes no bit', cells[1].text) end
  return { op }
end

-- a gate on all wires of some cells
local function merged(cells)
  local out = { text = cells[1].text, on = all_qubits(cells) }
  for _, c in ipairs(cells) do
    if out.when and c.when then S.fail('%s  waits for bits at two places', out.text) end
    out.when = out.when or c.when
  end
  return out
end

-- The gates that these cells are.  The parts  U[1] U[2]  of a gate are one, in this order, and so are cells
-- with the name of a gate on so many qubits,  \times \times ; else every cell is a gate,  \oplus \oplus .
function Reader:gates(cells)
  local out, parts, same = {}, {}, true
  for k, c in ipairs(cells) do
    local base, bits = Set.power(c.text, self.bit_called)
    local text = base or c.kind == 'not' and 'X' or c.text
    local whole, part = Set.part(text)
    out[k] = { text = whole, on = c.on, when = bits }
    if part then parts[part] = out[k] end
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

function READ.gate(self, cells)
  local ops = self:gates(cells)
  for k, gate in ipairs(ops) do ops[k] = read_gate(gate) end
  return ops
end

-- What all these cells are: states, measurements, factors of a product, noise, or gates.  Only some of them
-- have a bit or a probability.
local MAY_HAVE = { measurement = S.set 'bit noise', pauli = S.set 'bit noise', fault = S.set 'bit noise',
                   state = {}, gate = {} }
local function kind_of(cells)
  local kind
  for _, c in ipairs(cells) do
    local this = S.is_vector(c.text) and 'state' or READ[c.kind] and c.kind or 'gate'
    if kind and this ~= kind then S.fail('%s  and  %s  are not one operation', cells[1].text, c.text) end
    kind = this
    for _, option in ipairs { 'bit', 'noise' } do
      if c.look[option] and not MAY_HAVE[kind][option] then
        S.fail('%s  is no operation that has  %s', c.text, option)
      end
    end
  end
  return kind
end

-- A dot is a control, on the wire of a bit one by this bit.  Dots alone are a controlled Z.  Several bits
-- would be multiplied, as all controls are, but an operation waits for a sum.
function Reader:controls(op, cells)
  for _, c in ipairs(cells) do
    local q = c.on[1]
    if self.bit[q] then
      if c.kind == 'opencontrol' then S.fail('a gate can wait for a bit that is 1, not for one that is 0') end
      if self.bit[q] == LOST then S.fail('the bit behind the measurement was written over') end
      if op.when then S.fail('a gate can wait for the sum of some bits,  X^{a+b} , not for their product') end
      op.when = { self.bit[q] }
    else table.insert(c.kind == 'opencontrol' and op.open or op.controls, q) end
  end
end

-- some dots are together a gate:  Z  on the last qubit that has to be 1, with the others as its controls
function Reader:last_control(controls)
  for k = #controls, 1, -1 do
    local on = controls[k].on
    if controls[k].kind == 'control' and not self.bit[on[1]] then
      table.remove(controls, k)
      return { text = 'Z', kind = 'op', on = on, look = {} }
    end
  end
  S.fail 'these dots are no gate, for none is a control on a qubit'
end

function Reader:operation(cells)
  local controls, gates = {}, {}
  for _, c in ipairs(cells) do
    table.insert((c.kind == 'control' or c.kind == 'opencontrol') and controls or gates, c)
  end
  if #gates == 0 then gates[1] = self:last_control(controls) end
  local ops = READ[kind_of(gates)](self, gates)
  for _, op in ipairs(ops) do
    op.controls, op.open = {}, {}
    self:controls(op, controls)
    self.program:add(op)
    for _, bit in ipairs(op.when or {}) do self.used[bit] = self.time end
  end
  self:keep_bits(ops)
end

-- A bit is on its wire until a gate acts there.  It is lost if another measurement is written into it.
function Reader:keep_bits(ops)
  for _, op in ipairs(ops) do
    local here = op.gate == 'measure' and #op.on == 1 and op.bit or nil
    for q, other in pairs(self.bit) do if other == op.bit then self.bit[q] = LOST end end
    for _, q in ipairs(Program.touched(op)) do self.bit[q] = here end
  end
end

-- ---------------------------------------------------------------- following the wires
-- the cell of a tensor, on the qubits of the wires that come in; behind it they go out
function Reader:cell(v)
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
  return { text = S.unbrace(n.text), kind = n.type.name, on = on, look = n.look,
           begins = #came == 0, ends = #go == 0 }
end

-- the kinds of cells that do something, and so need a wire that comes in
local ACTS = S.set 'op not swap control opencontrol measurement pauli fault discard'

-- A tensor without wires is a remark.  One that begins a wire is the name of the qubit, or a state; if it is
-- one that everybody knows, it is prepared.
function Reader:group(group)
  local cells = {}
  self.time = group.time
  for _, v in ipairs(group) do
    local cell = self:cell(v)
    if cell.begins then
      if #cell.on > 0 and Notation.state(cell.text) then self:prepare(cell.text, cell.on[1])
      elseif ACTS[cell.kind] and not S.is_vector(cell.text) then
        S.fail('no wire goes into  %s', cell.text)
      end
    elseif cell.kind == 'discard' then             -- whatever it is, it is lost: the same as a reset
      self:prepare('|0\\rangle', cell.on[1])
    elseif cell.ends and cell.kind ~= 'measurement' and cell.kind:find 'control' == nil then
      S.fail('a wire ends at  %s , which is no measurement', cell.text)
    else cells[#cells + 1] = cell end
  end
  if #cells > 0 and #cells < #group then
    S.fail('%s  begins no wire, but what is joined to it does', cells[1].text)
  end
  if #cells > 0 then self:operation(cells) end
end

-- Wires that change their places on paper are renamed on the way; what is left of that at the end are swaps.
function Reader:last_places()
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
                              qubit = {}, wire = {}, bit = {}, bit_called = {}, given = {}, used = {},
                              measured = 0 }, Reader)
  self:find_qubits()
  for v = 1, self.graph.n do
    local bit = self.graph.node[v].look.bit
    if bit then self.given[key(bit)] = true end
  end
  for _, bit in ipairs(S.list(net.opt.bits or '')) do       -- they come from outside
    bit = S.bare(bit)
    self.bit_called[key(bit)], self.given[key(bit)] = bit, true
  end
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
