-- tenkz2, Stim: circuits of Clifford gates, measurements and noise are read and written.
-- REPEAT is carried out, and the detectors stand at the end, where they say the same.
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Notation = require_tenkz 'notation'
local Program = require_tenkz 'program'
local Stim = {}

-- ---------------------------------------------------------------- reading
local OTHER = { CNOT = 'CX', ZCX = 'CX', ZCY = 'CY', ZCZ = 'CZ', SQRT_Z = 'S', SQRT_Z_DAG = 'S_DAG',
                H_XZ = 'H', MZ = 'M', RZ = 'R', MRZ = 'MR', SWAPCZ = 'CZSWAP', CORRELATED_ERROR = 'E' }
local CONTROLLED = { CX = 'x', CY = 'y', CZ = 'z' }
local BACKWARDS = { XCZ = 'CX', YCZ = 'CY', YCX = 'XCY', SWAPCX = 'CXSWAP' }    -- on qubits  b a

--   reader   .program
--            .qubit[index]    the number of a qubit of Stim
--            .records         the operations that wrote a bit, in order
--            .shift           what SHIFT_COORDS has added
local Reader = {}
Reader.__index = Reader

-- the qubit of a target, and if there is a  !  in front of it
function Reader:signed(target)
  local sign, index = target:match '^(!?)(%d+)$'
  return self.qubit[tonumber(index)] or S.fail('Stim: %s  is no qubit', target), sign == '!'
end

function Reader:on(target)
  local q, minus = self:signed(target)
  return minus and S.fail('Stim: %s  is no qubit', target) or q
end

