-- tenkz2, numbers: arithmetic, points and loops.
--
-- The values of variables are numbers or points.  Angles are in degrees.  An environment is a
-- table from names to values, or nil.
local S = require_tenkz 'syntax'
local Number = {}

-- ---------------------------------------------------------------- expressions
local FUN = {
  pi = math.pi, sqrt = math.sqrt, abs = math.abs, min = math.min, max = math.max,
  floor = math.floor, ceil = math.ceil, exp = math.exp, log = math.log,
  mod = function(a, b) return a - b * math.floor(a / b + 1e-9) end,
  sin = function(a) return math.sin(math.rad(a)) end,
  cos = function(a) return math.cos(math.rad(a)) end,
  tan = function(a) return math.tan(math.rad(a)) end,
  atan = function(y, x) return math.deg(math.atan(y, x or 1)) end,
}

-- TeX and mathematics as Lua:  \le  !=  2x  2(x+1)
local REWRITE = {
  { '\\le%s*', '<=' }, { '\\ge%s*', '>=' }, { '\\ne%s*', '~=' }, { '!=', '~=' }, { '\\cdot%s*', '*' },
  { '\\(%a+)', '%1' }, { '{', '(' }, { '}', ')' },
  { '(%d)%s*([%a(])', '%1*%2' }, { '%*(and%A)', ' %1' }, { '%*(or%A)', ' %1' },
}
local compiled = {}
local function compile(expr)
  local e = expr
  for _, r in ipairs(REWRITE) do e = e:gsub(r[1], r[2]) end
  local strange = e:find('["\'%[;]') or e:find 'function'
  return not strange and load('local _ENV = ... ; return ' .. e, '=expression', 't')
    or S.fail('cannot read the expression  %s', expr)
end

function Number.value(expr, env)
  compiled[expr] = compiled[expr] or compile(expr)
  local scope = setmetatable({}, { __index = function(_, k)
    local x = env and env[k]
    if x == nil then x = FUN[k] end
    return x
  end })
  local ok, v = pcall(compiled[expr], scope)
  if not ok or v == nil then S.fail('cannot evaluate  %s', expr) end
  return v
end

-- ---------------------------------------------------------------- points
-- (x,y)  (x,y,z)  or, with an angle and a distance,  (angle:radius)
local function tuple(s, env)
  local inner = s:sub(2, -2)
  local polar = S.divide(inner, ':')
  local p = {}
  if #polar == 2 then
    local angle, radius = Number.value(polar[1], env), Number.value(polar[2], env)
    return { radius * FUN.cos(angle), radius * FUN.sin(angle) }
  end
  for i, x in ipairs(S.list(inner)) do p[i] = Number.value(x, env) end
  return p
end

-- A point, the name of one, or a sum of both:  p + (1,0) + (45:.5) .  Anything else gives nil.
local function point(s, env)
  local sum
  for _, part in ipairs(S.divide(s, '+')) do
    part = S.trim(part)
    local p = env and type(env[part]) == 'table' and env[part] or part:match '^%b()$' and tuple(part, env)
    if not p then return nil end
    sum = sum or {}
    for i, x in ipairs(p) do sum[i] = (sum[i] or 0) + x end
  end
  return sum
end
function Number.is_point(s, env) return point(s, env) ~= nil end
function Number.point(s, env)
  return point(s, env) or S.fail('a site is written (x,y), (x,y,z) or (angle:radius), not  %s', s)
end

