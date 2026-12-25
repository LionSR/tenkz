-- tenkz2, matrix: what gates do, in numbers.  The table of gates has their matrices in the words of Python,
-- which are Lua too once  [ ]  is  { }  and  2j  is  2*j .
--
--   number   { real part, imaginary part }
--   matrix   its rows
local Arithmetic = require_tenkz 'arithmetic'
local Set = require_tenkz 'gateset'
local Matrix = {}

-- ---------------------------------------------------------------- numbers and matrices
local number, matrix = {}, {}
local function complex(re, im) return setmetatable({ re, im }, number) end
local function as_number(x) return type(x) == 'number' and complex(x, 0) or x end

function number.__add(x, y)
  x, y = as_number(x), as_number(y)
  return complex(x[1] + y[1], x[2] + y[2])
end
function number.__sub(x, y) return x + -1 * y end
function number.__unm(x) return -1 * x end
function number.__mul(x, y)
  if getmetatable(y) == matrix then return y * x end
  x, y = as_number(x), as_number(y)
  return complex(x[1] * y[1] - x[2] * y[2], x[1] * y[2] + x[2] * y[1])
end

-- the matrix with the entries  f(row, column)
local function build(rows, columns, f)
  local out = setmetatable({}, matrix)
  for i = 1, rows do
    out[i] = {}
    for k = 1, columns do out[i][k] = as_number(f(i, k)) end
  end
  return out
end
function matrix.__add(a, b) return build(#a, #a[1], function(i, k) return a[i][k] + b[i][k] end) end
function matrix.__sub(a, b) return a + b * -1 end
function matrix.__div(a, x) return a * (1 / x) end
function matrix.__mul(a, x)                        -- one of them is a number
  if getmetatable(a) ~= matrix then a, x = x, a end
  return build(#a, #a[1], function(i, k) return a[i][k] * x end)
end

local function identity(n) return build(n, n, function(i, k) return i == k and 1 or 0 end) end
local function kron(a, b)
  local n, m = #b, #b[1]
  return build(#a * n, #a[1] * m, function(i, k)
    return a[(i - 1) // n + 1][(k - 1) // m + 1] * b[(i - 1) % n + 1][(k - 1) % m + 1]
  end)
end

local function exponential(x)
  x = as_number(x)
  return complex(math.exp(x[1]) * math.cos(x[2]), math.exp(x[1]) * math.sin(x[2]))
end

-- ---------------------------------------------------------------- the table
local HALF, WORDS = math.sqrt(.5), nil
WORDS = { cos = math.cos, sin = math.sin, exp = exponential, eye = identity, kron = kron, j = complex(0, 1),
          r = HALF, t = complex(.5, .5), u = complex(.5, -.5) }

-- the matrix of a gate; its first qubit is the first factor
local function matrix_of(name, args)
  local text = Set.named[name].matrix:gsub('%[', '{'):gsub('%]', '}'):gsub('([%d.]+)j', '(%1*j)')
  local env = setmetatable({ a = args[1], b = args[2], c = args[3] }, { __index = WORDS })
  local m = load('return ' .. text, name, 't', env)()
  return build(#m, #m[1], function(i, k) return m[i][k] end)
end
for _, name in ipairs { 'x', 'y', 'z' } do WORDS[name:upper()] = matrix_of(name, {}) end

-- ---------------------------------------------------------------- circuits
-- The matrix behind one more operation on  n  qubits; the first of them is the first factor.
local function after(m, op, n)
  local args, act, masks = {}, nil, {}
  for k, a in ipairs(op.args) do args[k] = Arithmetic.value(Arithmetic.tree(a)) end
  act = matrix_of(op.gate, args)
  local function mask(q) return 1 << n - q end
  for k, q in ipairs(op.on) do masks[k] = mask(q) end
  local function acts(i)
    for _, q in ipairs(op.controls) do if i & mask(q) == 0 then return false end end
    for _, q in ipairs(op.open) do if i & mask(q) ~= 0 then return false end end
    return true
  end
  -- the bits of the operation in a row  i  as a number, and the row with other ones
  local function bits(i)
    local out = 0
    for _, b in ipairs(masks) do out = out << 1 | (i & b ~= 0 and 1 or 0) end
    return out
  end
  local function with(i, value)
    for k, b in ipairs(masks) do i = value >> #masks - k & 1 == 1 and i | b or i & ~b end
    return i
  end
  return build(#m, #m, function(row, column)
    local i, sum = row - 1, complex(0, 0)
    if not acts(i) then return m[row][column] end
    for value = 0, #act - 1 do sum = sum + act[bits(i) + 1][value + 1] * m[with(i, value) + 1][column] end
    return sum
  end)
end

-- The matrix of a circuit of gates of the table, whose arguments are numbers.
local function of_program(program)
  local n = #program.qubits
  local m = identity(1 << n)
  for _, op in ipairs(program) do if op.gate ~= 'barrier' then m = after(m, op, n) end end
  return m
end

-- Do two circuits of gates do the same?  They may differ by a phase if it is not  exact .
function Matrix.same(p, q, exact)
  local a, b = of_program(p), of_program(q)
  local phase, distance = complex(0, 0), 0
  for i = 1, #a do for k = 1, #a do
    phase = phase + complex(a[i][k][1], -a[i][k][2]) * b[i][k]
  end end
  phase = exact and complex(1, 0) or phase * (1 / #a)
  for i = 1, #a do for k = 1, #a do
    local d = b[i][k] - phase * a[i][k]
    distance = math.max(distance, math.abs(d[1]), math.abs(d[2]))
  end end
  return distance < 1e-9
end

return Matrix