function Reader:record(target)
  local back = target:match '^rec%[%-(%d+)%]$' or S.fail('Stim: %s  cannot be drawn', target)
  return self.records[#self.records + 1 - tonumber(back)] or S.fail('Stim: there is no  %s', target)
end

local SWEEP = '\\mathrm{sweep}'
local function is_bit(target) return target:find '^%l+%[' end

-- the bit of a target,  rec[-2]  or  sweep[3] , which is given from outside
function Reader:bit(target)
  local k = target:match '^sweep%[(%d+)%]$'
  return k and Angle.indexed(SWEEP, tonumber(k)) or self:record(target).bit
end

-- one more operation that writes a bit
function Reader:write(op)
  op.bit = Angle.indexed('m', #self.records + 1)
  self.records[#self.records + 1] = self.program:add(op)
end

function Reader:measure(pauli, on, args, minus)
  self:write { gate = 'measure', pauli = pauli, on = on, args = args, minus = minus or nil }
end

local function each_pair(targets, visit)
  if #targets % 2 > 0 then S.fail('Stim: a gate on two qubits has %d targets', #targets) end
  for k = 1, #targets, 2 do visit(targets[k], targets[k + 1]) end
end

function Reader:controlled(gate, control, target)
  if gate == 'z' and is_bit(target) then control, target = target, control end
  if is_bit(control) then
    self.program:add { gate = gate, on = { self:on(target) }, when = { self:bit(control) } }
  else self.program:add { gate = gate, on = { self:on(target) }, controls = { self:on(control) } } end
end

-- X1*!Z2  ->  XZ , { 1, 2 } , true
function Reader:product(target)
  local pauli, on, minus = '', {}, false
  for _, factor in ipairs(S.split(target, '*')) do
    local sign, letter, index = factor:match '^(!?)([XYZ])(%d+)$'
    if not sign then S.fail('Stim: %s  is no product of Pauli operators', target) end
    pauli, on[#on + 1] = pauli .. letter, self:on(index)
    if sign == '!' then minus = not minus end
  end
  return pauli, on, minus
end

local DO = {}
local function no_target(name, targets)
  if #targets > 0 then S.fail('Stim: %s  does nothing to  %s', name, targets[1]) end
end
function DO.TICK(self, _, targets)
  no_target('TICK', targets)
  self.program:add { gate = 'barrier' }
end
function DO.SHIFT_COORDS(self, args, targets)
  no_target('SHIFT_COORDS', targets)
  for k, x in ipairs(args) do self.shift[k] = (self.shift[k] or 0) + tonumber(x) end
end
function DO.MPP(self, args, targets)
  for _, t in ipairs(targets) do
    local pauli, on, minus = self:product(t)
    self:measure(pauli, on, args, minus)
  end
end
function DO.E(self, args, targets)
  local pauli, on, minus = self:product(table.concat(targets, '*'))
  if minus then S.fail 'Stim: an error has no sign' end
  self.program:add { gate = 'noise', kind = 'E ' .. pauli, args = args, on = on }
end

-- a parity of measured bits:  D0  or  L0
local function parity(self, name, args, targets)
  local at, of = {}, {}
  for k, x in ipairs(args) do at[k] = ('%g'):format(tonumber(x) + (self.shift[k] or 0)) end
  for k, t in ipairs(targets) do of[k] = self:record(t).bit end
  table.insert(self.program.parities, { name = name, of = of, at = at })
end
function DO.DETECTOR(self, args, targets)
  self.detectors = self.detectors + 1
  parity(self, 'D' .. self.detectors - 1, args, targets)
end
function DO.QUBIT_COORDS(self, args, targets)
  for _, t in ipairs(targets) do
    local at = {}
    for k, x in ipairs(args) do at[k] = tostring(tonumber(x) + (self.shift[k] or 0)) end
    self.program.places[self.program.qubits[self:on(t)]] = at
  end
end
function DO.OBSERVABLE_INCLUDE(self, args, targets) parity(self, 'L' .. args[1], {}, targets) end

--  M MX MY R RX RY MR MRX MRY , and MXX MYY MZZ on pairs
function Reader:basis(name, args, targets)
  local measures, prepares, letters = name:match '^(M?)(R?)([XYZ]*)$'
  if not measures or measures .. prepares == '' then return false end
  if #letters == 2 then
    each_pair(targets, function(a, b)
      local p, minus = self:signed(a)
      local q, other = self:signed(b)
      self:measure(letters, { p, q }, args, minus ~= other)
    end)
    return true
  end
  for _, t in ipairs(targets) do
    local pauli, q, minus = letters == '' and 'Z' or letters, self:signed(t)
    if measures ~= '' then self:measure(pauli, { q }, args, minus)
    elseif minus then S.fail('Stim: %s  is no qubit', t) end
    if prepares ~= '' then self.program:add { gate = 'reset', pauli = pauli, on = { q } } end
  end
  return true
end

-- how many arguments an instruction has, at least and at most
local ANY = math.huge
local ARGS = { E = { 1, 1 }, OBSERVABLE_INCLUDE = { 1, 1 }, DETECTOR = { 0, ANY }, QUBIT_COORDS = { 0, ANY },
               SHIFT_COORDS = { 0, ANY } }
local function check_args(name, args)
  local range, noise = ARGS[name] or { 0, name:find '^M' and 1 or 0 }, Notation.noise[name]
  if noise then range = { noise.args or 0, noise.args or ANY } end
  if #args < range[1] or #args > range[2] then S.fail('Stim: %s  has %d arguments', name, #args) end
end

function Reader:instruction(name, args, targets)
  name = OTHER[name] or name
  check_args(name, args)
  if BACKWARDS[name] then
    local pairs_of = {}
    each_pair(targets, function(a, b) table.move({ b, a }, 1, 2, #pairs_of + 1, pairs_of) end)
    name, targets = BACKWARDS[name], pairs_of
  end
  local known, controlled, noise = Set.stim[name], CONTROLLED[name], Notation.noise[name]
  if DO[name] then DO[name](self, args, targets)
  elseif controlled then each_pair(targets, function(a, b) self:controlled(controlled, a, b) end)
  elseif self:basis(name, args, targets) then return
  elseif known or noise then
    local function add(...)
      local op = known and { gate = known.name } or { gate = 'noise', kind = name, args = args }
      op.on = {}
      for k, t in ipairs { ... } do op.on[k] = self:on(t) end
      if Notation.is_heralded(name) then self:write(op) else self.program:add(op) end
    end
    if noise and noise.qubits == 2 or known and known.qubits == 2 then each_pair(targets, add)
    else for _, t in ipairs(targets) do add(t) end end
  else S.fail('Stim: the instruction  %s  cannot be drawn', name) end
end

-- visit(name, args, targets)  for every instruction, with REPEAT carried out
local LONG = 10000
local function instructions(lines, first, last, visit)
  local k = first
  while k <= last do
    local count = lines[k]:match '^REPEAT%S*%s+(%d+)%s*{$'
    if count then
      local depth, stop = 1, k
      while depth > 0 do
        stop = stop + 1
        if stop > last then S.fail 'Stim: a { is not closed' end
        depth = depth + (lines[stop]:find '{$' and 1 or lines[stop] == '}' and -1 or 0)
      end
      if tonumber(count) * (stop - k) > LONG then
        S.fail('Stim: REPEAT %s  is too long for a picture', count)
      end
      for _ = 1, tonumber(count) do instructions(lines, k + 1, stop - 1, visit) end
      k = stop
    else
      local name, rest = lines[k]:match '^([%a_][%w_]*)(.*)$'
      if not name then S.fail('Stim: cannot read  %s', lines[k]) end
      rest = rest:gsub('^%b[]', '')                -- a tag
      local text, targets = rest:match '^%(([^)]*)%)(.*)$'
      local args, list = S.list(text or ''), {}
      for _, x in ipairs(args) do
        if not x:find '^[%d.eE+-]+$' or not tonumber(x) then S.fail('Stim: %s  is no number', x) end
      end
      for t in (targets or rest):gsub('%s*%*%s*', '*'):gmatch '%S+' do list[#list + 1] = t end
      visit(name:upper(), args, list)
    end
    k = k + 1
  end
end

-- the program of a text of Stim
function Stim.read(src)
  local lines = {}
  for line in (src .. '\n'):gmatch '(.-)\r?\n' do
    line = S.trim((line:gsub('#.*', '')))
    if line ~= '' then lines[#lines + 1] = line end
  end
  local self = setmetatable({ program = Program.new(), qubit = {}, records = {}, shift = {},
                              detectors = 0 }, Reader)
  local seen, found = {}, {}
  instructions(lines, 1, #lines, function(name, _, targets)
    if name == 'SHIFT_COORDS' or name == 'MPAD' then return end
    for _, t in ipairs(targets) do for index in t:gsub('%a+%[[^%]]*%]', ''):gmatch '%d+' do
      if not seen[index] then seen[index], found[#found + 1] = true, tonumber(index) end
    end end
  end)
  table.sort(found)
  for k, index in ipairs(found) do self.qubit[index], self.program.qubits[k] = k, tostring(index) end
  instructions(lines, 1, #lines, function(...) self:instruction(...) end)
  return self.program
end

-- ---------------------------------------------------------------- writing
-- the name of a gate, and the factors in front of it, see turn
local function clifford(op)
  local name, _, phase = Set.turn(op.gate, op.args)
  local gate = Set.named[name]
  if not gate or not gate.stim then
    S.fail('Stim has only Clifford gates, not  %s', Set.label(op.gate, op.args))
  end
  return gate.stim, phase
end

--   writer   .names         the numbers of the qubits
--            .place[bit]    the number of the measurement that wrote it, or of the noise
--            .sweep[bit]    the number of a bit that is given from outside
--            .count         how many bits were written
local Writer = {}
Writer.__index = Writer

function Writer:line(head, targets)
  local last = self[#self]
  if last and last.head == head and head ~= 'TICK' then last.targets = last.targets .. ' ' .. targets
  else self[#self + 1] = { head = head, targets = targets } end
end

function Writer:targets(on)
  local out = {}
  for k, q in ipairs(on) do out[k] = self.names[q] end
  return table.concat(out, ' ')
end

function Writer:record(bit)
  local place = self.place[bit] or S.fail('nothing measures the bit  %s', bit)
  return 'rec[' .. place - self.count - 1 .. ']'
end

-- The bits from outside are numbered in order, if they are not called  sweep  with a number already.
function Writer:number(given)
  local plain = true
  local function number(bit)
    return bit:sub(1, #SWEEP) == SWEEP and bit:sub(#SWEEP + 1):match '^_{?(%d+)}?$'
  end
  for _, bit in ipairs(given) do plain = plain and number(bit) end
  for k, bit in ipairs(given) do self.sweep[bit] = plain and number(bit) or k - 1 end
end

-- what a gate waits for
function Writer:control(bit)
  return self.place[bit] and self:record(bit) or 'sweep[' .. self.sweep[bit] .. ']'
end

-- the name of an instruction with its arguments
local function head(name, args)
  for _, a in ipairs(args) do
    if not tonumber(a) then S.fail('Stim: the argument of  %s  is a number, not  %s', name, a) end
  end
  return #args > 0 and name .. '(' .. table.concat(args, ', ') .. ')' or name
end

-- one more measurement, or noise that is heralded
function Writer:write(bit)
  self.count = self.count + 1
  if bit then self.place[bit] = self.count end
end

local WRITE = {}
function WRITE.barrier(self) self:line('TICK', '') end
function WRITE.reset(self, op) self:line(op.pauli == 'Z' and 'R' or 'R' .. op.pauli, self:targets(op.on)) end
function WRITE.noise(self, op)
  if Notation.is_heralded(op.kind) then self:write(op.bit) end
  if op.kind:find '^E ' then
    local out = {}
    for k, q in ipairs(op.on) do out[k] = op.kind:sub(k + 2, k + 2) .. self.names[q] end
    self[#self + 1] = { head = head('E', op.args), targets = table.concat(out, ' ') }
  else self:line(head(op.kind, op.args), self:targets(op.on)) end
end
function WRITE.measure(self, op)
  self:write(op.bit)
  local sign = op.minus and '!' or ''
  if #op.on == 1 then
    return self:line(head(op.pauli == 'Z' and 'M' or 'M' .. op.pauli, op.args), sign .. self.names[op.on[1]])
  end
  local out = {}
  for k, q in ipairs(op.on) do out[k] = op.pauli:sub(k, k) .. self.names[q] end
  self:line(head('MPP', op.args), sign .. table.concat(out, '*'))
end

local PAULI = S.set 'X Y Z'
-- a factor in front of a controlled gate is a gate on the control
local FACTOR = { [2] = 'S_DAG', [4] = 'Z', [6] = 'S' }

local function write_gate(self, op)
  local gate, phase = clifford(op)
  local controls, pauli = #op.controls + #op.open, PAULI[gate]
  if #op.open > 0 or controls > 1 or controls == 1 and (not pauli and gate ~= 'I' or op.when) then
    S.fail('Stim has only one control, on a gate X, Y or Z, not  %s', Program.name(op))
  end
  if op.when then
    if not pauli then S.fail('in Stim a bit controls only X, Y and Z, not  %s', op.gate) end
    local on = ' ' .. self:targets(op.on)
    for _, bit in ipairs(op.when) do self:line('C' .. gate, self:control(bit) .. on) end
  elseif controls == 1 then
    if pauli then self:line('C' .. gate, self:targets(Program.touched(op))) end
    if FACTOR[phase] then self:line(FACTOR[phase], self:targets(op.controls)) end
  else self:line(gate, self:targets(op.on)) end
end

-- the text of a program
function Stim.write(program)
  program = program:plain()
  local self, plain = setmetatable({ names = {}, place = {}, sweep = {}, count = 0 }, Writer), true
  self:number(program:given())
  for _, name in ipairs(program.qubits) do plain = plain and name:find '^%d+$' end
  for k, name in ipairs(program.qubits) do
    self.names[k] = plain and name or tostring(k - 1)
  end
  for k, name in ipairs(program.qubits) do
    local at = program.places[name]
    if at then self:line(head('QUBIT_COORDS', at), self.names[k]) end
  end
  for _, op in ipairs(program) do
    if op.when and WRITE[op.gate] then S.fail('in Stim a bit controls only X, Y and Z, not  %s', op.gate) end
    (WRITE[op.gate] or write_gate)(self, op)
  end
  for _, p in ipairs(program.parities) do
    local out, number = {}, p.name:match '^L(%d+)$'
    for k, bit in ipairs(p.of) do out[k] = self:record(bit) end
    self[#self + 1] = { head = number and head('OBSERVABLE_INCLUDE', { number }) or head('DETECTOR', p.at),
                        targets = table.concat(out, ' ') }
  end
  local out = {}
  if not plain then for k, name in ipairs(program.qubits) do out[k] = ('# %d  %s'):format(k - 1, name) end end
  for _, line in ipairs(self) do out[#out + 1] = S.trim(line.head .. ' ' .. line.targets) end
  return table.concat(out, '\n') .. '\n'
end

return Stim