-- ---------------------------------------------------------------- loops
-- the values of  1..4 ,  0..x..2 ,  1,3,7  or  (0,0),(1,2)
local function range(s, env)
  local a, b = s:match '^(.-)%.%.(.*)$'
  local out = {}
  if not a then
    for i, x in ipairs(S.list(s)) do
      local p = point(x, env)
      out[i] = p and #p > 1 and p or Number.value(x, env)
    end
    return out
  end
  local last, step = b:match '^(.-)%.%.(.*)$'
  step = step and Number.value(step, env) or 1
  for v = Number.value(a, env), Number.value(last or b, env), step do out[#out + 1] = v end
  return out
end

-- Visits all values of  x=1..4, y=0..x, p=(x,y)  with a condition; later ranges may use the
-- earlier variables, and a range of one value is a definition.
function Number.each(bindings, where, env, visit)
  local vars, inner = S.options(bindings), setmetatable({}, { __index = env })
  where = where and where:gsub('([^<>~!=])=([^=])', '%1==%2')
  local function go(k)
    if not vars[k] then
      if not where or Number.value(where, inner) then visit(inner, vars) end
      return
    end
    local values = vars[k].value or S.fail('\\for needs a range:  %s', bindings)
    for _, v in ipairs(range(values, inner)) do
      inner[vars[k].key] = v
      go(k + 1)
    end
    inner[vars[k].key] = nil
  end
  go(1)
end

-- the variables of  d=5, a=(0,0)  as an environment
function Number.define(bindings)
  local out = {}
  Number.each(bindings, nil, nil, function(env, vars)
    for _, v in ipairs(vars) do out[v.key] = env[v.key] end
  end)
  return out
end

-- ---------------------------------------------------------------- variables in a text
-- The longest expression that begins at i:  where it ends, and whether it has a variable.
local expression

local function arguments(s, i, env)
  local bound = false
  repeat
    local j, b = expression(s, i, env)
    if not j then return nil end
    bound = bound or b
    local sign, k = s:match('^%s*([,)])()', j)
    i = k
    if sign == ')' then return i, bound end
  until not sign
end

local function operand(s, i, env)
  i = s:match('^%s*()', i)
  local j = s:match('^%d+%.%d+()', i) or s:match('^%d+()', i)
  if j then return j, false end
  if s:sub(i, i) == '-' then return operand(s, i + 1, env) end
  if s:sub(i, i) == '(' then
    local k, bound = expression(s, i + 1, env)
    return k and s:match('^%s*%)()', k), bound
  end
  local word, k = s:match('^(%a+)()', i)
  if not word then return nil end
  if type(env[word]) == 'number' then return k, true end
  if type(FUN[word]) == 'function' and s:sub(k, k) == '(' then return arguments(s, k + 1, env) end
end

function expression(s, i, env)
  local j, bound = operand(s, i, env)
  while j do
    local k = s:match('^%s*[%+%-%*/]()', j)
    local e, b
    if k then e, b = operand(s, k, env) end
    if not e then return j, bound end
    j, bound = e, bound or b
  end
end

-- a value as text; behind _ or ^ a long one needs braces
local function write(v, script)
  if type(v) == 'table' then
    local out = {}
    for i, x in ipairs(v) do out[i] = write(x) end
    return '(' .. table.concat(out, ',') .. ')'
  end
  local s = ('%.14g'):format(v)
  if s == '-0' then s = '0' end
  return script and #s > 1 and '{' .. s .. '}' or s
end

-- Replaces variables, and expressions with variables, by their values:  A_{x+1} , bend=-25*s .
-- A word is a variable as a whole or not at all; behind _ and ^ only one word is meant.
function Number.fill(s, env)
  if not env then return s end
  local out, i, before = {}, 1, '('
  while i <= #s do
    local t, j = S.token(s, i)
    local script = before == '_' or before == '^'
    if t:sub(1, 1) == '{' then t = '{' .. Number.fill(t:sub(2, -2), env) .. '}'
    elseif #t > 1 and t:sub(1, 1) == '"' then
      t = t:gsub('%$([^$]*)%$', function(x) return '$' .. Number.fill(x, env) .. '$' end)
    elseif t == '(' and before:match '[%w)}]%s?$' then     -- H(x) : x stands in the brackets of H
    elseif t:match '^[%w(]' or t == '-' and before:match '[(,{=:[<>]' then
      local word = s:match('^%a+', i)
      local k, bound
      if not script then k, bound = expression(s, i, env) end
      if bound then t, j = write(Number.value(s:sub(i, k - 1), env)), k
      elseif word then
        t, j = env[word] ~= nil and write(env[word], script) or word, i + #word
      elseif t:match '^%d' then t = s:match('^[%d.]+', i); j = i + #t end
    elseif t:match '^\\%a' then t = t .. ' ' end
    out[#out + 1] = t
    if not t:match '^%s+$' then before = t end
    i = j
  end
  return table.concat(out)
end

return Number
