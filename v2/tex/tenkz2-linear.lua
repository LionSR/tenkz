-- tenkz2, linear algebra: which linear relations follow from given ones?  Exact, with fractions.
--
--   number     { p, q }: the fraction p/q in lowest terms, q > 0
--   vector     name -> a number that is not zero
--   relations  .value[name]   what is known of a name: a vector in the names that are free
--              .rows          vectors that are zero, each with a leading name in no other row
local Linear = {}

-- ---------------------------------------------------------------- numbers
local function gcd(a, b) return b == 0 and a or gcd(b, a % b) end
-- the fraction p/q
local function number(p, q)
  if q < 0 then p, q = -p, -q end
  local d = gcd(math.abs(p), q)
  return { p // d, q // d }
end
Linear.number = number                             -- see above
-- the product of two of them, and the quotient
function Linear.times(a, b) return number(a[1] * b[1], a[2] * b[2]) end
function Linear.over(a, b) return number(a[1] * b[2], a[2] * b[1]) end
local times, over = Linear.times, Linear.over

-- ---------------------------------------------------------------- vectors
-- v + c w, in the place of v
local function add(v, c, w)
  for name, x in pairs(w) do
    local y, z = times(c, x), v[name] or { 0, 1 }
    local sum = number(y[1] * z[2] + z[1] * y[2], y[2] * z[2])
    v[name] = sum[1] ~= 0 and sum or nil
  end
  return v
end

-- ---------------------------------------------------------------- relations
local Relations = {}
Relations.__index = Relations
-- no relations yet
function Linear.relations() return setmetatable({ value = {}, rows = {} }, Relations) end

-- a sum  { { number, name }, ... }  in the free names; a new name is free
function Relations:vector(sum)
  local v = {}
  for _, term in ipairs(sum) do
    local name = term[2]
    self.value[name] = self.value[name] or { [name] = { 1, 1 } }
    add(v, term[1], self.value[name])
  end
  return v
end

local function minus(c) return { -c[1], c[2] } end

-- what is left of a vector after the relations have been used; it is empty if they make it zero
function Relations:rest(v)
  v = add({}, { 1, 1 }, v)
  for lead, row in pairs(self.rows) do if v[lead] then add(v, minus(v[lead]), row) end end
  return v
end

-- the name of a sum that is not known yet and stands there once
local function new_name(value, sum)
  local count = {}
  for _, term in ipairs(sum) do count[term[2]] = (count[term[2]] or 0) + 1 end
  for _, term in ipairs(sum) do if not value[term[2]] and count[term[2]] == 1 then return term end end
end

-- Learn that a known name is equal to a sum.  Returns whether something new follows for the
-- names that were known before.
function Relations:learn(name, sum)
  local new, known = new_name(self.value, sum), { { { -1, 1 }, name } }
  for _, term in ipairs(sum) do if term ~= new then known[#known + 1] = term end end
  local v = self:vector(known)
  if new then
    self.value[new[2]] = add({}, over({ -1, 1 }, new[1]), v)
    return false
  end
  v = self:rest(v)
  local lead = next(v)
  if not lead then return false end
  v = add({}, over({ 1, 1 }, v[lead]), v)
  for _, row in pairs(self.rows) do if row[lead] then add(row, minus(row[lead]), v) end end
  self.rows[lead] = v
  return true
end

return Linear
