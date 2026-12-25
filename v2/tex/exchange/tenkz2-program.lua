-- tenkz2, programs: what a circuit does, one operation after the other.  OpenQASM, Stim and Lean say
-- this in their own words; a picture is this with places.
--
--   program    .qubits[q]     the name of a qubit, a formula
--              [k]            an operation, or  { gate = 'barrier' } : what follows comes later
--              .gates         gates of its own: programs with a .name and the names of their .args , each
--                             made of gates that come before it
--              .parities      { name = 'D0' or 'L0', of = bits, at = coordinates }: detectors, observables
--              .places        { [qubit] = coordinates } in a plane or in space, if they are known
--   operation  .gate          a name of gateset, or of its own;  measure reset noise barrier
--                             Only a gate has controls.
--              .args          its arguments in the words of arithmetic, see angle
--              .on            its qubits
--              .controls .open   qubits that control it if they are 1, if they are 0
--              .when          bits, whose sum controls it.  One that nothing is measured into before is given
--                             from outside, and 0 if nobody says more.
--              .pauli         what a measurement measures and in which basis a reset is, one letter for each
--                             qubit; .minus : with a sign
--              .bit           the name of the bit that a measurement writes, or a noise that is heralded
--              .kind          the name of the noise in Stim
local S = require_tenkz 'syntax'
local Read = require_tenkz 'read'
local Angle = require_tenkz 'angle'
local Arithmetic = require_tenkz 'arithmetic'
local Set = require_tenkz 'gateset'
local Notation = require_tenkz 'notation'
local Program = {}
Program.__index = Program

-- an empty one
function Program.new()
  return setmetatable({ qubits = {}, parities = {}, gates = {}, places = {} }, Program)
end

local NO_GATE = { measure = 'a measurement', reset = 'the preparation of a state', noise = 'noise' }

local function all_differ(list, op)
  local seen = {}
  for _, x in ipairs(list) do
    if seen[x] then S.fail('%s  has two times the same qubit or bit', op.gate) end
    seen[x] = true
  end
end

