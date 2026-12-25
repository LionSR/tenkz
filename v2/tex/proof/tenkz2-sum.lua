-- tenkz2, sums: pictures with factors, added and summed over variables.
--
--   \sum_s m_s \tn{ C_s } - \frac12 \tn{ A }          0
--
--   sum    { { number, term }, ... }                                        (see linear)
--   term   .graph     the network of its picture; an empty one if it has none  (see graph)
--          .factor    its symbols, and the variables of its sums               (see factor)
--          .bound
--          .place     its picture is the one in this place among those of the side
--   plan   what is written on one side of an equation: a list of
--          .number .factor .bound .place .picture
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'meaning'
local Linear = require_tenkz 'linear'
local Factor = require_tenkz 'factor'
local Sum = {}

-- ---------------------------------------------------------------- terms
local Term = {}
Term.__index = Term
local function term(graph, factor, bound)
  return setmetatable({ graph = graph, factor = factor, bound = bound }, Term)
end

-- a term with names replaced in its picture and its factor:  env  is name -> label
local function put(t, env)
  local graph = t.graph:relabel(function(label, bar) return S.substitute(label, env), bar end)
  return term(graph, Factor.substitute(t.factor, env), t.bound)
end

-- the same term with other names for the variables of its sums
function Term:rename(env)
  local out, bound = put(self, env), {}
  for v, range in pairs(self.bound) do bound[env[v][1]] = S.substitute(range, env) end
  return term(out.graph, out.factor, bound)
end

local function without(t, key)
  local out = {}
  for k, x in pairs(t) do if k ~= key then out[k] = x end end
  return out
end

-- ---------------------------------------------------------------- deltas
-- does the range of a variable depend on v?
function Sum.in_ranges(v, bound)
  for _, range in pairs(bound) do if Factor.occurs(v, range) then return true end end
  return false
end

-- the only variable that an index consists of
local function single(index) return #index == 1 and type(index[1]) == 'string' and index[1] or nil end

-- the first delta for which  use(a, b)  gives something, and what that is
local function find_delta(t, use)
  for _, key in ipairs(S.sorted(t.factor)) do
    local s = t.factor[key]
    if s.delta then
      local found = use(s.delta[1], s.delta[2]) or use(s.delta[2], s.delta[1])
      if found then return key, found end
    end
  end
end

-- Is an index surely a value of v, a variable of a sum?  It is if v has all values, or if it is a
-- variable with the same range.
local function is_value(index, v, bound)
  local range = bound[single(index)]
  return #bound[v] == 0 or range and S.key(range) == S.key(bound[v])
end

-- A delta of equal indices is one.  A variable of a sum that stands in a delta takes the value of
-- the other index, and is summed no more.
local function use_deltas(t)
  while true do
    local key, env = find_delta(t, function(a, b)
      if S.key(a) == S.key(b) then return {} end
      local v = single(a)
      return v and t.bound[v] and is_value(b, v, t.bound) and not Sum.in_ranges(v, t.bound) and { [v] = b }
    end)
    if not key then return t end
    t = put(term(t.graph, without(t.factor, key), without(t.bound, next(env))), env)
  end
end

-- Of two other variables with a delta one stands for both: the one that is not summed over, else
-- the first by its range or in the alphabet.
local function share_names(t)
  local kept = {}
  local function rank(v) return t.bound[v] and '1' .. S.key(t.bound[v]) or '0' .. v end
  while true do
    local key, env = find_delta(t, function(a, b)
      local v, w = single(a), single(b)
      return v and w and rank(w) < rank(v) and { [v] = b }
    end)
    if not key then return term(t.graph, Factor.product(t.factor, kept), t.bound) end
    kept[key] = t.factor[key]
    t = put(term(t.graph, without(t.factor, key), t.bound), env)
  end
end

