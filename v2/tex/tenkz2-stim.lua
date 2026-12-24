-- tenkz2, Stim: circuits of Clifford gates, measurements and noise are read and written.
-- REPEAT is carried out, and the detectors stand at the end, where they say the same.
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Set = require_tenkz 'gateset'
local Program = require_tenkz 'program'
local Stim = {}

local function words(s)
  local out = {}
  for word in s:gmatch '%S+' do out[word] = true end
  return out
end

-- ---------------------------------------------------------------- reading
local OTHER = { CNOT = 'CX', ZCX = 'CX', ZCY = 'CY', ZCZ = 'CZ', SQRT_Z = 'S', SQRT_Z_DAG = 'S_DAG',
                H_XZ = 'H', MZ = 'M', RZ = 'R', MRZ = 'MR', SWAPCZ = 'CZSWAP', CORRELATED_ERROR = 'E' }
local CONTROLLED = { CX = 'x', CY = 'y', CZ = 'z' }
local BACKWARDS = { XCZ = 'x', YCZ = 'y' }         -- the second qubit is the control
local PAIRS = words [[XCX XCY YCX YCY CXSWAP SWAPCX CZSWAP ISWAP_DAG SQRT_YY SQRT_XX_DAG SQRT_YY_DAG
  SQRT_ZZ_DAG]]
local SINGLES = words 'H_NXY H_NXZ H_NYZ C_NXYZ C_NZYX C_XNYZ C_XYNZ C_ZNYX C_ZYNX'
local NOISE = { X_ERROR = 1, Y_ERROR = 1, Z_ERROR = 1, DEPOLARIZE1 = 1, DEPOLARIZE2 = 2, PAULI_CHANNEL_1 = 1,
                PAULI_CHANNEL_2 = 2, HERALDED_ERASE = 1, I_ERROR = 1 }

--   reader   .program
--            .qubit[index]    the number of a qubit of Stim
--            .records         the operations that measured, in order
--            .shift           what SHIFT_COORDS has added
local Reader = {}
Reader.__index = Reader

function Reader:on(target)
  return self.qubit[tonumber(target)] or S.fail('Stim: %s  is no qubit', target)
end