-- one more operation; what it does not say is empty
function Program:add(op)
  op.on, op.args = op.on or {}, op.args or {}
  op.controls, op.open = op.controls or {}, op.open or {}
  if NO_GATE[op.gate] and #op.controls + #op.open > 0 then
    S.fail('a qubit controls gates, but not  %s', NO_GATE[op.gate])
  end
  for k, a in ipairs(op.args) do
    op.args[k] = Arithmetic.plain(a)
      or S.fail('%s : nobody can work out the argument  %s', Program.name(op), a)
  end
  all_differ(Program.touched(op), op)
  all_differ(op.when or {}, op)
  self[#self + 1] = op
  return op
end

-- all qubits that an operation touches, the controls first
function Program.touched(op)
  local out = table.move(op.controls, 1, #op.controls, 1, {})
  table.move(op.open, 1, #op.open, #out + 1, out)
  return table.move(op.on, 1, #op.on, #out + 1, out)
end

-- the bits that are given from outside, in the order in which it waits for them
function Program:given()
  local out, known = {}, {}
  for _, op in ipairs(self) do
    for _, bit in ipairs(op.when or {}) do
      if not known[bit] then known[bit], out[#out + 1] = true, bit end
    end
    if op.bit then known[op.bit] = true end
  end
  return out
end

-- the arguments of all its operations
function Program:angles()
  local out = {}
  for _, op in ipairs(self) do for _, a in ipairs(op.args or {}) do out[#out + 1] = a end end
  return out
end

-- its own gate of this name
function Program:own(name)
  for _, gate in ipairs(self.gates) do if gate.name == name then return gate end end
end

-- the same with the gates of its own carried out;  gates  are those that it may use
local function carry_out(program, gates, visit)
  for _, op in ipairs(program) do
    local gate = gates:own(op.gate)
    if not gate then visit(op) else
      local value = {}
      for k, name in ipairs(gate.args) do value[name] = Arithmetic.tree(op.args[k]) end
      local function put(name) return value[name] end
      carry_out(gate, gates, function(inner)
        local one = {}
        for k, x in pairs(inner) do one[k] = x end
        one.when, one.args, one.on = op.when, {}, {}
        for k, a in ipairs(inner.args) do 
          one.args[k] = Arithmetic.words(Arithmetic.renamed(Arithmetic.tree(a), put))
        end
        for k, q in ipairs(inner.on) do one.on[k] = op.on[q] end
        for _, kind in ipairs { 'controls', 'open' } do      -- a gate with a control is its steps with it
          one[kind] = table.move(op[kind], 1, #op[kind], 1, {})
          for _, q in ipairs(inner[kind]) do table.insert(one[kind], op.on[q]) end
        end
        visit(one)
      end)
    end
  end
end

-- the same without gates of its own, each replaced by what it is made of
function Program:plain()
  if #self.gates == 0 then return self end
  local out = Program.new()
  out.qubits, out.parities, out.places = self.qubits, self.parities, self.places
  carry_out(self, self, function(op) out:add(op) end)
  return out
end

-- how it is called in a message
function Program.name(op) return ('c'):rep(#op.controls + #op.open) .. op.gate end

-- ---------------------------------------------------------------- the gates of a picture
local function cell(text, options) return options and ('{%s : %s}'):format(text, options) or text end
local function noise(op) return #op.args > 0 and 'noise=' .. Notation.rates(op.args) or nil end

-- the cells of an operation in the words of  \gates , without its controls:  { text, qubits }
local WRITE = {}

function WRITE.measure(op)
  if #op.on == 1 and not op.minus then
    return { { cell(Notation.meter(op.pauli), noise(op)), op.on } }
  end
  local out = {}
  for k, q in ipairs(op.on) do
    local options = 'pauli' .. (k == 1 and noise(op) and ', ' .. noise(op) or '')
    out[k] = { cell((k == 1 and op.minus and '-' or '') .. op.pauli:sub(k, k), options), { q } }
  end
  return out
end

function WRITE.reset(op) return { { Notation.ket(op.pauli), op.on } } end

function WRITE.noise(op)
  local out = {}
  for k, q in ipairs(op.on) do
    out[k] = { cell(Notation.fault(op.kind, k), 'fault' .. (noise(op) and ', ' .. noise(op) or '')), { q } }
  end
  return out
end

-- Can it be one box on these qubits?  They have to be in order, and no control between them.
local function is_one_box(op, on)
  for k = 2, #on do if on[k] < on[k - 1] then return false end end
  for _, controls in ipairs { op.controls, op.open } do for _, q in ipairs(controls) do
    if on[1] < q and q < on[#on] then return false end
  end end
  return op.gate ~= 'swap'
end

-- A gate that waits for a bit is a box, and Z a dot only among dots for qubits.  A gate of its own must not
-- have the name that is drawn for another one.
local function write_gate(op, bits)
  local plain, controlled = not op.when, #op.controls + #op.open > 0
  for _, q in ipairs(op.controls) do plain = plain and (op.gate == 'x' or not bits.on[q]) end
  if plain and controlled and op.gate == 'x' then return { { '\\oplus', op.on } } end
  if plain and #op.controls > 0 and op.gate == 'z' then return { { '\\bullet', op.on } } end
  local args = {}
  for k, a in ipairs(op.args) do args[k] = Angle.tex(a, bits.exact) end
  local out, known, on = {}, Set.named[op.gate], op.on
  local read = Set.read(Set.label(op.gate, args), #on)
  if not known and read ~= op.gate then
    S.fail('in a picture the gate  %s  would be  %s ; it needs another name', op.gate, read)
  end
  if known and not known.ordered then              -- its qubits play the same part
    on = { table.unpack(on) }
    table.sort(on)
  end
  if is_one_box(op, on) then return { { Set.label(op.gate, args), on } } end
  for k, q in ipairs(on) do out[k] = { Set.label(op.gate, args, k), { q } } end
  return out
end

-- What the wires of a picture say about bits, while it is written.  Behind a measurement a wire has a bit
-- until a gate acts there, and a dot on it is this bit.
--   .on[qubit]   { name =, sharp = } , the bit there; no name if it was written over since, and sharp if the
--                qubit is in the state of the bit, so that a dot may stand for either
--   .named       the bits in powers, whose measurement has to say its name;  .written  all that have a value,
--                those that are given from outside too;  .exact  the names in angles that are written as
--                they are, see angle
local Bits = {}
Bits.__index = Bits
function Bits.new(named, given, exact)
  local written = {}
  for _, bit in ipairs(given) do written[bit] = true end
  return setmetatable({ on = {}, named = named, written = written, exact = exact }, Bits)
end

-- An operation that waits for bits has a dot on the wire of the bit, if it is one that is still there and
-- does not lie between its qubits, or else a power.
function Bits:wait(op, cells)
  local when = op.when or {}
  if #when == 0 then return end
  local first, last = math.min(table.unpack(op.on)), math.max(table.unpack(op.on))
  for q, bit in pairs(#when == 1 and self.on or {}) do
    if bit.name == when[1] and (q < first or last < q) then return { { '\\bullet', { q } } } end
  end
  if NO_GATE[op.gate] then
    S.fail('in a picture %s waits only for a bit that is on its wire, not for  %s', NO_GATE[op.gate], when[1])
  end
  for _, bit in ipairs(when) do self.named[bit] = true end
  cells[1][1] = Set.powered(cells[1][1], when)
end

-- the dots of the qubits that control an operation
function Bits:controls(op)
  local out = {}
  local function add(controls, dot)
    for _, q in ipairs(controls) do
      local bit = self.on[q]
      if bit and not (bit.name and bit.sharp and dot == '\\bullet' and #(op.when or {}) == 0) then
        S.fail('in a picture a dot behind a measurement is its bit, but the qubit  %s  is meant', q)
      end
      out[#out + 1] = { dot, { q } }
    end
  end
  add(op.open, '\\circ')
  add(op.controls, '\\bullet')
  local bits = 0
  for _, q in ipairs(op.controls) do bits = bits + (self.on[q] and 1 or 0) end
  if bits > 1 then S.fail 'in a picture a gate does not wait for the product of two bits' end
  return out
end

-- what is on the wires behind an operation
function Bits:pass(op)
  local bit = op.bit or op.gate == 'measure' and ''
  if op.when and self.written[bit] then
    S.fail('in a picture nothing says that the bit  %s  keeps its value if it is not measured', bit)
  end
  if bit then self.written[bit] = true end
  for _, there in pairs(self.on) do if there.name == bit then there.name = nil end end
  local controls = S.set(table.concat(op.controls, ' '))
  for _, q in ipairs(Program.touched(op)) do
    if not controls[tostring(q)] then self.on[q] = nil end
  end
  if op.gate == 'measure' and #op.on == 1 then
    local sharp = op.pauli == 'Z' and not op.minus and not op.when and #op.args == 0
    self.on[op.on[1]] = { name = bit, sharp = sharp }
  end
end

local function write_cells(op, bits)
  local cells = (WRITE[op.gate] or write_gate)(op, bits)
  if op.gate == 'reset' and op.when then S.fail 'in a picture no state waits for a bit' end
  if op.bit and bits.named[op.bit] then
    local text = cells[1][1]
    local says = 'bit=' .. Read.itself(op.bit)
    cells[1][1] = text:match '^{(.*)}$' and '{' .. text:sub(2, -2) .. ', ' .. says .. '}' or cell(text, says)
  end
  local out = bits:controls(op)
  table.move(bits:wait(op, cells) or {}, 1, 1, #out + 1, out)
  bits:pass(op)
  return table.move(cells, 1, #cells, #out + 1, out)
end

-- ---------------------------------------------------------------- the text of a picture
-- the names of the wires
function Program:wires()
  local out, seen = {}, {}
  for q, name in ipairs(self.qubits) do
    local key = S.key(S.label(name))
    if key == '{}' or seen[key] then S.fail 'in a picture every qubit has a name, and no other has it' end
    if S.is_vector(name) then S.fail('in a picture a wire that begins with  %s  is in this state', name) end
    out[q], seen[key] = Read.itself(name), true
  end
  return out
end

-- the lines of its body;  wires  are their names, and  named  has the bits that some power calls, see Bits
function Program:lines(wires, named)
  local lines, line, bits = {}, {}, Bits.new(named, self:given(), Angle.exact(self:angles()))
  for _, op in ipairs(self) do
    if op.gate == 'barrier' then
      if #line > 0 then lines[#lines + 1], line = table.concat(line, '; '), {} end
    else
      local text = {}
      for k, c in ipairs(write_cells(op, bits)) do
        local names = {}
        for i, q in ipairs(c[2]) do names[i] = wires[q] end
        text[k] = c[1] .. '(' .. table.concat(names, ',') .. ')'
      end
      line[#line + 1] = table.concat(text, ' ')
    end
  end
  if #line > 0 then lines[#lines + 1] = table.concat(line, '; ') end
  return lines
end

-- the picture, as its command, options and body
function Program:picture()
  local wires, named, given = self:wires(), {}, {}
  self:lines(wires, named)                         -- first the powers, which stand behind the measurements
  for k, bit in ipairs(self:given()) do given[k] = Read.itself(bit) end
  local bits = #given > 0 and ', bits={' .. table.concat(given, ', ') .. '}' or ''
  return { command = '\\gates', opt = 'wires={' .. table.concat(wires, ', ') .. '}' .. bits,
           body = table.concat(self:lines(wires, named), ' \\\\\n  ') }
end

return Program
