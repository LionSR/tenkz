-- tenkz2, angles: the arguments of gates, as formulas and in the words of arithmetic that every program
-- understands.  A name has its accent in front of it, and its indices and primes behind it.
--
--   \frac{\pi}{2}   pi/2               \sin\theta    sin(theta)
--   -2\theta_1^2    -2*theta_1**2      \hat n'       hat_n_prime
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Angle = {}

local GREEK = S.set [[
  alpha beta gamma delta epsilon varepsilon zeta eta theta vartheta iota kappa lambda mu nu xi pi
  rho sigma tau phi varphi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Phi Psi Omega]]
local FUNCTION = S.set 'sin cos tan exp sqrt log'
local ACCENT = S.set 'hat vec bar tilde dot'
local UPRIGHT = S.set 'mathrm text textrm operatorname'
-- the other commands and signs of a formula
local WORD = { left = '', right = '', [','] = '', ['\\,'] = '',
               cdot = '*', times = '*', ['^'] = '**', ln = 'log' }

-- ---------------------------------------------------------------- formula -> words
-- an expression as one factor
local function bracket(s) return s:find '[^%w_.]' and '(' .. s .. ')' or s end

-- the factor of a formula at a place, and the place behind it
local function factor(s, i)
  local t, j = S.token(s, i)
  local word = t:match '^\\(%a+)$'
  local function argument()
    local x
    x, j = S.token(s, s:match('^%s*()', j))
    return S.unbrace(x)
  end
  if word == 'frac' or word == 'tfrac' or word == 'dfrac' then
    local a = Angle.plain(argument())
    return (a:find '[-+]' and '(' .. a .. ')' or a) .. '/' .. bracket(Angle.plain(argument())), j
  elseif UPRIGHT[word] then return argument(), j
  elseif ACCENT[word] then return word .. '_' .. Angle.plain(argument()), j
  elseif word and not (GREEK[word] or FUNCTION[word] or WORD[word]) then
    S.fail('nobody knows what  %s  is in the angle  %s', t, s)
  elseif t:sub(1, 1) == '{' then return bracket(Angle.plain(S.unbrace(t))), j
  elseif t:find '^%d$' then
    t = s:match('^[%d.]+', i)
    return t, i + #t
  end
  return WORD[t] or word and (WORD[word] or word) or t, j
end

-- Two factors side by side are multiplied; what stands behind a function is its argument.
function Angle.plain(s)
  local out, i, ends = {}, 1, false                -- does a factor end here?
  while i <= #s do
    local c = s:sub(i, i)
    if c:find '%s' then i = i + 1
    elseif c == "'" and ends then out[#out], i = out[#out] .. '_prime', i + 1
    elseif c == '_' and ends then
      local t, j = S.token(s, s:match('^_%s*()', i))
      out[#out], i = out[#out] .. '_' .. S.unbrace(t):gsub('%W+', '_'), j
    else
      local t, j = factor(s, i)
      if t == 'e' and s:find('^%s*^', j) then t, j = 'exp', s:match('^%s*^()', j) end
      if t:find '[^%w_%s().*/+-]' or t == '**' and FUNCTION[out[#out]] then
        S.fail('nobody knows what  %s  is in the angle  %s', s:sub(i, j - 1), s)
      end
      if FUNCTION[out[#out]] and t:find '^[^(]' then t = '(' .. t .. ')' end
      if t:find '^[%w(.]' and ends then out[#out + 1] = '*' end
      if t ~= '' then out[#out + 1], ends = t, t:find '[%w)]$' ~= nil and not FUNCTION[t] end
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

-- a name with an index:  q_0  q_{12}
function Angle.indexed(name, k) return name .. (#tostring(k) > 1 and '_{' .. k .. '}' or '_' .. k) end

--  hat_theta_1_prime  ->  \hat{\theta}_1'
local function name_as_formula(name)
  local parts, index, primes = S.split(name:gsub('^(%a+)(%d+)$', '%1_%2'), '_'), {}, ''
  local accent = #parts > 1 and ACCENT[parts[1]] and table.remove(parts, 1)
  for k = 2, #parts do
    if parts[k] == 'prime' then primes = primes .. "'" else index[#index + 1] = parts[k] end
  end
  local word = parts[1]
  if GREEK[word] then word = '\\' .. word elseif #word ~= 1 then word = '\\mathrm{' .. word .. '}' end
  if accent then word = '\\' .. accent .. '{' .. word .. '}' end
  return (#index > 0 and Angle.indexed(word, table.concat(index, ',')) or word) .. primes
end

-- 1e-3  as  1*10**(-3)
local function tens(s)
  return (s:gsub('%f[%w_.]([%d.]+)[eE]%+?(%-?%d+)%f[^%w_]', '%1*10**(%2)'))
end

local function power(x) return '^{' .. (x:match '^%((.*)%)$' or x) .. '}' end

-- an expression of arithmetic as mathematics:  -3*pi/4  is  -3\pi/4
function Angle.tex(s)
  local done = fraction(s)
  if done then return done end
  s = tens(s):gsub('%f[%a_]([%a_][%w_]*)', function(name)
    return FUNCTION[name] and '\\' .. name or name_as_formula(name) .. ' '
  end)
  s = s:gsub('%*%*%s*(%b())', power):gsub('%*%*%s*([%w_.\\]+)', power)
  s = s:gsub('\\sqrt%s*(%b())', function(x) return '\\sqrt{' .. x:sub(2, -2) .. '}' end)
  s = s:gsub('(%d)%s*%*%s*(%d)', '%1\\cdot %2'):gsub('%*', '')
  return (s:gsub('%s+$', ''):gsub("%s+([^%w\\])", '%1'))
end

-- ---------------------------------------------------------------- words
-- the same with  put(name)  in place of every name in it that stands for a number
function Angle.renamed(s, put)
  return (s:gsub('%f[%w_]([%a_][%w_]*)()', function(name, behind)
    if name ~= 'pi' and not s:find('^%s*%(', behind) then return put(name) end
  end))
end

local RADIANS = { sin = math.sin, cos = math.cos, tan = math.tan }
-- the number, or nothing if it has a name
function Angle.value(s)
  local ok, x = pcall(Number.value, tens(s):gsub('%*%*', '^'), RADIANS)
  return ok and x or nil
end

return Angle
