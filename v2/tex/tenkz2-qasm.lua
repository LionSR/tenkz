-- tenkz2, OpenQASM: programs are read from versions 2 and 3 and written in version 3.
--
-- Read: qubits and bits, gates with  ctrl  negctrl  inv , measure, reset, barrier, and  if  on one bit.
-- A gate that the file defines is drawn as one gate with its name; one that has a name of gateset is that
-- gate, so  rzz  and  ccz  look like it.  Loops and functions are refused.
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Program = require_tenkz 'program'
local Qasm = {}

-- ---------------------------------------------------------------- statements
local function trim(s) return S.trim((s:gsub('%s+', ' '))) end

-- the parts of a list between commas; a bracket stays together
local function list(s)
  local out, depth, from = {}, 0, 1
  for i, c in s:gmatch '()([%[%](),])' do
    if c == ',' and depth == 0 then
      out[#out + 1], from = trim(s:sub(from, i - 1)), i + 1
    elseif c ~= ',' then depth = depth + ((c == '(' or c == '[') and 1 or -1) end
  end
  if s:find('%S', from) then out[#out + 1] = trim(s:sub(from)) end
  return out
end

-- Every statement with the text of its block, if it has one:  visit(head, block)
local function statements(src, visit)
  local i = 1
  while src:find('%S', i) do
    local stop = src:find('[;{]', i) or S.fail('OpenQASM: a ; is missing behind  %s', trim(src:sub(i)))
    local head, block, last = src:sub(i, stop - 1), nil, stop
    if src:sub(stop, stop) == '{' then
      block, last = src:match('^(%b{})()', stop)
      if not block then S.fail('OpenQASM: a { is not closed behind  %s', trim(head)) end
      last = last - 1
    end
    if head:find '%S' then visit(trim(head), block and block:sub(2, -2)) end
    i = last + 1
  end
end

-- ---------------------------------------------------------------- reading
--   reader   .program
--            .register[name]   { first, size }, its qubits
--            .bits[name]       the number of bits in it, or false if it is one bit
--            .when             the bits of the  if  around a statement
local Reader = {}
Reader.__index = Reader

function Reader.new() return setmetatable({ program = Program.new(), register = {}, bits = {} }, Reader) end

local function name_of(register, k)
  local text = register:gsub('_', '\\_')
  text = #register > 1 and '\\mathrm{' .. text .. '}' or text
  return k and Angle.indexed(text, k) or text
end

function Reader:declare(name, size)
  local qubits = self.program.qubits
  self.register[name] = { #qubits + 1, size or 1 }
  if not size then qubits[#qubits + 1] = name_of(name) end
  for k = 0, (size or 0) - 1 do qubits[#qubits + 1] = name_of(name, k) end
end

--  q  ->  all its qubits,  q[2]  ->  one,  q[0:3]  ->  some; the second value says if it is one
local function indexed(text, size, out)
  local index = text:match '^[%w_]+%s*%[(.*)%]$'
  if not index then
    for k = 0, size - 1 do out(k) end
    return false
  end
  local a, b = index:match '^%s*(%d+)%s*:%s*(%d+)%s*$'
  a = a or index:match '^%s*(%-?%d+)%s*$' or S.fail('OpenQASM: the index  %s  is no number', index)
  for k = tonumber(a), tonumber(b or a) do out(k % size) end
  return b == nil
end

function Reader:qubits(text)
  local register, out = self.register[text:match '^[%w_]+'], {}
  if not register then S.fail('OpenQASM: there is no qubit  %s', text) end
  local one = indexed(text, register[2], function(k) out[#out + 1] = register[1] + k end)
  return out, one or register[2] == 1
end

function Reader:bits_of(text)
  local name = text:match '^[%w_]+'
  local size, out = self.bits[name], {}
  if size == nil then S.fail('OpenQASM: there is no bit  %s', text) end
  if not size then return { name_of(name) } end
  indexed(text, size, function(k) out[#out + 1] = name_of(name, k) end)
  return out
end

-- a gate on whole registers is one for each of their qubits
local function broadcast(operands, visit)
  local many = 1
  for _, o in ipairs(operands) do many = math.max(many, #o) end
  for k = 1, many do
    local on = {}
    for i, o in ipairs(operands) do
      on[i] = o[k] or #o == 1 and o[1] or S.fail 'OpenQASM: registers of different size'
    end
    visit(on)
  end
end

--  ctrl(2) @ inv @ rz  ->  the rest and what stands before it
local INVERSE = { s = 'sdg', t = 'tdg', sx = 'sxdg', sdg = 's', tdg = 't', sxdg = 'sx' }
local SELF = {}
for name in ('id x y z h swap'):gmatch '%a+' do SELF[name] = true end

local function inverse(op)
  local known = INVERSE[op.gate] or SELF[op.gate] and op.gate
  if known then op.gate = known
  elseif op.gate:match '^r%a+$' or op.gate == 'p' then op.args[1] = '-(' .. op.args[1] .. ')'
  else S.fail('OpenQASM:  inv @ %s  has no name', op.gate) end
end

local function modifiers(text, op)
  local signs = {}
  while true do
    local word, count, rest = text:match '^(%a+)%s*(%b())%s*@%s*(.*)$'
    if not word then word, rest = text:match '^(%a+)%s*@%s*(.*)$' end
    if not word then return text, signs end
    if word == 'inv' then op.inverse = not op.inverse
    elseif word == 'ctrl' or word == 'negctrl' then
      for _ = 1, tonumber((count or '(1)'):sub(2, -2)) or 1 do signs[#signs + 1] = word end
    else S.fail('OpenQASM: the modifier  %s  cannot be drawn', word) end
    text = rest
  end
end

function Reader:gate(text)
  local op = { args = {} }
  local rest, signs = modifiers(text, op)
  local name, behind = rest:match '^([%a_][%w_]*)%s*(.*)$'
  if not name then S.fail('OpenQASM: cannot read  %s', text) end
  local args = behind:match '^%b()'
  if args then op.args, behind = list(args:sub(2, -2)), behind:sub(#args + 1) end
  local base, controls = name, 0
  local own = self.program:own(name)
  if not own then base, controls = Set.split(name) end
  op.gate = base
  if name == 'u2' then op.gate = 'u'; table.insert(op.args, 1, 'pi/2') end
  if op.inverse then inverse(op) end
  for _ = 1, controls do signs[#signs + 1] = 'ctrl' end
  local operands = {}
  for i, q in ipairs(list(behind)) do operands[i] = self:qubits(q) end
  if #operands == 0 then S.fail('OpenQASM: cannot read  %s', text) end
  local known = own and { args = #own.args, qubits = #own.qubits } or Set.named[base]
    or S.fail('OpenQASM: there is no gate  %s', name)
  if #operands ~= #signs + known.qubits or #op.args ~= known.args then
    S.fail('OpenQASM: %s has %d arguments and %d qubits, not as in  %s', name, known.args,
           known.qubits + controls, text)
  end
  broadcast(operands, function(on)
    local one = { gate = op.gate, args = op.args, controls = {}, open = {}, on = {}, when = self.when }
    for i, q in ipairs(on) do
      table.insert(signs[i] == 'ctrl' and one.controls or signs[i] and one.open or one.on, q)
    end
    self.program:add(one)
  end)
end

function Reader:measure(qubits, bits)
  bits = bits and self:bits_of(bits) or {}
  for k, q in ipairs((self:qubits(qubits))) do
    self.program:add { gate = 'measure', pauli = 'Z', on = { q }, bit = bits[k], when = self.when }
  end
end

--  if (c[1] == 1) { ... }
function Reader:condition(text, block)
  local bit, is = text:match '^(.-)%s*==%s*(%w+)$'
  local bits = self:bits_of(bit or text)
  if #bits > 1 or is and is ~= '1' and is ~= 'true' then
    S.fail('OpenQASM: only a condition that one bit is 1 can be drawn, not  if (%s)', text)
  end
  local outer = self.when
  self.when = bits
  self:block(block)
  self.when = outer
end

local WORD = {}
local function nothing() end
WORD.OPENQASM, WORD.include, WORD.input, WORD.global = nothing, nothing, nothing, nothing

function WORD.qreg(self, rest)
  local name, size = rest:match '^([%w_]+)%s*%[(%d+)%]$'
  self:declare(name, tonumber(size))
end
function WORD.creg(self, rest)
  local name, size = rest:match '^([%w_]+)%s*%[(%d+)%]$'
  self.bits[name] = tonumber(size)
end
function WORD.qubit(self, rest)
  local size, name = rest:match '^%[%s*(%d+)%s*%]%s*([%w_]+)$'
  self:declare(name or rest, tonumber(size))
end
function WORD.bit(self, rest)
  local size, name, value = rest:match '^%[?%s*(%d*)%s*%]?%s*([%w_]+)%s*=?%s*(.*)$'
  self.bits[name] = tonumber(size) or false
  local measured = value:match '^measure%s+(.*)$'
  if measured then self:measure(measured, name) end
end
function WORD.barrier(self) self.program:add { gate = 'barrier' } end
function WORD.reset(self, rest)
  for _, q in ipairs((self:qubits(rest))) do
    self.program:add { gate = 'reset', pauli = 'Z', on = { q }, when = self.when }
  end
end
function WORD.measure(self, rest)
  local qubits, bits = rest:match '^(.-)%s*%->%s*(.*)$'
  self:measure(qubits or rest, bits)
end
for word in ('else for while def defcal cal opaque extern switch return box delay let gphase'):gmatch '%a+' do
  WORD[word] = function() S.fail('OpenQASM: a circuit with  %s  cannot be drawn', word) end
end

--  gate foo(t) a, b { ... }  : a program of its own
function Reader:define(text, block)
  local name, args, qubits = text:match '^([%w_]+)%s*(%b())%s*(.*)$'
  if not name then name, qubits = text:match '^([%w_]+)%s*(.*)$' end
  args, qubits = args and list(args:sub(2, -2)) or {}, list(qubits)
  local known, size = Set.size(name)
  if known == #args and size == #qubits then return end
  if known then S.fail('OpenQASM: %s is the name of another gate', name) end
  local gate = Reader.new()
  gate.program.gates, gate.program.name, gate.program.args = self.program.gates, name, args
  for _, q in ipairs(qubits) do gate:declare(q) end
  gate:block(block)
  gate.program.gates = {}
  table.insert(self.program.gates, gate.program)
end

function Reader:block(src)
  statements(src, function(head, block)
    local word, rest = head:match '^([%a_][%w_]*)%s*(.*)$'
    local bit, measured = head:match '^(.-)%s*=%s*measure%s+(.*)$'
    if bit and word ~= 'bit' then self:measure(measured, bit)
    elseif word == 'gate' then self:define(rest, block)
    elseif word == 'if' then
      local condition = rest:match '^%b()'
      self:condition(trim(condition:sub(2, -2)), block or rest:sub(#condition + 1) .. ';')
    elseif WORD[word] then WORD[word](self, rest)
    else self:gate(head) end
  end)
end

function Qasm.read(src)
  local self = Reader.new()
  self:block((src:gsub('//[^\n]*', ''):gsub('/%*.-%*/', '')))
  return self.program
end

-- ---------------------------------------------------------------- writing
local BEFORE = { X = { 'h' }, Y = { 'sdg', 'h' }, Z = {} }         -- from this basis to that of Z
local AFTER = { X = { 'h' }, Y = { 'h', 's' }, Z = {} }

-- what stdgates.inc has; everything else is written with  ctrl @  or by its steps
local STANDARD = {}
for name in ([[id x y z h s sdg t tdg sx p rx ry rz swap cx cy cz ch cp crx cry crz ccx
  cswap]]):gmatch '%a+' do STANDARD[name] = true end

local function name_with_controls(op, known)
  local name = #op.open == 0 and Set.join(op.gate, #op.controls)
  if STANDARD[name] then return name end
  if not known and not op.gate:find '^[%a_][%w_]*$' then S.fail('OpenQASM has no gate  %s', op.gate) end
  return ('ctrl @ '):rep(#op.controls) .. ('negctrl @ '):rep(#op.open) .. (op.gate == 'u' and 'U' or op.gate)
end

-- the lines of one gate on its qubits;  q  gives their names
local function write_gate(op, q, line)
  local on, known = {}, Set.named[op.gate]
  for i, k in ipairs(Program.touched(op)) do on[i] = q(k) end
  if not (known and known.steps) then
    local args = #op.args > 0 and '(' .. table.concat(op.args, ', ') .. ')' or ''
    return line(name_with_controls(op, known) .. args .. ' ' .. table.concat(on, ', '))
  end
  if #on > known.qubits then S.fail('OpenQASM has no name for  %s  with controls', op.gate) end
  for step in known.steps:gmatch '[^;]+' do
    local gate, qubits = step:match '^%s*(%S+)%s+(.-)%s*$'
    gate = gate:gsub('#(%d)', function(n) return op.args[tonumber(n)] end)
    line(gate .. ' ' .. qubits:gsub('%s+', ', '):gsub('%d', function(n) return on[tonumber(n)] end))
  end
end

local WRITE = {}
function WRITE.barrier(_, _, line) line 'barrier q' end
function WRITE.reset(op, q, line)
  line('reset ' .. q(op.on[1]))
  for _, g in ipairs(AFTER[op.pauli]) do line(g .. ' ' .. q(op.on[1])) end
end
function WRITE.noise(op) S.fail('OpenQASM has no noise, but there is  %s', op.kind) end

-- A product is measured by turning every factor into Z and adding the parities on the last qubit; then all
-- this is undone.
function WRITE.measure(op, q, line, bit)
  if #op.args > 0 then S.fail 'OpenQASM has no measurement that errs' end
  local last, undo = q(op.on[#op.on]), {}
  local function both(gate, back) line(gate); table.insert(undo, 1, back) end
  for k, on in ipairs(op.on) do
    for _, g in ipairs(BEFORE[op.pauli:sub(k, k)]) do
      both(g .. ' ' .. q(on), (g == 'sdg' and 's' or g) .. ' ' .. q(on))
    end
  end
  for k = 1, #op.on - 1 do
    local cx = 'cx ' .. q(op.on[k]) .. ', ' .. last
    both(cx, cx)
  end
  if op.minus then both('x ' .. last, 'x ' .. last) end
  line(bit(op) .. ' = measure ' .. last)
  for _, step in ipairs(undo) do line(step) end
end

-- the definition of a gate of its own
local function write_definition(gate)
  local out, names = {}, {}
  local function q(k) return 'q' .. k end
  for k in ipairs(gate.qubits) do names[k] = q(k) end
  for _, op in ipairs(gate) do write_gate(op, q, function(s) out[#out + 1] = '  ' .. s .. ';\n' end) end
  local args = #gate.args > 0 and '(' .. table.concat(gate.args, ', ') .. ')' or ''
  return ('gate %s%s %s {\n%s}\n'):format(gate.name, args, table.concat(names, ', '), table.concat(out))
end

local HEAD = 'OPENQASM 3.0;\ninclude "stdgates.inc";\n'
function Qasm.write(program)
  local out, bits, place = {}, 0, {}
  local function q(k) return 'q[' .. k - 1 .. ']' end
  local function bit(op)
    bits = bits + 1
    if op.bit then place[op.bit] = bits - 1 end
    return 'c[' .. bits - 1 .. ']'
  end
  for _, op in ipairs(program) do
    local first = #out + 1
    local function line(s) out[#out + 1] = s .. ';' end
    (WRITE[op.gate] or write_gate)(op, q, line, bit)
    if op.when then
      local sum = {}
      for i, b in ipairs(op.when) do
        sum[i] = 'c[' .. (place[b] or S.fail('nothing measures the bit  %s', b)) .. ']'
      end
      out[first] = 'if (' .. table.concat(sum, ' ^ ') .. ') { ' .. table.concat(out, ' ', first) .. ' }'
      for k = #out, first + 1, -1 do out[k] = nil end
    end
  end
  local names = {}
  for k, name in ipairs(program.qubits) do names[k] = ('// %s  %s\n'):format(q(k), name) end
  local gates = {}
  for k, gate in ipairs(program.gates) do gates[k] = write_definition(gate) end
  return HEAD .. table.concat(gates) .. ('qubit[%d] q;\n'):format(#program.qubits)
    .. (bits > 0 and ('bit[%d] c;\n'):format(bits) or '') .. table.concat(names)
    .. table.concat(out, '\n') .. '\n'
end

return Qasm
