-- tenkz2, numbers: arithmetic, points and loops.
--
-- The values of variables are numbers, points or functions.  Angles are in degrees.  An environment is
-- a table from names to values, or nil.
local S = require_tenkz 'syntax'
local Number = {}

-- ---------------------------------------------------------------- points as values
-- (x,y)  (x,y,z)  or, with an angle and a distance,  (angle:radius) ;  p + q , 2 p , -p , p / 2
local Point = {}
local function each(p, q, f)
  local out = {}
  for i = 1, math.max(#p, #q) do out[i] = f(p[i] or 0, q[i] or 0) end
  return setmetatable(out, Point)
end
local function scaled(p, t) return each(p, {}, function(x) return x * t end) end
function Point.__add(p, q) return each(p, q, function(x, y) return x + y end) end
function Point.__sub(p, q) return each(p, q, function(x, y) return x - y end) end
function Point.__mul(p, q) if type(p) == 'number' then p, q = q, p end; return scaled(p, q) end
function Point.__div(p, t) return scaled(p, 1 / t) end
function Point.__unm(p) return scaled(p, -1) end

-- ---------------------------------------------------------------- expressions
local FUN = {
  pi = math.pi, sqrt = math.sqrt, abs = math.abs, min = math.min, max = math.max,
  floor = math.floor, ceil = math.ceil, exp = math.exp, log = math.log,
  mod = function(a, b) return a - b * math.floor(a / b + 1e-9) end,
  sin = function(a) return math.sin(math.rad(a)) end,
  cos = function(a) return math.cos(math.rad(a)) end,
  tan = function(a) return math.tan(math.rad(a)) end,
  atan = function(y, x) return math.deg(math.atan(y, x or 1)) end,
  dot = function(p, q) return p[1] * q[1] + p[2] * q[2] + (p[3] or 0) * (q[3] or 0) end,
}
function FUN.point_(...) return setmetatable({ ... }, Point) end
function FUN.polar_(angle, radius) return FUN.point_(radius * FUN.cos(angle), radius * FUN.sin(angle)) end

-- TeX and mathematics as Lua:  \le  !=  2x  2(x+1) ;  (--1)  is  (-x)  with -1 for x;  a bracket with a
-- comma or a colon that is not behind a name is a point
local REWRITE = {
  { '\\le%s*', '<=' }, { '\\ge%s*', '>=' }, { '\\ne%s*', '~=' }, { '!=', '~=' }, { '\\cdot%s*', '*' },
  { '\\(%a+)', '%1' }, { '{', '(' }, { '}', ')' },
  { '([,(:]%s*)%-%-', '%1- -' }, { '(%d)%s*([%a(])', '%1*%2' }, { '%*(and%A)', ' %1' }, { '%*(or%A)', ' %1' },
}
local WORDS = S.set 'and or not'
local with_points
function with_points(e)
  return (e:gsub('()(%b())', function(i, inside)
    local word, body = e:sub(1, i - 1):match '([%w_]+)%s*$', inside:sub(2, -2)
    local inner, polar = with_points(body), S.divide(body, ':')
    if word and not WORDS[word] then return '(' .. inner .. ')'
    elseif #polar == 2 then return ('polar_(%s,%s)'):format(with_points(polar[1]), with_points(polar[2])) end
    return (#S.list(body) > 1 and 'point_(' or '(') .. inner .. ')'
  end))
end

local compiled = {}
local function compile(expr)
  local e = expr
  for _, r in ipairs(REWRITE) do e = e:gsub(r[1], r[2]) end
  local strange = e:find('["\'%[;]') or e:find 'function' or e:find('--', 1, true)
  return not strange and load('local _ENV = ... ; return ' .. with_points(e), '=expression', 't')
    or S.fail('cannot read the expression  %s', expr)
end

-- the value of an expression, with the variables and functions of  env  if there are any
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

-- could it be a point?  It has a bracket, or a variable that is one
local function may_be_point(s, env)
  if s:find '%(' then return true end
  for word in s:gmatch '%a+' do if type(env and env[word]) == 'table' then return true end end
end

-- the point that a text means, if it is one;  (3)  is a point of a line
local function point(s, env)
  if s:match '^%b()$' then
    local v = Number.value(s, env)
    return type(v) == 'table' and v or { v }
  end
  if not may_be_point(s, env) then return nil end
  local ok, v = pcall(Number.value, s, env)
  return ok and type(v) == 'table' and v or nil
end
-- is it a point, and which one
function Number.is_point(s, env) return point(S.trim(s), env) ~= nil end
function Number.point(s, env)
  return point(S.trim(s), env) or S.fail('a site is written (x,y), (x,y,z) or (angle:radius), not  %s', s)
end

-- ---------------------------------------------------------------- loops
-- the values of  1..4 ,  0..x..2 ,  1,3,7  or  (0,0),(1,2)
function Number.values(s, env)
  local a, b = s:match '^(.-)%.%.(.*)$'
  local out = {}
  if not a then
    for i, x in ipairs(S.list(s)) do out[i] = Number.value(x, env) end
    return out
  end
  local last, step = b:match '^(.-)%.%.(.*)$'
  step = step and Number.value(step, env) or 1
  for v = Number.value(a, env), Number.value(last or b, env), step do out[#out + 1] = v end
  return out
end

-- x=1,3, y=0..x  are the variables x and y: what has no name goes on with the list before it.  Several
-- in brackets are the coordinates of a point:  (x,y)={(0,0),(1,2)}
local function variables(text)
  local vars = {}
  for _, o in ipairs(S.options(text)) do
    if o.value then
      local inside = o.key:match '^%((.*)%)$'
      vars[#vars + 1] = { key = o.key, value = o.value, names = S.list(inside or o.key), is_point = inside }
    elseif #vars > 0 then vars[#vars].value = vars[#vars].value .. ',' .. o.key
    else S.fail('\\for needs a range:  %s', text) end
  end
  return vars
end

-- Visits all values of  x=1..4, y=0..x, p=(x,y)  with a condition; later ranges may use the
-- earlier variables, and a range of one value is a definition.  visit  gets the environment and the names
-- of the variables in their order.
function Number.each(bindings, where, env, visit)
  local vars, inner, names = variables(bindings), setmetatable({}, { __index = env }), {}
  for _, var in ipairs(vars) do table.move(var.names, 1, #var.names, #names + 1, names) end
  where = where and where:gsub('([^<>~!=])=([^=])', '%1==%2')
  local function go(k)
    if not vars[k] then
      if not where or Number.value(where, inner) then visit(inner, names) end
      return
    end
    local var = vars[k]
    for _, v in ipairs(Number.values(var.value, inner)) do
      if var.is_point and (type(v) ~= 'table' or #v ~= #var.names) then
        S.fail('%s  needs points with %d coordinates, not  %s', var.key, #var.names, var.value)
      end
      for i, name in ipairs(var.names) do inner[name] = var.is_point and v[i] or not var.is_point and v end
      go(k + 1)
    end
    for _, name in ipairs(var.names) do inner[name] = nil end
  end
  go(1)
end

-- the variables and functions of  d=5, a=(0,0), p(k)=(60*k:d)  as an environment
function Number.define(bindings)
  local out = {}
  for _, v in ipairs(variables(bindings)) do
    local name, names = v.key:match '^(%a%w*)%s*(%b())$'
    if name then
      names = S.list(names:sub(2, -2))
      out[name] = function(...)
        local inner = setmetatable({}, { __index = out })
        for i, x in ipairs { ... } do inner[names[i] or i] = x end
        return Number.value(v.value, inner)
      end
    else out[v.key] = Number.values(v.value, out)[1] end
  end
  return out
end

-- ---------------------------------------------------------------- variables in a text
-- The longest expression that begins at i:  where it ends, and whether it has a variable.
local expression

-- what stands between brackets, up to the closing one
local function arguments(s, i, env)
  local bound = false
  repeat
    local j, b = expression(s, i, env)
    if not j then return nil end
    bound = bound or b
    local sign, k = s:match('^%s*([,:)])()', j)
    i = k
    if sign == ')' then return i, bound end
  until not sign
end

local function operand(s, i, env)
  i = s:match('^%s*()', i)
  local j = s:match('^%d+%.%d+()', i) or s:match('^%d+()', i)
  if j then return j, false end
  if s:match('^%-[^%-]', i) then return operand(s, i + 1, env) end
  if s:sub(i, i) == '(' then return arguments(s, i + 1, env) end
  local word, k = s:match('^(%a+)()', i)
  if not word then return nil end
  local kind = type(env[word])
  if kind == 'number' or kind == 'table' then return k, true end
  if s:sub(k, k) ~= '(' or not (kind == 'function' or type(FUN[word]) == 'function') then return nil end
  local j, bound = arguments(s, k + 1, env)
  return j, bound or kind == 'function'
end

function expression(s, i, env)
  local j, bound = operand(s, i, env)
  while j do
    local k = not s:find('^%s*%-%-', j) and s:match('^%s*[%+%-%*/]()', j)          -- p--q  is a wire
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
Number.text = write                                -- (1,2)  for a point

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
    elseif t:match '^[%w(]' or t == '-' and before:match '[(,{=:[<>]$' then
      local word = s:match('^%a+', i)
      local k, bound
      if not script then k, bound = expression(s, i, env) end
      if k and s:sub(i, k - 1):match '^%b()$' then bound = false end    -- its parts are read by themselves
      if bound then t, j = write(Number.value(s:sub(i, k - 1), env)), k
      elseif word then
        local v = env[word]
        t, j = (type(v) == 'number' or type(v) == 'table') and write(v, script) or word, i + #word
      elseif t:match '^%d' then t = s:match('^[%d.]+', i); j = i + #t end
    elseif t:match '^\\%a' then t = t .. ' ' end
    out[#out + 1] = t
    if not t:match '^%s+$' then before = t end
    i = j
  end
  return table.concat(out)
end

return Number
