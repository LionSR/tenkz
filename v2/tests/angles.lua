-- An angle is a formula in a picture and an expression everywhere else.  Random expressions, with names that
-- look like functions, numbers and each other, are written as formulas, read again, and have the same value.
--   texlua tests/angles.lua 20000 3     so many of them, from this seed
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local Angle, Arithmetic, S = require_tenkz 'angle', require_tenkz 'arithmetic', require_tenkz 'syntax'
local many, seed = tonumber(arg[1] or 20000), tonumber(arg[2] or 1)
local NAMES = {}
for name in ([[a e e_1 e1 _a a_ a__1 A alpha alpha1 alpha_1 x_prime x_1_prime x_prime_1 hat hat_x sin_1 exp_a
  sqrt1 foo P i d pi2 pi_2 lambda l_n frac mathrm not]]):gmatch '%S+' do NAMES[#NAMES + 1] = name end
local NUMBERS, FUNCTIONS = { '2', '3', '.5', '1.5', '10', '1e-3' }, { 'sin', 'cos', 'tan', 'exp', 'sqrt', 'log' }
local SIGNS = { '+', '-', '*', '*', '/', '**' }
local function one_of(list) return list[math.random(#list)] end

local function tree(depth)
  local r = math.random()
  if depth == 0 or r < .2 then
    if r < .06 then return { 'number', one_of(NUMBERS) } end
    return { 'name', math.random() < .15 and 'pi' or one_of(NAMES) }
  elseif r < .35 then return { one_of(FUNCTIONS), tree(depth - 1) }
  elseif r < .45 then return { '-', tree(depth - 1) } end
  return { one_of(SIGNS), tree(depth - 1), tree(depth - 1) }
end

-- the value of an expression, whose names have the values  of[name]
local function value(s, of)
  return Arithmetic.value(Arithmetic.renamed(Arithmetic.tree(s), function(name)
    return of[name] or S.fail('there was no name  %s', name)
  end))
end
local function equal(x, y) return x == y or x ~= x and y ~= y or math.abs(x - y) < 1e-9 * (1 + math.abs(x)) end

-- what is wrong with an expression on its way
local function trial(s)
  local exact, before, after = Angle.exact { s }, {}, {}
  for k, name in ipairs(NAMES) do before[name] = { 'number', tostring(1 + .137 * k) } end
  Arithmetic.renamed(Arithmetic.tree(s), function(name)
    local read = Angle.plain(Angle.tex(name, exact))
    if after[read] and after[read] ~= before[name] then S.fail('two names are  %s  now', read) end
    after[read] = before[name]
  end)
  local back = Angle.plain(Angle.tex(s, exact))
  if not equal(value(s, before), value(back, after)) then S.fail('it is  %s  now', back) end
end

math.randomseed(seed)
local bad = {}
for _ = 1, many do
  local s = Arithmetic.words(tree(math.random(0, 4)))
  local ok, why = pcall(trial, s)
  if not ok then bad[#bad + 1] = s .. ' :  ' .. S.reason(why) end
end
table.sort(bad, function(a, b) return #a < #b end)
for i = 1, math.min(5, #bad) do print(bad[i]) end
print(('angles: %d expressions, %d have another value'):format(many, #bad))
os.exit(#bad == 0)
