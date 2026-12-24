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
--              .args          its arguments in the words of arithmetic, see angle
--              .on            its qubits
--              .controls .open   qubits that control it if they are 1, if they are 0
--              .when          bits, whose sum controls it
--              .pauli         what a measurement measures and in which basis a reset is, one letter for each
--                             qubit; .minus : with a sign
--              .bit           the name of the bit that a measurement writes
--              .kind          the name of the noise in Stim
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Program = {}
Program.__index = Program

-- an empty one
function Program.new()
  return setmetatable({ qubits = {}, parities = {}, gates = {}, places = {} }, Program)
end

-- one more operation; what it does not say is empty
function Program:add(op)
  op.on, op.args = op.on or {}, op.args or {}
  op.controls, op.open = op.controls or {}, op.open or {}
  self[#self + 1] = op
  return op
end

-- all qubits that an operation touches, the controls first
function Program.touched(op)
  local out = table.move(op.controls, 1, #op.controls, 1, {})
  table.move(op.open, 1, #op.open, #out + 1, out)
  return table.move(op.on, 1, #op.on, #out + 1, out)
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
      for k, name in ipairs(gate.args) do value[name] = '(' .. op.args[k] .. ')' end
      carry_out(gate, gates, function(inner)
        local one = {}
        for k, x in pairs(inner) do one[k] = x end
        one.when, one.args, one.on = op.when, {}, {}
        for k, a in ipairs(inner.args) do one.args[k] = a:gsub('[%a_][%w_]*', value) end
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
local KET = { X = '|+\\rangle', Y = '|{+i}\\rangle', Z = '|0\\rangle' }

local function cell(text, options) return options and ('{%s : %s}'):format(text, options) or text end
local function noise(op) return #op.args > 0 and 'noise=' .. table.concat(op.args, '/') or nil end

-- the cells of an operation in the words of  \gates , without its controls:  { text, qubits }
local WRITE = {}

function WRITE.measure(op)
  if #op.on == 1 and not op.minus then
    return { { cell(op.pauli == 'Z' and '\\meter' or 'M_' .. op.pauli, noise(op)), op.on } }
  end
  local out = {}
  for k, q in ipairs(op.on) do
    local options = 'pauli' .. (k == 1 and noise(op) and ', ' .. noise(op) or '')
    out[k] = { cell((k == 1 and op.minus and '-' or '') .. op.pauli:sub(k, k), options), { q } }
  end
  return out
end

function WRITE.reset(op) return { { KET[op.pauli], op.on } } end

function WRITE.noise(op)
  local out = {}
  for k, q in ipairs(op.on) do
    local letter = op.kind:match '^([XYZ])_ERROR$' or op.kind:sub(1, 1)
    out[k] = { cell('\\mathcal ' .. letter, 'fault' .. (noise(op) and ', ' .. noise(op) or '')), { q } }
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

local function write_gate(op)
  local controlled = #op.controls + #op.open > 0
  if op.gate == 'x' and controlled then return { { '\\oplus', op.on } } end
  if op.gate == 'z' and #op.controls > 0 then return { { '\\bullet', op.on } } end
  local args = {}
  for k, a in ipairs(op.args) do args[k] = Angle.tex(a) end
  local out, known, on = {}, Set.named[op.gate], op.on
  if known and not known.ordered then              -- its qubits play the same part
    on = { table.unpack(on) }
    table.sort(on)
  end
  if is_one_box(op, on) then return { { Set.label(op.gate, args), on } } end
  for k, q in ipairs(on) do out[k] = { Set.label(op.gate, args, k), { q } } end
  return out
end

-- The bits that decide about it: a dot on the wire of a bit that is still there, else a power.  .wire
-- are the wires of the bits, .named the bits in powers, whose measurement has to say its name.
local function write_bits(op, cells, bits)
  local rest, dots = {}, {}
  local first, last = math.min(table.unpack(op.on)), math.max(table.unpack(op.on))
  for _, bit in ipairs(op.when or {}) do
    local wire = bits.wire[bit]
    if wire and (wire < first or last < wire) then dots[#dots + 1] = { '\\bullet', { wire } }
    else rest[#rest + 1], bits.named[bit] = bit, true end
  end
  if #rest > 0 then cells[1][1] = cells[1][1] .. '^{' .. table.concat(rest, '+') .. '}' end
  table.move(cells, 1, #cells, #dots + 1)
  table.move(dots, 1, #dots, 1, cells)
end

local function write_cells(op, bits)
  local waits = #(op.when or {}) > 0 and op.gate == 'x' and #op.controls + #op.open == 0
  local cells = waits and { { 'X', op.on } } or (WRITE[op.gate] or write_gate)(op)
  if op.bit and bits.named[op.bit] then
    local text = cells[1][1]
    cells[1][1] = text:match '^{(.*)}$' and '{' .. text:sub(2, -2) .. ', bit=' .. op.bit .. '}'
      or cell(text, 'bit=' .. op.bit)
  end
  write_bits(op, cells, bits)
  for k, q in ipairs(op.controls) do table.insert(cells, k, { '\\bullet', { q } }) end
  for k, q in ipairs(op.open) do table.insert(cells, k, { '\\circ', { q } }) end
  -- the bits that are still on their wires after it
  for _, q in ipairs(Program.touched(op)) do
    for bit, wire in pairs(bits.wire) do if wire == q then bits.wire[bit] = nil end end
  end
  if op.gate == 'measure' and #op.on == 1 and op.bit then bits.wire[op.bit] = op.on[1] end
  return cells
end

-- ---------------------------------------------------------------- the text of a picture
function Program:lines(named)
  local lines, line, bits = {}, {}, { wire = {}, named = named }
  for _, op in ipairs(self) do
    if op.gate == 'barrier' then
      if #line > 0 then lines[#lines + 1], line = table.concat(line, '; '), {} end
    else
      local text = {}
      for k, c in ipairs(write_cells(op, bits)) do
        local names = {}
        for i, q in ipairs(c[2]) do names[i] = self.qubits[q] end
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
  local named = {}
  self:lines(named)                                -- first the powers, which stand behind the measurements
  return { command = '\\gates', opt = 'wires={' .. table.concat(self.qubits, ', ') .. '}',
           body = table.concat(self:lines(named), ' \\\\\n  ') }
end

return Program
