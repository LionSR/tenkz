-- tenkz2, the gates that have a name.  One table says how each is drawn, what it is called elsewhere and
-- what it does; whatever reads or writes a circuit asks here.
--
--   gate   .name      in OpenQASM, if it is in stdgates.inc; else a name of the same kind
--          .label     as it is drawn;  #1 #2  are its arguments
--          .stim      in Stim
--          .matrix    in Python, with the arguments a b c , r = sqrt(1/2) , t = (1 + i)/2 , u = (1 - i)/2
--          .steps     the same up to a phase, by gates of stdgates.inc on its qubits 1 2
--          .ordered   its qubits play different parts
--          .args .qubits   how many it has
--
-- A gate with controls is the gate and the controls, so  cx cz ccx cp cswap  are not here; see  Set.join .
local S = require_tenkz 'syntax'
local Read = require_tenkz 'read'
local Arithmetic = require_tenkz 'arithmetic'
local Set = { named = {}, stim = {}, list = {} }

local ONE = [==[
id      | I                    | I           | [[1, 0], [0, 1]]
x       | X                    | X           | [[0, 1], [1, 0]]
y       | Y                    | Y           | [[0, -1j], [1j, 0]]
z       | Z                    | Z           | [[1, 0], [0, -1]]
h       | H                    | H           | [[r, r], [r, -r]]
s       | S                    | S           | [[1, 0], [0, 1j]]
sdg     | S^\dagger            | S_DAG       | [[1, 0], [0, -1j]]
t       | T                    |             | [[1, 0], [0, r + 1j*r]]
tdg     | T^\dagger            |             | [[1, 0], [0, r - 1j*r]]
sx      | \sqrt{X}             | SQRT_X      | [[.5 + .5j, .5 - .5j], [.5 - .5j, .5 + .5j]]
sxdg    | \sqrt{X}^\dagger     | SQRT_X_DAG  | [[.5 - .5j, .5 + .5j], [.5 + .5j, .5 - .5j]]
sy      | \sqrt{Y}             | SQRT_Y      | [[.5 + .5j, -.5 - .5j], [.5 + .5j, .5 + .5j]]
sydg    | \sqrt{Y}^\dagger     | SQRT_Y_DAG  | [[.5 - .5j, .5 - .5j], [-.5 + .5j, .5 - .5j]]
hxy     | H_{XY}               | H_XY        | [[0, r - 1j*r], [r + 1j*r, 0]]
hyz     | H_{YZ}               | H_YZ        | [[r, -1j*r], [1j*r, -r]]
cxyz    | C_{XYZ}              | C_XYZ       | [[.5 - .5j, -.5 - .5j], [.5 - .5j, .5 + .5j]]
czyx    | C_{ZYX}              | C_ZYX       | [[.5 + .5j, .5 + .5j], [-.5 + .5j, .5 - .5j]]
hnxy    | H_{\bar XY}          | H_NXY       | [[0, r + 1j*r], [r - 1j*r, 0]]
hnxz    | H_{\bar XZ}          | H_NXZ       | [[-r, r], [r, r]]
hnyz    | H_{\bar YZ}          | H_NYZ       | [[-r, -1j*r], [1j*r, r]]
cnxyz   | C_{\bar XYZ}         | C_NXYZ      | [[t, u], [-t, u]]
cxnyz   | C_{X\bar YZ}         | C_XNYZ      | [[t, -u], [t, u]]
cxynz   | C_{XY\bar Z}         | C_XYNZ      | [[u, t], [-u, t]]
cnzyx   | C_{\bar ZYX}         | C_NZYX      | [[t, -t], [u, u]]
cznyx   | C_{Z\bar YX}         | C_ZNYX      | [[u, u], [-t, t]]
czynx   | C_{ZY\bar X}         | C_ZYNX      | [[u, -u], [t, t]]
p       | P(#1)                |             | [[1, 0], [0, exp(1j*a)]]
rx      | R_x(#1)              |             | [[cos(a/2), -1j*sin(a/2)], [-1j*sin(a/2), cos(a/2)]]
ry      | R_y(#1)              |             | [[cos(a/2), -sin(a/2)], [sin(a/2), cos(a/2)]]
rz      | R_z(#1)              |             | [[exp(-.5j*a), 0], [0, exp(.5j*a)]]
u       | U(#1,#2,#3) | | [[cos(a/2), -exp(1j*c)*sin(a/2)], [exp(1j*b)*sin(a/2), exp(1j*(b + c))*cos(a/2)]]
]==]

local TWO = [==[
swap    | \times               | SWAP        | [[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]]
iswap   | \mathrm{iSWAP}       | ISWAP       | [[1, 0, 0, 0], [0, 0, 1j, 0], [0, 1j, 0, 0], [0, 0, 0, 1]]
iswapdg | \mathrm{iSWAP}^\dagger | ISWAP_DAG   | [[1, 0, 0, 0], [0, 0, -1j, 0], [0, -1j, 0, 0], [0, 0, 0, 1]]
sxx     | \sqrt{XX}            | SQRT_XX     | t*eye(4) + u*kron(X, X)
syy     | \sqrt{YY}            | SQRT_YY     | t*eye(4) + u*kron(Y, Y)
szz     | \sqrt{ZZ}            | SQRT_ZZ     | t*eye(4) + u*kron(Z, Z)
sxxdg   | \sqrt{XX}^\dagger    | SQRT_XX_DAG | u*eye(4) + t*kron(X, X)
syydg   | \sqrt{YY}^\dagger    | SQRT_YY_DAG | u*eye(4) + t*kron(Y, Y)
szzdg   | \sqrt{ZZ}^\dagger    | SQRT_ZZ_DAG | u*eye(4) + t*kron(Z, Z)
xcx     | \mathrm{XCX}         | XCX         | eye(4) - kron(eye(2) - X, eye(2) - X)/2
xcy     | \mathrm{XCY}         | XCY         | eye(4) - kron(eye(2) - X, eye(2) - Y)/2
ycy     | \mathrm{YCY}         | YCY         | eye(4) - kron(eye(2) - Y, eye(2) - Y)/2
czswap  | \mathrm{CZSWAP}      | CZSWAP      | [[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, -1]]
cxswap  | \mathrm{CXSWAP}      | CXSWAP      | [[1, 0, 0, 0], [0, 0, 0, 1], [0, 1, 0, 0], [0, 0, 1, 0]]
rxx     | R_{xx}(#1)           |             | cos(a/2)*eye(4) - 1j*sin(a/2)*kron(X, X)
ryy     | R_{yy}(#1)           |             | cos(a/2)*eye(4) - 1j*sin(a/2)*kron(Y, Y)
rzz     | R_{zz}(#1)           |             | cos(a/2)*eye(4) - 1j*sin(a/2)*kron(Z, Z)
]==]

-- what stdgates.inc does not have, by what it has
local STEPS = [==[
sxdg    | h 1; sdg 1; h 1
sy      | z 1; h 1
sydg    | h 1; z 1
hxy     | x 1; s 1
hyz     | h 1; s 1; h 1; z 1
cxyz    | sdg 1; h 1
czyx    | h 1; s 1
hnxy    | s 1; x 1
hnxz    | h 1; x 1; z 1
hnyz    | s 1; h 1; sdg 1
cnxyz   | sdg 1; h 1; z 1
cxnyz   | s 1; h 1
cxynz   | s 1; h 1; z 1
cnzyx   | h 1; s 1; x 1
cznyx   | h 1; sdg 1
czynx   | h 1; sdg 1; x 1
iswap   | s 1; s 2; h 1; cx 1 2; cx 2 1; h 2
iswapdg | h 2; cx 2 1; cx 1 2; h 1; sdg 1; sdg 2
sxx     | h 1; cx 1 2; h 2; s 1; s 2; h 1; h 2
syy     | sdg 1; sdg 2; h 1; h 2; cx 1 2; s 2; cx 1 2; h 1; h 2; s 1; s 2
szz     | cx 1 2; s 2; cx 1 2
sxxdg   | h 1; h 2; cx 1 2; sdg 2; cx 1 2; h 1; h 2
syydg   | sdg 1; sdg 2; h 1; h 2; cx 1 2; sdg 2; cx 1 2; h 1; h 2; s 1; s 2
szzdg   | cx 1 2; sdg 2; cx 1 2
xcx     | h 1; cx 1 2; h 1
xcy     | h 1; cy 1 2; h 1
ycy     | sdg 1; h 1; cy 1 2; h 1; s 1
czswap  | cz 1 2; swap 1 2
cxswap  | cx 1 2; swap 1 2
rxx     | h 1; h 2; cx 1 2; rz(#1) 2; cx 1 2; h 1; h 2
ryy     | sx 1; sx 2; cx 1 2; rz(#1) 2; cx 1 2; h 1; sdg 1; h 1; h 2; sdg 2; h 2
rzz     | cx 1 2; rz(#1) 2; cx 1 2
]==]

-- all others of two qubits treat them alike
local ORDERED = { 'xcy', 'cxswap' }

-- ---------------------------------------------------------------- names with controls in them
-- cx = x with one control;  u1 u2 u3  are older names, with the arguments that they stand for
local WITH = [[cx x 1; CX x 1; cnot x 1; cy y 1; cz z 1; ch h 1; cs s 1; csdg sdg 1; csx sx 1; cp p 1;
  cphase p 1; cu1 p 1; crx rx 1; cry ry 1; crz rz 1; cu3 u 1; cswap swap 1; fredkin swap 1; ccx x 2;
  toffoli x 2; ccz z 2; c3x x 3; mcx x 3; c4x x 4;
  c3sqrtx sx 3; phase p 0; u1 p 0; u3 u 0; U u 0; cnot x 1; not x 0; i id 0]]
local JOINED, SPLIT = {}, {}

-- the other names in the libraries of OpenQASM, by what they are
local MEANS = {
  u2 = 'u(pi/2,#1,#2) 1',
  cu = 'p(#4) 1; cu3(#1,#2,#3) 1 2',
  rccx = 'h 3; t 3; cx 2 3; tdg 3; cx 1 3; t 3; cx 2 3; tdg 3; h 3',
  rc3x = [[h 4; t 4; cx 3 4; tdg 4; h 4; cx 1 4; t 4; cx 2 4; tdg 4; cx 1 4; t 4; cx 2 4; tdg 4; h 4; t 4;
    cx 3 4; tdg 4; h 4]],
}

-- the largest  n  behind a sign in a text
local function largest(text, sign)
  local most = 0
  for n in text:gmatch(sign .. '(%d)') do most = math.max(most, tonumber(n)) end
  return most
end

-- cx  ->  x, 1 ;  a name without controls  ->  itself, 0
function Set.split(name)
  local at = SPLIT[name]
  if at then return at[1], at[2] end
  return name, 0
end

-- Is it a name of OpenQASM or of this table?  Then so many arguments and qubits it has.
function Set.size(name)
  if MEANS[name] then return largest(MEANS[name], '#'), largest(MEANS[name], ' ') end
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
                 qubits = qubits, args = largest(part[2], '#') }
  Set.named[gate.name], Set.list[#Set.list + 1] = gate, gate
  if gate.stim then Set.stim[gate.stim] = gate end
end
for line in ONE:gmatch '[^\n]+' do add_line(line, 1) end
for line in TWO:gmatch '[^\n]+' do add_line(line, 2) end
for name, steps in STEPS:gmatch '(%w+) *| ([^\n]+)' do Set.named[name].steps = steps end
for _, name in ipairs(ORDERED) do Set.named[name].ordered = true end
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
  local name = head:match '^%s*\\mathrm%s*(%b{})%s*$'
  return name and S.unbrace(name):gsub('\\_', '_') or S.trim(head), args
end

-- X^{a+b}  is  X  if the sum of these bits is one.  known  has the bits by their keys; anything else is no
-- such power, and nothing is returned.
function Set.power(text, known)
  local base, bits = S.unbrace(text):match '^(.-)%s*%^%s*(%b{})%s*$'
  if not base then return end
  bits = S.split(S.unbrace(bits), '+')
  for k, bit in ipairs(bits) do
    bits[k] = known[key(bit)]
    if not bits[k] then return end
  end
  return base:match '^%((.*%^.*)%)$' or base, bits
end

-- the text of a cell with its bits, as  Set.power  reads it; one that is a power has brackets
function Set.powered(text, bits)
  local names = {}
  for k, bit in ipairs(bits) do names[k] = Read.itself(bit) end
  local power = '^{' .. table.concat(names, '+') .. '}'
  return text:find('^', 1, true) and '{(' .. text .. ')' .. power .. '}' or text .. power
end

local TURNS = { rx = { [0] = 'id', 'sx', 'x', 'sxdg' }, ry = { [0] = 'id', 'sy', 'y', 'sydg' },
                rz = { [0] = 'id', 's', 'z', 'sdg' }, p = { [0] = 'id', 's', 'z', 'sdg' } }
-- A rotation by right angles is the gate that is such a rotation:  rz, { 'pi/2' }  ->  s, {}, 1 .  The number
-- counts the factors  e^{-i pi/4}  in front of the gate, for with a control they matter.  Any other gate is
-- itself.
function Set.turn(name, args)
  local angle = TURNS[name] and Arithmetic.value(Arithmetic.tree(args[1]))
  local quarters = angle and angle / (math.pi / 2)
  local whole = quarters and math.floor(quarters + .5)
  if whole and math.abs(quarters - whole) < 1e-9 then
    return TURNS[name][whole % 4], {}, name == 'p' and 0 or whole % 8
  end
  return name, args, 0
end

-- Each of these gates undoes itself, one with a single argument is a turn by it,  u  is three turns, and  dg
-- stands behind the name of what undoes another gate.
local SELF = S.set 'id x y z h hxy hyz hnxy hnxz hnyz swap xcx xcy ycy czswap'
-- The gate that undoes this one, with its arguments; nothing if there is none in the table.
function Set.inverse(name, args)
  local gate = Set.named[name]
  if not gate then return end
  if SELF[name] then return name, args end
  local back = {}
  for k, a in ipairs(args) do back[k] = '-(' .. a .. ')' end
  if name == 'u' then return name, { back[1], back[3], back[2] } end
  if gate.args == 1 then return name, back end
  local other = name:match '^(.+)dg$' or name .. 'dg'
  if Set.named[other] then return other, args end
end

-- h 1; rz(#1) 2  as a list of  { name, arguments, qubits }
function Set.read_steps(text, args)
  local out = {}
  for step in text:gmatch '[^;]+' do
    local head, qubits = step:match '^%s*(%S+)%s+(.-)%s*$'
    local base, inner = split_label(head)
    for k, a in ipairs(inner) do
      inner[k] = a:gsub('#(%d)', function(n) return args[tonumber(n)] end)
    end
    local on = {}
    for q in qubits:gmatch '%d' do on[#on + 1] = tonumber(q) end
    out[#out + 1] = { base, inner, on }
  end
  return out
end

-- the steps of a gate; nothing if it has none
function Set.steps(name, args)
  local gate = Set.named[name]
  return gate and gate.steps and Set.read_steps(gate.steps, args)
end

-- What a name of OpenQASM means, in the form of  Set.read_steps ; most names are one step.
function Set.meaning(name, args)
  if MEANS[name] then return Set.read_steps(MEANS[name], args) end
  local on = {}
  for k = 1, select(2, Set.size(name)) do on[k] = k end
  return { { name, args, on } }
end

-- the names of the controlled gates:  { cx = { 'x', 1 }, ... }
function Set.controlled() return SPLIT end

-- Is a name none that can stand in a formula?  Then it is upright.
local function is_word(name)
  local ends = name:find '__' or name:find '^_' or name:find '_$'
  return name:find '^%l[%w_]+$' or ends and name:find '^[%w_]+$'
end
-- How a gate is drawn.  Part  2  of a gate whose qubits are not side by side is  U[2](\theta) .
function Set.label(name, args, part)
  local gate = Set.named[name]
  if gate and #args == gate.args then
    local label = gate.label:gsub('#(%d)', function(n) return args[tonumber(n)] end)
    return part and gate.ordered and label .. '[' .. part .. ']' or label
  end
  local label = is_word(name) and '\\mathrm{' .. name:gsub('_', '\\_') .. '}' or name
  if part then label = label .. '[' .. part .. ']' end
  return #args > 0 and label .. '(' .. table.concat(args, ',') .. ')' or label
end

-- U[2](\theta)  ->  U(\theta), 2 ; a label that names no part  ->  itself
function Set.part(text)
  local head, part, tail = text:match '^(.-)%[(%d+)%]%f[%z(](.*)$'
  if not head then return text end
  return head .. tail, tonumber(part)
end

return Set
