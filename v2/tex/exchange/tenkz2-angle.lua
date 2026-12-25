-- tenkz2, angles: the arguments of gates, as formulas and in the words of  arithmetic .  A name has its
-- accent in front of it, and its indices and primes behind it.
--
--   \frac{\pi}{2}   pi/2               \sin\theta    sin(theta)
--   -2\theta_1^2    -2*theta_1**2      \hat n'       hat_n_prime
--
-- Other programs have more names than there are such formulas:  theta1  is drawn as  \theta_1  too.  Where
-- this would make two names one, see  Angle.exact , it is  \mathrm{theta1} .
local S = require_tenkz 'syntax'
local Arithmetic = require_tenkz 'arithmetic'
local Angle = {}

local GREEK = S.set [[
  alpha beta gamma delta epsilon varepsilon zeta eta theta vartheta iota kappa lambda mu nu xi pi
  rho sigma tau phi varphi chi psi omega Gamma Delta Theta Lambda Xi Pi Sigma Phi Psi Omega]]
local FUNCTION, BINDS = Arithmetic.functions, Arithmetic.binds
local ACCENT = S.set 'hat vec bar tilde dot'
local UPRIGHT = S.set 'mathrm text textrm operatorname'
-- the other commands and signs of a formula
local WORD = { left = '', right = '', [','] = '', ['\\,'] = '',
               cdot = '*', times = '*', ['^'] = '**', ln = 'log' }

-- ---------------------------------------------------------------- formula -> words
-- an expression as one factor
local function bracket(s) return s:find '[^%w_.]' and '(' .. s .. ')' or s end