-- ---------------------------------------------------------------- one way to write a term
local function orders(list)                        -- all of them
  if #list < 2 then return { list } end
  local out = {}
  for i, x in ipairs(list) do
    local rest = { table.unpack(list) }
    table.remove(rest, i)
    for _, order in ipairs(orders(rest)) do out[#out + 1] = { x, table.unpack(order) } end
  end
  return out
end

-- The names of the variables of a sum mean nothing.  They are called #1, #2, ... in the order
-- that gives the least key.
local function name_bound(t)
  local best
  for _, order in ipairs(orders(S.sorted(t.bound))) do
    local env = {}
    for i, v in ipairs(order) do env[v] = { '#' .. i } end
    local new = t:rename(env)
    if not best or new:key() < best:key() then best = new end
  end
  return best
end

-- a term in the form in which equal ones have equal names
function Sum.term(graph, factor, bound)
  local t = term(graph, factor, bound)
  if next(factor) then t = share_names(use_deltas(t)) end
  return next(t.bound) and name_bound(t) or t
end

-- two terms are equal if and only if their keys are
function Term:key()
  if not self.code then
    local sums = {}
    for i, v in ipairs(S.sorted(self.bound)) do sums[i] = v .. S.key(self.bound[v]) end
    self.code = Factor.key(self.factor) .. '\n' .. table.concat(sums, ' ') .. '\n' .. self.graph:key()
  end
  return self.code
end

-- a term that is a picture and no more
function Term:is_plain() return not next(self.factor) and not next(self.bound) end

-- the pictures of some sums
function Sum.graphs(sums)
  local out = {}
  for _, sum in ipairs(sums) do for _, x in ipairs(sum) do out[#out + 1] = x[2].graph end end
  return out
end

-- left - right , where equal terms are not added
function Sum.minus(left, right)
  local out = { table.unpack(left) }
  for _, x in ipairs(right) do out[#out + 1] = { Linear.minus(x[1]), x[2] } end
  return out
end

-- the complex conjugate
function Sum.conjugate(sum)
  local out = {}
  for i, x in ipairs(sum) do
    local t = x[2]
    out[i] = { x[1], Sum.term(t.graph:conjugate(), Factor.conjugate(t.factor), t.bound) }
  end
  return out
end

-- a name that is the same only for equal sums
function Sum.key(sum)
  local out = {}
  for i, x in ipairs(sum) do out[i] = x[1][1] .. '/' .. x[1][2] .. ' ' .. x[2]:key() end
  table.sort(out)
  return table.concat(out, '\n+')
end

-- ---------------------------------------------------------------- reading
-- a text cut at its signs + and - ; .minus says whether there was a minus in front of a piece
local function pieces(text)
  local out, i, from, minus = {}, 1, 1, false
  while i <= #text do
    local t, j = S.token(text, i)
    if t == '+' or t == '-' then
      out[#out + 1] = { text = text:sub(from, i - 1), minus = minus }
      from, minus = j, t == '-'
    end
    i = j
  end
  out[#out + 1] = { text = text:sub(from), minus = minus }
  return out
end

-- a term from what is written in front of its picture, and behind it
local function planned(before, behind, picture, place)
  local text = before.text .. ' ' .. behind
  if not picture and Factor.is_silent(text) then return nil end
  local number, factor, bound = Factor.read(text)
  if next(select(3, Factor.read(behind))) then S.fail('a sum stands behind its picture') end
  if before.minus then number = Linear.minus(number) end
  return { number = number, factor = factor, bound = bound, picture = picture, place = place }
end

-- One side of an equation, a formula as in  source .
function Sum.plan(formula)
  local plan, before = {}, nil
  for k = 1, #formula, 2 do
    local cut, picture = pieces(formula[k]), formula[k - 1]
    if picture then
      if #cut == 1 and formula[k + 1] then S.fail('two pictures stand side by side') end
      plan[#plan + 1] = planned(before, cut[1].text, picture, (k - 1) // 2)
    end
    for i = picture and 2 or 1, #cut - (formula[k + 1] and 1 or 0) do
      plan[#plan + 1] = planned(cut[i], '', nil)
    end
    before = cut[#cut]
  end
  return plan
end

-- The sum of a plan;  build  makes the graph of a picture.
function Sum.of(plan, build)
  local out = {}
  for _, p in ipairs(plan) do if p.number[1] ~= 0 then
    local graph = p.picture and build(p.picture) or Graph.new()
    local t = Sum.term(graph, p.factor, p.bound)
    t.place = p.place
    out[#out + 1] = { p.number, t }
  end end
  return out
end

return Sum