function Reader:record(target)
  local back = target:match '^rec%[%-(%d+)%]$' or S.fail('Stim: %s  cannot be drawn', target)
  return self.records[#self.records + 1 - tonumber(back)] or S.fail('Stim: there is no  %s', target)
end

function Reader:measure(pauli, on, args, minus)
  local op = self.program:add { gate = 'measure', pauli = pauli, on = on, args = args, minus = minus or nil,
                                bit = Angle.indexed('m', #self.records + 1) }
  self.records[#self.records + 1] = op
end

local function each_pair(targets, visit)
  if #targets % 2 > 0 then S.fail('Stim: a gate on two qubits has %d targets', #targets) end
  for k = 1, #targets, 2 do visit(targets[k], targets[k + 1]) end
end

function Reader:controlled(gate, control, target)
  if gate == 'z' and target:find '^rec' then control, target = target, control end
  if control:find '^rec' then
    self.program:add { gate = gate, on = { self:on(target) }, when = { self:record(control).bit } }
  else self.program:add { gate = gate, on = { self:on(target) }, controls = { self:on(control) } } end
end

-- X1*!Z2  ->  XZ , { 1, 2 } , true
function Reader:product(target)
  local pauli, on, minus = '', {}, false
  for sign, letter, index in target:gmatch '(!?)([XYZ])(%d+)' do
    pauli, on[#on + 1] = pauli .. letter, self:on(index)
    if sign == '!' then minus = not minus end
  end
  return pauli, on, minus
end

local DO = {}
function DO.TICK(self) self.program:add { gate = 'barrier' } end
function DO.SHIFT_COORDS(self, args)
  for k, x in ipairs(args) do self.shift[k] = (self.shift[k] or 0) + tonumber(x) end
end
function DO.MPP(self, args, targets)
  for _, t in ipairs(targets) do
    local pauli, on, minus = self:product(t)
    self:measure(pauli, on, args, minus)
  end
end
function DO.E(self, args, targets)
  local pauli, on = self:product(table.concat(targets, '*'))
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
    for k, x in ipairs(args) do at[k] = tostring((tonumber(x) or 0) + (self.shift[k] or 0)) end
    self.program.places[t] = at
  end
end
function DO.OBSERVABLE_INCLUDE(self, args, targets) parity(self, 'L' .. args[1], {}, targets) end

--  M MX MY R RX RY MR MRX MRY , and MXX MYY MZZ on pairs
function Reader:basis(name, args, targets)
  local measures, prepares, letters = name:match '^(M?)(R?)([XYZ]*)$'
  if not measures or measures .. prepares == '' then return false end
  if #letters == 2 then
    each_pair(targets, function(a, b)
      local minus = (a .. b):gsub('[^!]', '') == '!'
      self:measure(letters, { self:on((a:gsub('!', ''))), self:on((b:gsub('!', ''))) }, args, minus)
    end)
    return true
  end
  for _, t in ipairs(targets) do
    local pauli, q = letters == '' and 'Z' or letters, self:on((t:gsub('!', '')))
    if measures ~= '' then self:measure(pauli, { q }, args, t:find '!' ~= nil) end
    if prepares ~= '' then self.program:add { gate = 'reset', pauli = pauli, on = { q } } end
  end
  return true
end

function Reader:instruction(name, args, targets)
  name = OTHER[name] or name
  local known, controlled, back, noise = Set.stim[name], CONTROLLED[name], BACKWARDS[name], NOISE[name]
  if DO[name] then DO[name](self, args, targets)
  elseif controlled then each_pair(targets, function(a, b) self:controlled(controlled, a, b) end)
  elseif back then each_pair(targets, function(a, b) self:controlled(back, b, a) end)
  elseif self:basis(name, args, targets) then return
  elseif known or noise or PAIRS[name] or SINGLES[name] then
    local op = { gate = known and known.name or name }
    if noise then op = { gate = 'noise', kind = name, args = args } end
    local function add(...)
      local on = {}
      for k, t in ipairs { ... } do on[k] = self:on(t) end
      self.program:add { gate = op.gate, kind = op.kind, args = op.args, on = on }
    end
    if noise == 2 or known and known.qubits == 2 or PAIRS[name] then each_pair(targets, add)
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
      local args, targets = rest:match '^%(([^)]*)%)(.*)$'
      local list = {}
      for t in (targets or rest):gsub('%s*%*%s*', '*'):gmatch '%S+' do list[#list + 1] = t end
      visit(name:upper(), S.list(args or ''), list)
    end
    k = k + 1
  end
end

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
-- the rotations by multiples of a right angle
local TURNS = { rx = { [0] = 'I', 'SQRT_X', 'X', 'SQRT_X_DAG' },
                ry = { [0] = 'I', 'SQRT_Y', 'Y', 'SQRT_Y_DAG' },
                rz = { [0] = 'I', 'S', 'Z', 'S_DAG' }, p = { [0] = 'I', 'S', 'Z', 'S_DAG' } }

local function clifford(op)
  local turns, angle = TURNS[op.gate], op.args[1] and Angle.value(op.args[1])
  if turns and angle then
    local k = angle / (math.pi / 2)
    if math.abs(k - math.floor(k + .5)) < 1e-9 then return turns[math.floor(k + .5) % 4] end
  end
  local known = Set.named[op.gate]
  if known and known.stim then return known.stim end
  if PAIRS[op.gate] or SINGLES[op.gate] then return op.gate end
  S.fail('Stim has only Clifford gates, not  %s', Set.label(op.gate, op.args))
end

--   writer   .names         the numbers of the qubits
--            .place[bit]    which measurement wrote it
--            .count         how many there were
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

local function head(name, args)
  return #args > 0 and name .. '(' .. table.concat(args, ', ') .. ')' or name
end

local WRITE = {}
function WRITE.barrier(self) self:line('TICK', '') end
function WRITE.reset(self, op) self:line(op.pauli == 'Z' and 'R' or 'R' .. op.pauli, self:targets(op.on)) end
function WRITE.noise(self, op)
  if op.kind:find '^E ' then
    local out = {}
    for k, q in ipairs(op.on) do out[k] = op.kind:sub(k + 2, k + 2) .. self.names[q] end
    self[#self + 1] = { head = head('E', op.args), targets = table.concat(out, ' ') }
  else self:line(head(op.kind, op.args), self:targets(op.on)) end
end
function WRITE.measure(self, op)
  self.count = self.count + 1
  if op.bit then self.place[op.bit] = self.count end
  local sign = op.minus and '!' or ''
  if #op.on == 1 then
    return self:line(head(op.pauli == 'Z' and 'M' or 'M' .. op.pauli, op.args), sign .. self.names[op.on[1]])
  end
  local out = {}
  for k, q in ipairs(op.on) do out[k] = op.pauli:sub(k, k) .. self.names[q] end
  self:line(head('MPP', op.args), sign .. table.concat(out, '*'))
end

local function write_gate(self, op)
  local gate, controls = clifford(op), #op.controls + #op.open
  local pauli = gate == 'X' or gate == 'Y' or gate == 'Z'
  if #op.open > 0 or controls > 1 or controls == 1 and (not pauli or op.when) then
    S.fail('Stim has only one control, on a gate X, Y or Z, not  %s', Program.name(op))
  end
  if op.when then
    if not pauli then S.fail('in Stim a bit controls only X, Y and Z, not  %s', op.gate) end
    local on = ' ' .. self:targets(op.on)
    for _, bit in ipairs(op.when) do self:line('C' .. gate, self:record(bit) .. on) end
  elseif controls == 1 then self:line('C' .. gate, self:targets(Program.touched(op)))
  else self:line(gate, self:targets(op.on)) end
end

function Stim.write(program)
  program = program:plain()
  local self, plain = setmetatable({ names = {}, place = {}, count = 0 }, Writer), true
  for _, name in ipairs(program.qubits) do plain = plain and name:find '^%d+$' end
  for k, name in ipairs(program.qubits) do
    self.names[k] = plain and name or tostring(k - 1)
  end
  for k, name in ipairs(program.qubits) do
    local at = program.places[name]
    if at then self:line(head('QUBIT_COORDS', at), self.names[k]) end
  end
  for _, op in ipairs(program) do (WRITE[op.gate] or write_gate)(self, op) end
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
