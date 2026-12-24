-- tenkz2, angles: the arguments of gates, as formulas and in the words of arithmetic that every program
-- understands:  \frac{\pi}{2}  and  pi/2 ,  -2\theta_1  and  -2*theta_1 .
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Angle = {}

local GREEK = S.set [[
  alpha beta gamma delta epsilon varepsilon zeta eta theta vartheta iota kappa lambda mu nu xi pi
  rho sigma tau phi varphi chi psi omega]]

-- ---------------------------------------------------------------- formula -> words
-- one factor of a formula:  \frac{a}{b}  is  (a)/(b) , a bracket stays one
local function factor(s, i)
  local t, j = S.token(s, i)
  if t == '\\frac' or t == '\\tfrac' or t == '\\dfrac' then
    local a, k = S.token(s, s:match('^%s*()', j))
    local b, m = S.token(s, s:match('^%s*()', k))
    a, b = Angle.plain(S.unbrace(a)), Angle.plain(S.unbrace(b))
    return (a:find '[-+]' and '(' .. a .. ')' or a) .. '/' .. (b:find '%W' and '(' .. b .. ')' or b), m
  end
  if t:sub(1, 1) == '{' then return '(' .. Angle.plain(S.unbrace(t)) .. ')', j end
  if t:match '^%d$' then t = s:match('^[%d.]+', i); return t, i + #t end
  return t:gsub('^\\', ''), j
end

-- two factors side by side are multiplied; an index belongs to its name
function Angle.plain(s)
  local out, i, name = {}, 1, false
  while i <= #s do
    if s:sub(i, i):find '%s' then i = i + 1
    elseif s:sub(i, i) == '_' then
      local t, j = S.token(s, s:match('^_%s*()', i))
      out[#out], i = out[#out] .. '_' .. S.unbrace(t):gsub('%W', ''), j
    else
      local t, j = factor(s, i)
      if t ~= 'left' and t ~= 'right' and t ~= ',' then
        if t == 'cdot' then t = '*' end
        local thing = t:find '^[%w(.]'
        if thing and name then out[#out + 1] = '*' end
        out[#out + 1], name = t, t:find '[%w)]$' ~= nil
      end
      i = j
    end
  end
  return table.concat(out)
end

-- ---------------------------------------------------------------- words -> formula
-- numbers that a program writes for a fraction of pi are that fraction
local function fraction(s)
  local x = tonumber(s)
  for n = 1, x and #s > 6 and 64 or 0 do
    local k = x * n / math.pi
    local whole = math.floor(k + .5)
    if whole ~= 0 and math.abs(k - whole) < 1e-9 * n then
      local top = whole == 1 and '\\pi' or whole == -1 and '-\\pi' or whole .. '\\pi'
      return n == 1 and top or top .. '/' .. n
    end
  end
end

-- an expression of arithmetic as mathematics:  -3*pi/4  is  -\frac{3\pi}{4}
function Angle.tex(s)
  local done = fraction(s)
  if done then return done end
  s = s:gsub('%f[%w_](%a+)_?(%w*)', function(word, index)
    if GREEK[word] then word = '\\' .. word end
    return #index > 0 and Angle.indexed(word, index) or word .. ' '
  end)
  return (s:gsub('%*', ''):gsub('%s+$', ''):gsub('%s+([%)/+-])', '%1'))
end

-- a name with an index:  q_0  q_{12}
function Angle.indexed(name, k) return name .. (#tostring(k) > 1 and '_{' .. k .. '}' or '_' .. k) end

-- the number, or nothing if it has a name
function Angle.value(s)
  local ok, x = pcall(Number.value, s)
  return ok and x or nil
end

return Angle
