-- tenkz2, moments: a program as a  MomentCircuit  of FTQCLean, about which Lean proves theorems.
--
-- FTQCLean has the gates H, S, CNOT, CZ and Pauli operators, and measures products of Pauli operators.  Every
-- other Clifford gate becomes these, up to a phase.  An operation stands in the first moment in which its
-- qubits are free, so the operations of a moment do not touch each other; they are in the order of qubits.
local S = require_tenkz 'syntax'
local Set = require_tenkz 'gateset'
local Program = require_tenkz 'program'
local Moments = {}

-- in the words of Lean; every other gate is made of these
local GATE = { h = '.H %d', s = '.S %d', x = '.pauli (Pauli.X %d)', y = '.pauli (Pauli.Y %d)',
               z = '.pauli (Pauli.Z %d)', id = '.pauli 1',
               cx = '.CNOT %d %d (by decide)', cz = '.CZ %d %d (by decide)' }
local MADE = { sdg = 'z 1; s 1', sx = 'h 1; s 1; h 1', cy = 'sdg 2; cx 1 2; s 2',
               swap = 'cx 1 2; cx 2 1; cx 1 2' }

--   writer   .free[q]    the first moment in which a qubit is free;  .from  is that for all of them
--            [moment]    its operations:  { .text .bit .top } , with its outcome and its first qubit
local Writer = {}
Writer.__index = Writer

function Writer:put(on, text, bit)
  local t = self.from
  for _, q in ipairs(on) do t = math.max(t, self.free[q] or 1) end
  for _, q in ipairs(on) do self.free[q] = t + 1 end
  self[t] = self[t] or {}
  table.insert(self[t], { text = text, bit = bit, top = math.min(table.unpack(on)) })
end

-- a gate on qubits, by its name with the controls in it
function Writer:gate(name, args, on)
  name, args = Set.turn(name, args)
  if GATE[name] then
    local places = {}
    for k, q in ipairs(on) do places[k] = q - 1 end
    return self:put(on, ('.gate (' .. GATE[name] .. ')'):format(table.unpack(places)))
  end
  local steps = MADE[name] and Set.read_steps(MADE[name], args) or Set.steps(name, args)
  if not steps then S.fail('FTQCLean has only Clifford gates, not  %s', Set.label(name, args)) end
  for _, step in ipairs(steps) do
    local qubits = {}
    for k, q in ipairs(step[3]) do qubits[k] = on[q] end
    self:gate(step[1], step[2], qubits)
  end
end

local WRITE = {}
function WRITE.barrier(self) self.from = #self + 1 end
function WRITE.reset() S.fail 'a circuit of FTQCLean does not prepare qubits' end
function WRITE.noise(_, op) S.fail('a circuit of FTQCLean has no noise, but there is  %s', op.kind) end
function WRITE.measure(self, op)
  if #op.args > 0 then S.fail 'a measurement of FTQCLean does not err' end
  local product = {}
  for k, q in ipairs(op.on) do product[k] = ('Pauli.%s %d'):format(op.pauli:sub(k, k), q - 1) end
  product = table.concat(product, ' * ')
  if op.minus then product = '-(' .. product .. ')' end
  self:put(op.on, '.mpp (' .. product .. ')', op.bit)
end

local function write_gate(self, op)
  local name = #op.open == 0 and Set.join(op.gate, #op.controls)
  if not name then S.fail('FTQCLean has no gate  %s', Program.name(op)) end
  self:gate(name, op.args, Program.touched(op))
end

-- the definition of a circuit with this name
function Moments.write(program, name)
  program = program:plain()
  local self = setmetatable({ free = {}, from = 1 }, Writer)
  for _, op in ipairs(program) do
    if op.when then S.fail('nothing in FTQCLean waits for a bit, but  %s  does', op.gate) end
    (WRITE[op.gate] or write_gate)(self, op)
  end
  local lines, bits, about = {}, {}, 'The qubits are `' .. table.concat(program.qubits, '`, `') .. '`'
  for t, moment in ipairs(self) do
    table.sort(moment, function(a, b) return a.top < b.top end)
    local texts = {}
    for k, op in ipairs(moment) do texts[k], bits[#bits + 1] = op.text, op.bit end
    lines[t] = '[' .. table.concat(texts, ',\n     ') .. ']'
  end
  if #bits > 0 then about = about .. ' and the outcomes `' .. table.concat(bits, '`, `') .. '`' end
  for _, p in ipairs(program.parities) do
    about = about .. (';\n%s is the sum of `%s`'):format(p.name, table.concat(p.of, '`, `'))
  end
  return ('/-- %s. -/\ndef %s : MomentCircuit (Fin %d) :=\n  [ %s ]\n'):format(about, name, #program.qubits,
    table.concat(lines, ',\n    '))
end

-- what stands before the circuits in a file
Moments.HEAD = 'import FTQCLean.Machine.Schedule\n\n/-! Circuits, written by `tn to lean`. -/\n'

return Moments
