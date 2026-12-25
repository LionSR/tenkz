-- tenkz2, OpenQASM: programs are read from versions 2 and 3 and written in version 3.
--
-- Read: qubits and bits, gates with  ctrl  negctrl  inv , measure, reset, barrier, and  if  on bits or
-- their sum.
-- A gate that the file defines is drawn as one gate with its name; one that has a name of gateset is that
-- gate, so  rzz  and  ccz  look like it.  Loops, functions and all else that is not read here are refused.
local S = require_tenkz 'syntax'
local Angle = require_tenkz 'angle'
local Arithmetic = require_tenkz 'arithmetic'
local Set = require_tenkz 'gateset'
local Program = require_tenkz 'program'
local Matrix = require_tenkz 'matrix'
local Qasm = {}

-- ---------------------------------------------------------------- statements
local function trim(s) return S.trim((s:gsub('%s+', ' '))) end

local function unread(text) S.fail('OpenQASM: cannot read  %s', text) end

-- The comments go in the order in which they begin, for one may stand in another.
local function without_comments(src)
  local out, i = {}, 1
  while true do
    local from = src:find('/[/*]', i)
    if not from then return table.concat(out) .. src:sub(i) end
    local _, last = src:find(src:sub(from + 1, from + 1) == '/' and '[^\n]*' or '%*/', from + 2)
    out[#out + 1], i = src:sub(i, from - 1) .. ' ', (last or unread(src:sub(from))) + 1
  end
end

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
    if head:find '%S' or block then visit(trim(head), block and block:sub(2, -2)) end
    i = last + 1
  end
end

-- what stdgates.inc has; everything else is written with  ctrl @  or by its steps
local STANDARD = S.set [[
  id x y z h s sdg t tdg sx p rx ry rz swap cx cy cz ch cp crx cry crz ccx cswap]]

-- ---------------------------------------------------------------- reading
local WORD = {}                                    -- statements by their first word
--   reader   .program
--            .register[name]   { first, size }, its qubits; the size is false if it is one qubit
--            .bits[name]       the number of bits in it, or false if it is one bit
--            .when             the bits of the  if  around a statement
--            .written          is one of them measured in it?
--            .version          2 or 3
--            .own[name]        a gate that the text defines
--            .exact            does a gate with a control make its phase visible?
local Reader = {}
Reader.__index = Reader

function Reader.new()
  return setmetatable({ program = Program.new(), register = {}, bits = {}, own = {}, version = 3 }, Reader)
end

-- one for a program that this one needs, with some qubits
function Reader:inner(qubits)
  local new = Reader.new()
  new.own, new.version, new.exact, new.program.gates = self.own, self.version, self.exact, self.program.gates
  for _, q in ipairs(qubits) do WORD.qubit(new, q) end
  return new
end

local function name_of(register, k)
  local text = register:gsub('_', '\\_')
  text = #register > 1 and '\\mathrm{' .. text .. '}' or text
  return k and Angle.indexed(text, k) or text
end

-- what a circuit cannot have
local NEVER = S.set 'else for while def defcal cal opaque extern switch return box delay let gphase'
local KEYWORD = S.set 'if gate measure reset barrier include pi'

-- Is it a name?  Version 3 has more words of its own.
function Reader:is_name(text)
  return text:find '^[%a_][%w_]*$' and not (KEYWORD[text] or self.version > 2 and (WORD[text] or NEVER[text]))
end

-- The size, the name and the rest of  [3] q  and  q ; the size is false if there is none.
function Reader:declared(text)
  local size, name, rest = text:match '^%[%s*(%d+)%s*%]%s*([%a_][%w_]*)%s*(.*)$'
  if not size then name, rest = text:match '^([%a_][%w_]*)%s*(.*)$' end
  if not name or not self:is_name(name) or self.register[name] or self.bits[name] ~= nil then unread(text) end
  return tonumber(size) or false, name, rest
end

function Reader:declare(name, size)
  local qubits = self.program.qubits
  self.register[name] = { #qubits + 1, size }
  if not size then qubits[#qubits + 1] = name_of(name) end
  for k = 0, (size or 0) - 1 do qubits[#qubits + 1] = name_of(name, k) end
end

-- The places that a text names in a register of some size:  q  all,  q[2]  one,  q[0:3]  some, and  -1  is
-- the last.  A single qubit or bit, whose size is false, has only the place 0.
local function places(text, size)
  local index, out = text:match '^[%a_][%w_]*%s*(.*)$', {}
  local a, b = index:match '^%[%s*(%-?%d+)%s*:%s*(%-?%d+)%s*%]$'
  a = a or index:match '^%[%s*(%-?%d+)%s*%]$'
  if index == '' then a, b = 0, (size or 1) - 1 elseif not a or not size then unread(text) end
  local function from_start(k) return k < 0 and k + size or k end
  a, b = from_start(tonumber(a)), from_start(tonumber(b or a))
  if a < 0 or b < a or b >= (size or 1) then S.fail('OpenQASM: there is no  %s', text) end
  for k = a, b do out[#out + 1] = k end
  return out
end

function Reader:qubits(text)
  local register, out = self.register[text:match '^[%a_][%w_]*'], {}
  if not register then S.fail('OpenQASM: there is no qubit  %s', text) end
  for i, k in ipairs(places(text, register[2])) do out[i] = register[1] + k end
  return out
end

function Reader:bits_of(text)
  local name, out = text:match '^[%a_][%w_]*', {}
  local size = self.bits[name]
  if size == nil then S.fail('OpenQASM: there is no bit  %s', text) end
  for i, k in ipairs(places(text, size)) do out[i] = name_of(name, size and k) end
  return out
end

-- One more operation.  All in a block of  if  wait for the bits as they were in front of it.
function Reader:add(op)
  if self.written then S.fail 'OpenQASM: a bit is written in the block that waits for it' end
  op.when = self.when
  self.program:add(op)
  for _, bit in ipairs(op.when or {}) do self.written = self.written or bit == op.bit end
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
local function modifiers(text, op)
  local signs = {}
  while true do
    local word, count, rest = text:match '^(%a+)%s*(%b())%s*@%s*(.*)$'
    if not word then word, rest = text:match '^(%a+)%s*@%s*(.*)$' end
    if not word then return text, signs end
    if word == 'inv' and not count then op.inverse = not op.inverse
    elseif word == 'ctrl' or word == 'negctrl' then
      local many = (count or '(1)'):match '^%(%s*(%d+)%s*%)$' or unread(text)
      for _ = 1, tonumber(many) do signs[#signs + 1] = word end
    else S.fail('OpenQASM: the modifier  %s  cannot be drawn', word) end
    text = rest
  end
end

-- An argument in the words of  angle .  Version 2 has  ^  and  ln  for  **  and  log , and version 3 has more
-- numbers with a name.
local CONSTANT = { tau = Arithmetic.tree '2*pi', euler = Arithmetic.tree 'exp(1)' }
function Reader:angle(text)
  local s = text
  if self.version == 2 then s = s:gsub('%^', '**'):gsub('%f[%w_]ln%f[^%w_]', 'log')
  else s = s:gsub('π', 'pi'):gsub('τ', 'tau'):gsub('ℇ', 'euler') end
  local tree = Arithmetic.tree(s) or S.fail('OpenQASM: nobody can work out  %s', text)
  if self.version == 2 then return Arithmetic.words(tree) end
  local uneven = Arithmetic.uneven(tree)
  if uneven then
    S.fail('OpenQASM 3 works out  %s  with whole numbers; write 1.0 for 1', Arithmetic.words(uneven))
  end
  local own = S.set(table.concat(self.program.args or {}, ' '))
  tree = Arithmetic.renamed(tree, function(name) return not own[name] and CONSTANT[name] end)
  return Arithmetic.words(tree)
end

-- One gate of the table or of its own on some qubits.  The first of these control it, as the signs say; those
-- that it has by its name, as in  cx , come next.
function Reader:apply(step, signs, on, inverse)
  local name, args, places = table.unpack(step)
  local one, controls, own = { controls = {}, open = {}, on = {} }, 0, self.program:own(name)
  if not own then name, controls = Set.split(name) end
  one.gate, one.args = name, args
  if inverse then
    one.gate, one.args = Set.inverse(not own and name, args)
    if not one.gate then S.fail('OpenQASM:  inv @ %s  has no name', name) end
  end
  for i, sign in ipairs(signs) do table.insert(sign == 'ctrl' and one.controls or one.open, on[i]) end
  for k, i in ipairs(places) do table.insert(k <= controls and one.controls or one.on, on[#signs + i]) end
  self:add(one)
end

function Reader:gate(text)
  local op = { args = {} }
  local rest, signs = modifiers(text, op)
  local name, behind = rest:match '^([%a_][%w_]*)%s*(.*)$'
  if not name then unread(text) end
  local args = behind:match '^%b()'
  if args then op.args, behind = list(args:sub(2, -2)), behind:sub(#args + 1) end
  for i, a in ipairs(op.args) do op.args[i] = self:angle(a) end
  local operands = {}
  for i, q in ipairs(list(behind)) do operands[i] = self:qubits(q) end
  if #operands == 0 then unread(text) end
  local own, needs, size = self.own[name], Set.size(name)
  if own then needs, size = #own.args, #own.qubits end
  if not needs then S.fail('OpenQASM: there is no gate  %s', name) end
  if #operands ~= #signs + size or #op.args ~= needs then
    S.fail('OpenQASM: %s has %d arguments and %d qubits, not as in  %s', name, needs, size, text)
  end
  local places = {}
  for k = 1, size do places[k] = k end
  local steps = own and { { own.name, op.args, places } } or Set.meaning(name, op.args)
  broadcast(operands, function(on)
    for k = 1, #steps do
      self:apply(steps[op.inverse and #steps + 1 - k or k], signs, on, op.inverse)
    end
  end)
end

function Reader:measure(qubits, bits)
  local on, names = self:qubits(qubits), bits and self:bits_of(bits) or {}
  if bits and #names ~= #on then S.fail('OpenQASM: %d qubits are measured into %d bits', #on, #names) end
  for k, q in ipairs(on) do
    self:add { gate = 'measure', pauli = 'Z', on = { q }, bit = names[k] }
  end
end

--  if (c[1] == 1) { ... }  and  if (a ^ b) { ... }
function Reader:condition(rest, block)
  local text, step = rest:match '^(%b())%s*(.*)$'
  if not text or (block ~= nil) == (step ~= '') then unread('if ' .. rest) end
  text = trim(text:sub(2, -2))
  if self.when then S.fail('OpenQASM: a condition inside of another one cannot be drawn:  if (%s)', text) end
  local when = {}
  for _, part in ipairs(S.split(text, '^')) do
    local bit, is = part:match '^(.-)%s*==%s*(%w+)%s*$'
    local bits = self:bits_of(trim(bit or part))
    if #bits > 1 or is and is ~= '1' and is ~= 'true' then
      S.fail('OpenQASM: only a condition that one bit or a sum of bits is 1 can be drawn, not  if (%s)', text)
    end
    when[#when + 1] = bits[1]
  end
  self.when = when
  self:block(block or step .. ';')
  self.when, self.written = nil, nil
end

local function nothing() end
function WORD.OPENQASM(self, rest)
  local version = rest:match '^([23])%.?%d*$'
  self.version = tonumber(version) or S.fail('OpenQASM: versions 2 and 3 are read, not  %s', rest)
end
WORD.include = nothing
WORD.input = nothing                               -- whatever has a name is an input, see write

-- in version 2 the size stands behind the name
local function size_first(rest) return (rest:gsub('^([%w_]+)%s*(%[.*%])$', '%2 %1')) end

function WORD.qubit(self, rest)
  local size, name, more = self:declared(rest)
  if more ~= '' then unread('qubit ' .. rest) end
  self:declare(name, size)
end
function WORD.bit(self, rest)
  local size, name, more = self:declared(rest)
  self.bits[name] = size
  local value = more:match '^=%s*(.+)$'
  local measured = value and value:match '^measure%s+(.*)$'
  if more ~= '' and not value then unread('bit ' .. rest) end
  if measured then self:measure(measured, name)
  elseif value and value ~= 'false' and value ~= '0' and not value:find '^"0+"$' then
    S.fail('OpenQASM: a bit that is  %s  from the beginning cannot be drawn', value)
  end
end
function WORD.qreg(self, rest) WORD.qubit(self, size_first(rest)) end
function WORD.creg(self, rest) WORD.bit(self, size_first(rest)) end
-- a picture has only barriers on all qubits
function WORD.barrier(self, rest)
  for _, q in ipairs(list(rest)) do self:qubits(q) end
  self.program:add { gate = 'barrier' }
end
function WORD.reset(self, rest)
  for _, q in ipairs(self:qubits(rest)) do
    self:add { gate = 'reset', pauli = 'Z', on = { q } }
  end
end
function WORD.measure(self, rest)
  local qubits, bits = rest:match '^(.-)%s*%->%s*(.*)$'
  self:measure(qubits or rest, bits)
end

-- A phase that a gate gives to everything:  p  on 0 and on 1 of its first qubit.
function Reader:phase(text)
  local angle = self:angle(text:match '^%((.*)%)$' or unread('gphase' .. text))
  for _ = 1, 2 do
    self:apply({ 'x', {}, { 1 } }, {}, { 1 })
    self:apply({ 'p', { angle }, { 1 } }, {}, { 1 })
  end
end

-- Is a gate that a text defines the one of the table with this name?  Then it does the same for some numbers.
local function is_known(self, name, gate)
  local needs, size = Set.size(name)
  if needs ~= #gate.args or size ~= #gate.qubits then return false end
  local numbers, qubits, on, whole = {}, {}, {}, Program.new()
  for k = 1, needs do numbers[k] = tostring(.37 + 1.13 * k) end
  for k = 1, size do qubits[k], on[k] = 'q' .. k, k end
  whole.gates, whole.qubits = { gate, table.unpack(self.program.gates) }, qubits
  whole:add { gate = gate.name, args = numbers, on = on }
  local known = self:inner(qubits)
  known:gate(('%s(%s) %s'):format(name, table.concat(numbers, ','), table.concat(qubits, ',')))
  return Matrix.same(known.program, whole:plain(), self.exact)
end

--  gate foo(t) a, b { ... }  : a program of its own.  Files bring the usual gates along; these are those of
-- the table.  Another gate with such a name gets a _ behind it.
function Reader:define(text, block)
  local name, args, qubits = text:match '^([%a_][%w_]*)%s*(%b())%s*(.*)$'
  if not name then name, qubits = text:match '^([%a_][%w_]*)%s*(.*)$' end
  if not name or not block or not self:is_name(name) then unread('gate ' .. text) end
  if self.own[name] then S.fail('OpenQASM: there are two gates  %s', name) end
  local inner = self:inner(list(qubits))
  local gate = inner.program
  gate.name, gate.args = name, args and list(args:sub(2, -2)) or {}
  for _, a in ipairs(gate.args) do if not self:is_name(a) then unread('gate ' .. text) end end
  inner:block(block)
  gate.gates = {}
  while Set.size(gate.name) or self.program:own(gate.name) do gate.name = gate.name .. '_' end
  if is_known(self, name, gate) then return end
  self.own[name] = gate
  table.insert(self.program.gates, gate)
end

function Reader:block(src)
  statements(src, function(head, block)
    local word, rest = head:match '^([%a_][%w_]*)%s*(.*)$'
    local bit, measured = head:match '^(.-)%s*=%s*measure%s+(.*)$'
    if self.own[word] then self:gate(head)         -- words of version 3 are names in version 2
    elseif word == 'gphase' and self.program.args then self:phase(rest)
    elseif NEVER[word] then S.fail('OpenQASM: a circuit with  %s  cannot be drawn', word)
    elseif word == 'if' then self:condition(rest, block)
    elseif word == 'gate' then self:define(rest, block)
    elseif block then unread(head .. ' {' .. trim(block) .. '}')
    elseif bit and word ~= 'bit' then self:measure(measured, bit)
    elseif WORD[word] then WORD[word](self, rest)
    else self:gate(head) end
  end)
end

-- the program of a text of OpenQASM 2 or 3
function Qasm.read(src)
  local self = Reader.new()
  src = without_comments(src)
  self.exact = src:find 'ctrl' ~= nil
  self:block(src)
  return self.program
end

-- ---------------------------------------------------------------- writing
local BEFORE = { X = { 'h' }, Y = { 'sdg', 'h' }, Z = {} }         -- from this basis to that of Z
local AFTER = { X = { 'h' }, Y = { 'h', 's' }, Z = {} }

-- the name of a gate, which is its own or one of the table, with its controls
local function name_with_controls(op, own)
  local name = not own and #op.open == 0 and Set.join(op.gate, #op.controls)
  if STANDARD[name] then return name end
  return ('ctrl @ '):rep(#op.controls) .. ('negctrl @ '):rep(#op.open)
    .. (own or op.gate == 'u' and 'U' or op.gate)
end

-- An angle in OpenQASM.  A number that needs more than + - * / is worked out, for few programs read anything
-- else.
local function real(a, names)
  local tree = Arithmetic.renamed(Arithmetic.tree(a), names)
  local x = (a:find('**', 1, true) or a:find '%a%(') and Arithmetic.value(tree)
  return x and ('%.17g'):format(x) or Arithmetic.real(tree)
end

--   words   how things are called in a text:  .q(k)  a qubit,  .angle(name)  a number that has a name, and
--           it is a tree,  .gate(name)  a gate of its own, if there is one of this name,  .bit(name)  the bit
--           of this name, or one without one

local write_gate

-- With a control the factor of  U  matters, and OpenQASM 3 has another one than Qiskit: so it is three turns.
local function write_turns(op, words, line)
  for _, turn in ipairs { { 'p', 3 }, { 'ry', 1 }, { 'p', 2 } } do
    write_gate({ gate = turn[1], args = { op.args[turn[2]] }, on = op.on, controls = op.controls,
                 open = op.open }, words, line)
  end
end

-- the lines of one gate
function write_gate(op, words, line)
  local on, args, known = {}, {}, Set.named[op.gate]
  local own = not known and words.gate(op.gate)
  if not known and not own then
    S.fail('nothing says what the gate  %s  does, so OpenQASM cannot have it', op.gate)
  end
  if op.gate == 'u' and #op.controls + #op.open > 0 then return write_turns(op, words, line) end
  for i, k in ipairs(Program.touched(op)) do on[i] = words.q(k) end
  for i, a in ipairs(op.args) do args[i] = real(a, words.angle) end
  local steps = Set.steps(op.gate, args)
  local function write(name, args, qubits)
    if #args > 0 then name = name .. '(' .. table.concat(args, ', ') .. ')' end
    line(name .. ' ' .. table.concat(qubits, ', '))
  end
  if not steps then return write(name_with_controls(op, own), args, on) end
  if #on > known.qubits then S.fail('OpenQASM has no name for  %s  with controls', op.gate) end
  for _, step in ipairs(steps) do
    local qubits = {}
    for i, k in ipairs(step[3]) do qubits[i] = on[k] end
    write(step[1], step[2], qubits)
  end
end

local WRITE = {}
function WRITE.barrier(_, _, line) line 'barrier q' end
function WRITE.reset(op, words, line)
  local q = words.q(op.on[1])
  line('reset ' .. q)
  for _, g in ipairs(AFTER[op.pauli]) do line(g .. ' ' .. q) end
end
function WRITE.noise(op) S.fail('OpenQASM has no noise, but there is  %s', op.kind) end

-- A product is measured by turning every factor into Z and adding the parities on the last qubit; then all
-- this is undone.
function WRITE.measure(op, words, line)
  if #op.args > 0 then S.fail 'OpenQASM has no measurement that errs' end
  local q = words.q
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
  line(words.bit(op.bit) .. ' = measure ' .. last)
  for _, step in ipairs(undo) do line(step) end
end

-- What OpenQASM means something else by, beside the names of gates.  The qubits are  q  and the bits  c , and
-- a gate has the qubits  q1 q2  and the arguments  arg1 arg2 .
local TAKEN = S.set [[
  q c pi tau euler im gate input output if else for while in bit qubit qreg creg int uint float angle bool
  complex const measure reset barrier let def end return box delay duration stretch array true false ctrl
  negctrl inv pow gphase include pragma extern opaque switch case default break continue cal defcal void]]

-- A name of the text is free if nothing else has it:  free(name)  is this one, or one with a _ behind it.
local function names()
  local used = {}
  local function is_taken(name)
    return used[name] or TAKEN[name] or STANDARD[name] or Set.size(name)
      or name:find '^q%d+$' or name:find '^arg%d+$'
  end
  return function(name)
    while is_taken(name) do name = name .. '_' end
    used[name] = true
    return name
  end
end

-- The definition of a gate of its own.  Nobody outside knows its arguments and qubits, so they are called by
-- their places.  This is also the order of the alphabet, by which Qiskit sorts the arguments.
local function write_definition(gate, gate_called)
  local out, args, qubits, called = {}, {}, {}, {}
  local place = 'arg%0' .. #tostring(#gate.args) .. 'd'
  for k, name in ipairs(gate.args) do args[k] = place:format(k); called[name] = { 'name', args[k] } end
  local words = { gate = gate_called }
  function words.q(k) return 'q' .. k end
  function words.angle(name)
    return called[name] or S.fail('nothing says what  %s  is in the gate  %s', name, gate.name)
  end
  for k in ipairs(gate.qubits) do qubits[k] = words.q(k) end
  local function line(s) out[#out + 1] = '  ' .. s .. ';\n' end
  for _, op in ipairs(gate) do
    if op.gate == 'barrier' then line('barrier ' .. table.concat(qubits, ', '))
    else write_gate(op, words, line) end
  end
  local arguments = #args > 0 and '(' .. table.concat(args, ', ') .. ')' or ''
  return ('gate %s%s %s {\n%s}\n'):format(gate_called(gate.name), arguments, table.concat(qubits, ', '),
    table.concat(out))
end

-- The words of a program, see write_gate.  Angles that have a name are inputs,  .inputs .  A bit is a number,
-- .place[name] , and stays it if it is measured again.
local function words_of(gate_called, free)
  local words, called = { gate = gate_called, inputs = {}, place = {}, bits = 0 }, {}
  function words.q(k) return 'q[' .. k - 1 .. ']' end
  function words.angle(name)
    if not called[name] then
      called[name] = { 'name', free(name) }
      table.insert(words.inputs, ('input float[64] %s;\n'):format(called[name][2]))
    end
    return called[name]
  end
  function words.bit(name)
    local place = name and words.place[name] or words.bits
    if place == words.bits then words.bits = place + 1 end
    words.place[name or place] = place
    return 'c[' .. place .. ']'
  end
  return words
end

local HEAD = 'OPENQASM 3.0;\ninclude "stdgates.inc";\n'

-- the lines of an operation, as one line if it waits for bits
local function write_operation(op, words)
  local out = {}
  local function line(s) out[#out + 1] = s .. ';' end
  local sum = {}                                   -- the bits before it writes one of them
  for i, b in ipairs(op.when or {}) do sum[i] = words.bit(b) end
  (WRITE[op.gate] or write_gate)(op, words, line)
  if #sum == 0 then return table.concat(out, '\n') end
  for _, b in ipairs(op.when) do if b == op.bit and not out[#out]:find '= measure' then
    S.fail('OpenQASM: the bit  %s  is written while it is what the measurement waits for', b)
  end end
  return 'if (' .. table.concat(sum, ' ^ ') .. ') { ' .. table.concat(out, ' ') .. ' }'
end

-- the text of a program, in OpenQASM 3; its detectors are remarks
function Qasm.write(program)
  local free, called, gates, out, qubits, parities = names(), {}, {}, {}, {}, {}
  local function gate_called(name) return called[name] end
  for k, gate in ipairs(program.gates) do
    called[gate.name] = free(gate.name)
    gates[k] = write_definition(gate, gate_called)
  end
  local words = words_of(gate_called, free)
  for k, op in ipairs(program) do out[k] = write_operation(op, words) end
  for k, name in ipairs(program.qubits) do qubits[k] = ('// %s  %s\n'):format(words.q(k), name) end
  for k, p in ipairs(program.parities) do
    parities[k] = ('// %s  is the sum of  %s\n'):format(p.name, table.concat(p.of, ' '))
  end
  return HEAD .. table.concat(gates) .. table.concat(words.inputs)
    .. ('qubit[%d] q;\n'):format(#program.qubits)
    .. (words.bits > 0 and ('bit[%d] c;\n'):format(words.bits) or '') .. table.concat(qubits)
    .. table.concat(out, '\n') .. '\n' .. table.concat(parities)
end

return Qasm