-- the factor of a formula at a place, and the place behind it
local words_of
local function factor(s, i)
  local t, j = S.token(s, i)
  local word = t:match '^\\(%a+)$'
  local function argument()
    local x
    x, j = S.token(s, s:match('^%s*()', j))
    return S.unbrace(x)
  end
  if word == 'frac' or word == 'tfrac' or word == 'dfrac' then
    local a = bracket(words_of(argument()))
    return '(' .. a .. '/' .. bracket(words_of(argument())) .. ')', j
  elseif UPRIGHT[word] then return argument():gsub('\\_', '_'), j
  elseif ACCENT[word] then return word .. '_' .. words_of(argument()), j
  elseif word and not (GREEK[word] or FUNCTION[word] or WORD[word]) then
    S.fail('nobody knows what  %s  is in the angle  %s', t, s)
  elseif t:sub(1, 1) == '{' then return bracket(words_of(S.unbrace(t))), j
  elseif t:find '^%d$' then
    t = s:match('^[%d.]+', i)
    if s:find('^e%-?%d', i + #t) then S.fail('a power of ten is written  10^{-3} , not as in  %s', s) end
    return t, i + #t
  end
  return WORD[t] or word and (WORD[word] or word) or t, j
end

-- What stands behind a function is its argument.  If it has no brackets, then nothing may follow that others
-- would take for a part of it, as in  \sin 2\theta .
local function check_argument(s, t, j)
  if not t:find '^%(' and not s:find('^%s*$', j) and not s:find('^%s*[+)-]', j)
      and not FUNCTION[s:match('^%s*\\(%a+)', j)] then
    S.fail('where does the argument end in  %s ?  Put it in brackets', s)
  end
end

-- The words of a formula, with more brackets than they need.  Two factors side by side are multiplied.
function words_of(s)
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
      if FUNCTION[out[#out]] and t ~= '' then
        if out[#out] ~= 'exp' and out[#out] ~= 'sqrt' then check_argument(s, t, j) end
        if t:find '^[^(]' then t = '(' .. t .. ')' end
      end
      if t:find '^[%w_(.]' and ends then out[#out + 1] = '*' end
      if t ~= '' then out[#out + 1], ends = t, t:find '[%w_)]$' ~= nil and not FUNCTION[t] end
      i = j
    end
  end
  return table.concat(out)
end

-- the angle of a formula
function Angle.plain(s)
  return Arithmetic.plain(words_of(s)) or S.fail('nobody can work out the angle  %s', s)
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

local function exact_formula(name) return '\\mathrm{' .. name:gsub('_', '\\_') .. '}' end

--  hat_theta_1_prime  ->  \hat{\theta}_1'
local function name_as_formula(name)
  if name:find '__' or name:find '^_' or name:find '_$' then
    return exact_formula(name)
  end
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

-- Which of the names in some expressions have to be written as they are: those whose formula nobody can read,
-- and those whose formula is read as another name, if one more of them is read so.
function Angle.exact(expressions)
  local read, many, exact = {}, {}, {}
  for _, s in ipairs(expressions) do
    Arithmetic.renamed(Arithmetic.tree(s), function(name)
      if read[name] ~= nil then return end
      local ok, back = pcall(Angle.plain, name_as_formula(name))
      read[name] = ok and back:match '^[%a_][%w_]*$' or false
      if read[name] then many[back] = (many[back] or 0) + 1 end
    end)
  end
  for name, back in pairs(read) do exact[name] = not back or back ~= name and many[back] > 1 end
  return exact
end

-- Each of these gives the formula of a tree and how strongly it holds together.
local WRITE = {}
local HELD = BINDS['**'] + 1                       -- nothing can take it apart

-- the formula of a tree, in brackets if it does not bind so strongly
local function formula(tree, least)
  local out, binds = (WRITE[tree[1]] or WRITE.call)(tree)
  return binds < least and '(' .. out .. ')' or out
end
-- the same behind a sign, where no other one may stand
local function behind(tree, least)
  local out = formula(tree, least)
  return out:find '^%-' and '(' .. out .. ')' or out
end

function WRITE.number(tree)
  local digits, power = tree[2]:match '^([%d.]+)[eE]?%+?(%-?%d*)$'
  digits = digits:gsub('^%.', '0.'):gsub('%.$', '')
  if power == '' then return digits, HELD end
  power = '10^{' .. power .. '}'
  if tonumber(digits) == 1 then return power, BINDS['**'] end
  return digits .. '\\cdot ' .. power, BINDS['*']
end
function WRITE.name(tree)
  return name_as_formula(tree[2]), tree[2] == 'e' and BINDS['**'] or HELD         -- e^x  is a function
end
function WRITE.exact(tree) return exact_formula(tree[2]), HELD end
function WRITE.call(tree)                          -- the functions
  if tree[1] == 'sqrt' then return '\\sqrt{' .. formula(tree[2], 0) .. '}', BINDS['**'] end
  return '\\' .. tree[1] .. '(' .. formula(tree[2], 0) .. ')', BINDS['**']
end
WRITE['-'] = function(tree)
  if not tree[3] then return '-' .. behind(tree[2], BINDS.minus), BINDS.minus end
  return formula(tree[2], BINDS['-']) .. '-' .. behind(tree[3], BINDS['*']), BINDS['-']
end
WRITE['+'] = function(tree)
  return formula(tree[2], BINDS['+']) .. '+' .. behind(tree[3], BINDS['*']), BINDS['+']
end
-- a quotient in front of a factor has brackets:  (1/2)\pi
WRITE['*'] = function(tree)
  local a, b = formula(tree[2], tree[2][1] == '/' and HELD or BINDS['*']), behind(tree[3], BINDS['*'] + 1)
  local apart = b:find '^%d' or a:find '%d$' and b:find '^e%f[^%w_]'               -- 2e-3  is a number
  local sign = apart and '\\cdot ' or a:find '\\%a+$' and b:find '^%a' and ' ' or ''
  return a .. sign .. b, BINDS['*']
end
WRITE['/'] = function(tree)
  return formula(tree[2], BINDS['/']) .. '/' .. behind(tree[3], BINDS['/'] + 1), BINDS['/']
end
WRITE['**'] = function(tree)
  return formula(tree[2], HELD) .. '^{' .. formula(tree[3], 0) .. '}', BINDS['**']
end

-- An expression of arithmetic as mathematics:  -3*pi/4  is  -3\pi/4 .  The names in  exact  are written as
-- they are.
function Angle.tex(s, exact)
  local function put(name) return exact[name] and { 'exact', name } end
  return fraction(s) or formula(Arithmetic.renamed(Arithmetic.tree(s), put), 0)
end

return Angle
