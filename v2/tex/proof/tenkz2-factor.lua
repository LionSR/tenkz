-- tenkz2, factors: what stands in front of a picture in a sum.
--
--   factor   key -> symbol: a product of symbols
--   symbol   .label     as nested lists                                        (see syntax)
--            .bar       is it the complex conjugate?
--            .power     an integer, not zero
--            .delta     { a, b }: the two indices of a \delta_{ab}, which is its own square
--   bound    variable -> its range, a label that is empty if nothing is said:
--            \sum_{s} , \sum_{s=1}^g , \sum_{s \in S}
local S = require_tenkz 'syntax'
local Linear = require_tenkz 'linear'
local Factor = {}

-- ---------------------------------------------------------------- symbols
-- the two indices of a delta:  \delta_{st} , \delta_{s,t'}
local function indices(label)
  if label[1] ~= '\\delta' or label[2] ~= '_' or #label > 3 then return nil end
  local out, last = {}, nil
  local commas = Factor.occurs(',', label[3])
  for _, x in ipairs(label[3]) do
    if x == ',' then last = nil
    elseif commas and last then last[#last + 1] = x
    else last = { x }; out[#out + 1] = last end
  end
  return #out == 2 and out or nil
end

local function key_of(s)
  if s.delta then
    local a, b = S.key(s.delta[1]), S.key(s.delta[2])
    return '\\delta' .. (a < b and a .. b or b .. a)
  end
  return (s.bar and '\\bar' or '') .. S.key(s.label)
end

-- a label as a symbol; an integer at its top is a power
local function symbol(label)
  local base, bar = S.bar(label)
  local n, power = #base, nil
  if base[n - 1] == '^' then power = math.tointeger(tonumber((S.key(base[n]):gsub('[{} ]', '')))) end
  if power then base = { table.unpack(base, 1, n - 2) } end
  return { label = base, bar = bar, power = power or 1, delta = indices(base) }
end

-- ---------------------------------------------------------------- products
-- put a symbol to some power into a factor
local function multiply(factor, s, power)
  local key = key_of(s)
  local n = (factor[key] and factor[key].power or 0) + s.power * power
  if s.delta and n ~= 0 then n = 1 end
  factor[key] = n ~= 0 and { label = s.label, bar = s.bar, delta = s.delta, power = n } or nil
end

-- the product of two factors
function Factor.product(a, b)
  local out = {}
  for _, s in pairs(a) do multiply(out, s, 1) end
  for _, s in pairs(b) do multiply(out, s, 1) end
  return out
end

-- a / b  if that needs no division by something that may be zero, because b stands in a
function Factor.quotient(a, b)
  local out = Factor.product(a, {})
  for key, s in pairs(b) do
    local n = a[key] and a[key].power or 0
    if n * s.power <= 0 or math.abs(n) < math.abs(s.power) then return nil end
    multiply(out, s, -1)
  end
  return out
end

-- a factor with its variables replaced:  env  is variable -> label
function Factor.substitute(factor, env)
  local out = {}
  for _, s in pairs(factor) do
    local d = s.delta
    multiply(out, { label = S.substitute(s.label, env), bar = s.bar, power = s.power,
                    delta = d and { S.substitute(d[1], env), S.substitute(d[2], env) } }, 1)
  end
  return out
end

-- its complex conjugate
function Factor.conjugate(factor)
  local out = {}
  for _, s in pairs(factor) do
    local bar = not s.delta and not s.bar
    multiply(out, { label = s.label, bar = bar, power = s.power, delta = s.delta }, 1)
  end
  return out
end

-- does a variable stand in a label?  in a factor?
function Factor.occurs(v, label)
  for _, x in ipairs(label) do
    if x == v or type(x) == 'table' and Factor.occurs(v, x) then return true end
  end
  return false
end

-- does the variable stand in it
function Factor.contains(factor, v)
  for _, s in pairs(factor) do if Factor.occurs(v, s.label) then return true end end
  return false
end

-- equal factors have equal keys
function Factor.key(factor)
  local out = {}
  for key, s in pairs(factor) do out[#out + 1] = key .. s.power end
  table.sort(out)
  return table.concat(out, ' ')
end

-- ---------------------------------------------------------------- reading
local LETTER = S.set [[\alpha \beta \gamma \delta \epsilon \varepsilon \zeta \eta \theta \vartheta \iota
  \kappa \lambda \mu \nu \xi \pi \rho \sigma \tau \upsilon \phi \varphi \chi \psi \omega \Gamma \Delta \Theta
  \Lambda \Xi \Pi \Sigma \Upsilon \Phi \Psi \Omega \ell \hbar]]
local FRACTION = S.set [[\frac \tfrac \dfrac]]

--   reader   .s .i       the text, and the place that is read next
--            .number     the product of the numbers so far
--            .factor .bound
local Reader = {}
Reader.__index = Reader

function Reader:peek() self.i = self.s:match('^%s*()', self.i); return self.s:sub(self.i, self.i) end
function Reader:next()
  self:peek()
  local t
  t, self.i = S.token(self.s, self.i)
  return t
end

-- multiply by a symbol to some power
function Reader:times(s, power)
  if s.delta and s.power * power < 0 then S.fail('a delta may be zero, and nothing is divided by it') end
  multiply(self.factor, s, power)
end

-- the scripts behind a sum:  \sum_{s,t} , \sum_{s=1}^g
function Reader:sum()
  local scripts = {}
  if self.s:match('^\\limits', self.i) then self:next() end
  while self:peek():match '[_^]' do scripts[self:next()] = S.unbrace(self:next()) end
  local above = scripts['^'] and { '^', S.label(scripts['^']) } or {}
  for _, one in ipairs(S.list(scripts['_'])) do
    local label = S.label(one)
    local v, range = label[1], { table.unpack(label, 2) }
    if type(v) ~= 'string' then S.fail('cannot read the sum over  %s', one) end
    table.move(above, 1, #above, #range + 1, range)
    if self.bound[v] then S.fail('there are two sums over  %s', v) end
    if Factor.contains(self.factor, v) then S.fail('%s  stands in front of the sum over it', v) end
    if Factor.occurs(v, range) then S.fail('the range of  %s  depends on it', v) end
    self.bound[v] = range
  end
end

function Reader:fraction()
  for _, sign in ipairs { 1, -1 } do
    local number, factor, bound = Factor.read(S.unbrace(self:next()))
    if next(bound) then S.fail('there is a sum in a fraction') end
    self.number = (sign == 1 and Linear.times or Linear.over)(self.number, number)
    for _, s in pairs(factor) do self:times(s, sign) end
  end
end

function Reader:item()
  local digits = self.s:match('^%d+', self.i)
  if digits then
    self.i = self.i + #digits
    self.number = Linear.times(self.number, { tonumber(digits), 1 })
    return
  end
  local text, after = S.symbol(self.s, self.i)
  local nucleus = S.token(self.s, self.i)
  if S.is_silent(nucleus) then self:next()
  elseif nucleus == '\\label' or nucleus == '\\tag' then self:next(); self:next()
  elseif nucleus == '\\sum' then self:next(); self:sum()
  elseif FRACTION[nucleus] then self:next(); self:fraction()
  elseif nucleus:match '^%a$' or LETTER[nucleus] or S.is_accent(nucleus) then
    self:times(symbol(S.label(text)), 1)
    self.i = after
  else S.fail('cannot read the factor  %s', S.trim(self.s:sub(self.i))) end
end

-- a text without a sign at its top level:  number, factor, bound
function Factor.read(text)
  local reader = setmetatable({ s = text, i = 1, number = { 1, 1 }, factor = {}, bound = {} }, Reader)
  while reader:peek() ~= '' do reader:item() end
  return reader.number, reader.factor, reader.bound
end

-- does a text say nothing?
function Factor.is_silent(text)
  local i = 1
  while true do
    i = text:match('^%s*()', i)
    if i > #text then return true end
    local t
    t, i = S.token(text, i)
    if t == '\\label' or t == '\\tag' then t, i = S.token(text, i)
    elseif not S.is_silent(t) then return false end
  end
end

return Factor
