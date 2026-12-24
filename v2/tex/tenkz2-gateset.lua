-- tenkz2, the gates that have a name.  One table says how each is drawn, what it is called elsewhere and
-- what it does; whatever reads or writes a circuit asks here.
--
--   gate   .name      in OpenQASM, if it is in stdgates.inc; else a name of the same kind
--          .label     as it is drawn;  #1 #2  are its arguments
--          .stim      in Stim
--          .matrix    in Python, with the arguments a b c and r = sqrt(1/2)
--          .steps     the same up to a phase, by gates of stdgates.inc on its qubits 1 2
--          .args .qubits   how many it has
--
-- A gate with controls is the gate and the controls, so  cx cz ccx cp cswap  are not here; see  Set.join .
local S = require_tenkz 'syntax'
local Set = { named = {}, stim = {}, list = {} }

local ONE = [==[
id    | I                | I          | [[1, 0], [0, 1]]
x     | X                | X          | [[0, 1], [1, 0]]
y     | Y                | Y          | [[0, -1j], [1j, 0]]
z     | Z                | Z          | [[1, 0], [0, -1]]
h     | H                | H          | [[r, r], [r, -r]]
s     | S                | S          | [[1, 0], [0, 1j]]
sdg   | S^\dagger        | S_DAG      | [[1, 0], [0, -1j]]
t     | T                |            | [[1, 0], [0, r + 1j*r]]
tdg   | T^\dagger        |            | [[1, 0], [0, r - 1j*r]]
sx    | \sqrt{X}         | SQRT_X     | [[.5 + .5j, .5 - .5j], [.5 - .5j, .5 + .5j]]
sxdg  | \sqrt{X}^\dagger | SQRT_X_DAG | [[.5 - .5j, .5 + .5j], [.5 + .5j, .5 - .5j]]
sy    | \sqrt{Y}         | SQRT_Y     | [[.5 + .5j, -.5 - .5j], [.5 + .5j, .5 + .5j]]
sydg  | \sqrt{Y}^\dagger | SQRT_Y_DAG | [[.5 - .5j, .5 - .5j], [-.5 + .5j, .5 - .5j]]
hxy   | H_{XY}           | H_XY       | [[0, r - 1j*r], [r + 1j*r, 0]]
hyz   | H_{YZ}           | H_YZ       | [[r, -1j*r], [1j*r, -r]]
cxyz  | C_{XYZ}          | C_XYZ      | [[.5 - .5j, -.5 - .5j], [.5 - .5j, .5 + .5j]]
czyx  | C_{ZYX}          | C_ZYX      | [[.5 + .5j, .5 + .5j], [-.5 + .5j, .5 - .5j]]
p     | P(#1)            |            | [[1, 0], [0, exp(1j*a)]]
rx    | R_x(#1)          |            | [[cos(a/2), -1j*sin(a/2)], [-1j*sin(a/2), cos(a/2)]]
ry    | R_y(#1)          |            | [[cos(a/2), -sin(a/2)], [sin(a/2), cos(a/2)]]
rz    | R_z(#1)          |            | [[exp(-.5j*a), 0], [0, exp(.5j*a)]]
u     | U(#1,#2,#3) | | [[cos(a/2), -exp(1j*c)*sin(a/2)], [exp(1j*b)*sin(a/2), exp(1j*(b + c))*cos(a/2)]]
]==]

local TWO = [==[
swap  | \times           | SWAP       | [[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]]
iswap | \mathrm{iSWAP}   | ISWAP      | [[1, 0, 0, 0], [0, 0, 1j, 0], [0, 1j, 0, 0], [0, 0, 0, 1]]
sxx   | \sqrt{XX}        | SQRT_XX    | [[t, 0, 0, u], [0, t, u, 0], [0, u, t, 0], [u, 0, 0, t]]
szz   | \sqrt{ZZ}        | SQRT_ZZ    | diag([1, 1j, 1j, 1])
rxx   | R_{xx}(#1)       |            | cos(a/2)*eye(4) - 1j*sin(a/2)*eye(4)[::-1]
ryy   | R_{yy}(#1)       |            | cos(a/2)*eye(4) + 1j*sin(a/2)*diag([1, -1, -1, 1])[::-1]
rzz   | R_{zz}(#1)       |            | diag([exp(-.5j*a), exp(.5j*a), exp(.5j*a), exp(-.5j*a)])
]==]

-- what stdgates.inc does not have, by what it has
local STEPS = [==[
sxdg  | h 1; sdg 1; h 1
sy    | z 1; h 1
sydg  | h 1; z 1
hxy   | x 1; s 1
hyz   | h 1; s 1; h 1; z 1
cxyz  | sdg 1; h 1
czyx  | h 1; s 1
iswap | s 1; s 2; h 1; cx 1 2; cx 2 1; h 2
sxx   | h 1; cx 1 2; h 2; s 1; s 2; h 1; h 2
szz   | cx 1 2; s 2; cx 1 2
rxx   | h 1; h 2; cx 1 2; rz(#1) 2; cx 1 2; h 1; h 2
ryy   | sx 1; sx 2; cx 1 2; rz(#1) 2; cx 1 2; h 1; sdg 1; h 1; h 2; sdg 2; h 2
rzz   | cx 1 2; rz(#1) 2; cx 1 2
]==]

-- ---------------------------------------------------------------- names with controls in them
-- cx = x with one control;  u1 u2 u3  are older names, with the arguments that they stand for
local WITH = [[cx x 1; CX x 1; cnot x 1; cy y 1; cz z 1; ch h 1; cs s 1; csdg sdg 1; csx sx 1; cp p 1;
  cphase p 1; cu1 p 1; crx rx 1; cry ry 1; crz rz 1; cu3 u 1; cswap swap 1; fredkin swap 1; ccx x 2;
  toffoli x 2; ccz z 2; c3x x 3; mcx x 3; c4x x 4;
  phase p 0; u1 p 0; u3 u 0; U u 0; cnot x 1; not x 0; i id 0]]
local JOINED, SPLIT = {}, {}

-- cx  ->  x, 1 ;  a name without controls  ->  itself, 0
function Set.split(name)
  local at = SPLIT[name]
  if at then return at[1], at[2] end
  return name, 0
end

-- Is it a name of this table, or of a gate of it with controls?  Then so many arguments and qubits it has.
function Set.size(name)
  local base, controls = Set.split(name)
  local gate = Set.named[base]
  if gate then return gate.args, gate.qubits + controls end
end

-- x, 1  ->  cx ; nothing if there is no such name
function Set.join(name, controls) return controls == 0 and name or JOINED[name .. ' ' .. controls] end

-- ---------------------------------------------------------------- the table
local function add_line(line, qubits)
  local part = {}
  for text in (line .. '|'):gmatch '%s*(.-)%s*|' do part[#part + 1] = text end
  local gate = { name = part[1], label = part[2], stim = part[3] ~= '' and part[3] or nil, matrix = part[4],
                 qubits = qubits, args = 0 }
  for n in gate.label:gmatch '#(%d)' do gate.args = math.max(gate.args, tonumber(n)) end
  Set.named[gate.name], Set.list[#Set.list + 1] = gate, gate
  if gate.stim then Set.stim[gate.stim] = gate end
end
for line in ONE:gmatch '[^\n]+' do add_line(line, 1) end
for line in TWO:gmatch '[^\n]+' do add_line(line, 2) end
for name, steps in STEPS:gmatch '(%w+) *| ([^\n]+)' do Set.named[name].steps = steps end
for name, gate, controls in WITH:gmatch '(%w+) (%w+) (%d)' do
  SPLIT[name] = { gate, tonumber(controls) }
  local key = gate .. ' ' .. controls
  JOINED[key] = JOINED[key] or name
end

-- ---------------------------------------------------------------- labels
-- R_z(\theta)  ->  R_z ,  { \theta } ; a label without a bracket at its end has no arguments
local function split_label(text)
  local open
  local i = 1
  while i <= #text do
    local t, j = S.token(text, i)
    if t == '(' then open = open or i end
    i = j
  end
  local inner = open and open > 1 and text:sub(open):match '^%((.*)%)%s*$'
  if not inner then return text, {} end
  return text:sub(1, open - 1), S.list(inner)
end

local function key(text) return S.key(S.label(text)) end
local by_key = {}
for _, gate in ipairs(Set.list) do
  by_key[key((split_label(gate.label))) .. gate.args .. gate.qubits] = gate
end

-- The gate that a label names, with its arguments as they are written.  A label that names none is a name
-- of its own:  \mathrm{my\_gate}  is  my_gate
function Set.read(text, qubits)
  local head, args = split_label(text)
  local gate = by_key[key(head) .. #args .. qubits]
  if gate then return gate.name, args end
  return head:match '^\\mathrm%s*{(.*)}%s*$' and head:match '{(.*)}':gsub('\\_', '_') or S.trim(head), args
end

-- X^{a+b}  is  X  if the sum of these bits is one.  known  has the bits by their keys; anything else is no
-- such power, and nothing is returned.
function Set.power(text, known)
  local base, bits = text:match '^(.-)%s*%^%s*(%b{})%s*$'
  if not base then return end
  bits = S.split(S.unbrace(bits), '+')
  for k, bit in ipairs(bits) do
    bits[k] = known[key(bit)]
    if not bits[k] then return end
  end
  return base, bits
end

-- the names of the controlled gates:  { cx = { 'x', 1 }, ... }
function Set.controlled() return SPLIT end

-- part  2  of a gate whose qubits are not side by side:  U[2](\theta)
function Set.label(name, args, part)
  local gate = Set.named[name]
  if gate and #args == gate.args then
    return (gate.label:gsub('#(%d)', function(n) return args[tonumber(n)] end))
  end
  local label = name:find '^%l[%w_]+$' and '\\mathrm{' .. name:gsub('_', '\\_') .. '}' or name
  if part then label = label .. '[' .. part .. ']' end
  return #args > 0 and label .. '(' .. table.concat(args, ',') .. ')' or label
end

return Set
