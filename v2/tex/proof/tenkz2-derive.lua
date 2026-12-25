-- tenkz2, derivations: does an equation between sums of pictures follow from some laws?
--
-- A law  n1 T1 + n2 T2 + ... = 0  is a rule for each of its terms: a copy of T1 may be replaced by
-- the sum of the others.  Every replacement is a linear relation between terms.  An equation
-- holds if its left side minus its right side is a combination of relations that were found.
-- The search starts from both sides and goes on where fewer terms are waiting.  Where a law may be used in
-- many places their order alone gives too many terms; then both sides first become as small as they can.
--
--   rule        .term .sum     the term that is replaced, and the sum in its place     (see sum)
--               .vars          the names that are variables in it
--               .shrinks       are all pictures in the sum smaller than the term?
--               other fields belong to the caller
--   step        a rewriting (see match) with
--               .rule .number  the rule, and the place in its sum of what was put in
--               .from          the key of the term before it
--   derivation  of a picture on the left
--               .src .dst      the graph of this picture, and that of one on the right
--               .there .back   the steps from src, and those from dst, up to where they meet
--               .meet          the last graph of either side; they are equal
--               .plain         are there only pictures without factors on the way?
--               A picture that a law makes zero has no .dst; the last step of .there does it.
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'meaning'
local Match = require_tenkz 'match'
local Linear = require_tenkz 'linear'
local Factor = require_tenkz 'factor'
local Sum = require_tenkz 'sum'
local Derive = {}

local DEPTH = 10                                   -- rounds
local SOON, LIMIT = 300, 5000                      -- terms on both sides together

-- ---------------------------------------------------------------- rules
-- Inside a rule the variables of sums get names that no picture has.
local function with_own_names(t, count)
  local env = {}
  for v in pairs(t.bound) do
    count[1] = count[1] + 1
    env[v] = { '?' .. count[1] }
  end
  return next(env) and t:rename(env) or t
end

-- The rule that replaces the i-th term of a law, which is a sum that is zero; nothing if there is
-- no picture and no factor to look for.
function Derive.rule(law, i, variables)
  local count, number = { 0 }, law[i][1]
  local t = with_own_names(law[i][2], count)
  if not next(t.factor) and t.graph.n + t.graph.loops == 0 and not next(t.graph.mate) then return nil end
  local rule = { term = t, sum = {}, shrinks = true, vars = setmetatable({}, { __index = variables }) }
  for v in pairs(t.bound) do rule.vars['{' .. v .. '}'] = true end
  for k, x in ipairs(law) do if k ~= i then
    local share = Linear.over(Linear.minus(x[1]), number)
    rule.sum[#rule.sum + 1] = { share, with_own_names(x[2], count) }
    rule.shrinks = rule.shrinks and x[2].graph.n < t.graph.n
  end end
  return rule
end

-- ---------------------------------------------------------------- one replacement
-- does a name stand in what a rewriting has left of the term?
local function is_left(v, rewriting, factor)
  if Factor.contains(factor, v) then return true end
  for w in pairs(rewriting.old) do
    if Factor.occurs(v, rewriting.start.label[w]) then return true end
  end
  return false
end

-- The factor and the variables that are left of a term t when a copy of the rule is taken out;
-- nothing if they are not those that the rule needs.
local function take_out(t, rule, env)
  local factor = Factor.quotient(t.factor, Factor.substitute(rule.term.factor, env))
  if not factor then return nil end
  local bound, gone = {}, {}
  for v, range in pairs(t.bound) do bound[v] = range end
  for v, range in pairs(rule.term.bound) do
    local x = env[v] and #env[v] == 1 and env[v][1]
    if not x or not bound[x] or S.key(bound[x]) ~= S.key(S.substitute(range, env)) then return nil end
    bound[x], gone[x] = nil, true
  end
  for x in pairs(gone) do if Sum.in_ranges(x, bound) then return nil end end
  for v, tokens in pairs(env) do if not rule.term.bound[v] then
    for x in pairs(gone) do if Factor.occurs(x, tokens) then return nil end end
  end end
  return factor, bound, gone
end

-- The sum that a copy of a rule in a term becomes, and the steps to its terms; nothing if the
-- factors and variables do not fit.
local function replace(t, rule, copy)
  local factor, bound, gone = take_out(t, rule, copy.env)
  if not factor then return nil end
  local sum, steps = {}, {}
  if #rule.sum == 0 then steps.zero = { start = t.graph, rule = rule, map = copy.map } end
  for k, x in ipairs(rule.sum) do
    local put = x[2]
    local step = Match.rewrite(t.graph, rule.term.graph, put.graph, copy)
    for v in pairs(gone) do if is_left(v, step, factor) then return nil end end
    local variables = {}
    for v, range in pairs(bound) do variables[v] = range end
    for v, range in pairs(put.bound) do variables[v] = S.substitute(range, copy.env) end
    local new = Sum.term(step.net, Factor.product(factor, Factor.substitute(put.factor, copy.env)), variables)
    step.net, step.term, step.rule, step.number, step.from = new.graph, new, rule, k, t:key()
    steps[k], sum[k] = step, { x[1], new:key() }
  end
  return sum, steps
end

-- ---------------------------------------------------------------- searching
--   side     .found[key]    the step that led to a term;  { term = }  for one it begins with
--            .front         the terms found last, whose replacements are not known yet
--            .zero          the steps that ended in nothing
--   search   .rules .count .limit
--            .relations     between all terms                                  (see linear)
--            .goal          left side minus right side, which has to become zero
local function side(sum)
  local out = { found = {}, front = {}, zero = {} }
  for _, x in ipairs(sum) do
    local t = x[2]
    if not out.found[t:key()] then
      out.found[t:key()] = { term = t }
      table.insert(out.front, t)
    end
  end
  return out
end

local Search = {}
Search.__index = Search

function Search:is_done() return not next(self.relations:rest(self.goal)) end

-- note the sum that a term is equal to; returns true if this ends the search
function Search:note(mine, t, sum, steps)
  for k, step in ipairs(steps) do
    local key = sum[k][2]
    if not mine.found[key] then
      mine.found[key], self.count = step, self.count + 1
      mine.front[#mine.front + 1] = step.term
    end
  end
  if steps.zero then
    steps.zero.from = t:key()
    table.insert(mine.zero, steps.zero)
  end
  self.done = self.relations:learn(t:key(), sum) and self:is_done()
  return self.done or self.count > self.limit
end

-- apply all rules to the terms in front of one side
function Search:advance(mine)
  local front = mine.front
  mine.front = {}
  for _, t in ipairs(front) do for _, rule in ipairs(self.rules) do
    Match.copies(rule.term.graph, t.graph, rule.vars, function(copy)
      local sum, steps = replace(t, rule, copy)
      return sum and self:note(mine, t, sum, steps)
    end)
    if self.done or self.count > self.limit then return end
  end end
end

-- the first replacement of a term by smaller ones, and the terms in its place
function Search:shrink(mine, t)
  local smaller
  for _, rule in ipairs(self.rules) do if rule.shrinks and not smaller then
    Match.copies(rule.term.graph, t.graph, rule.vars, function(copy)
      local sum, steps = replace(t, rule, copy)
      if not sum then return false end
      self:note(mine, t, sum, steps)
      smaller = {}
      for k, step in ipairs(steps) do smaller[k] = step.term end
      return true
    end)
  end end
  return smaller
end

function Search:shrink_all(mine)
  local todo = { table.unpack(mine.front) }
  while #todo > 0 and not self.done do
    for _, t in ipairs(self:shrink(mine, table.remove(todo)) or {}) do todo[#todo + 1] = t end
  end
end

-- ---------------------------------------------------------------- what was found
-- the steps of one side up to a term, and the term where they begin
local function path(from, key)
  local out, step = {}, from.found[key]
  while step.from do
    table.insert(out, 1, step)
    step = from.found[step.from]
  end
  return out, step.term
end

local function is_plain(derivation, first, last)
  if not first:is_plain() or not last:is_plain() then return false end
  for _, steps in ipairs { derivation.there, derivation.back } do for _, step in ipairs(steps) do
    if not step.term:is_plain() or #step.rule.sum ~= 1 then return false end
  end end
  return true
end

-- the shortest derivation for every picture on the left
local function derivations(A, B, left)
  local best = {}
  local function offer(first, d)
    local other = best[first:key()]
    d.length = #d.there + #(d.back or {})
    if not other or d.dst and not other.dst or d.length < other.length then best[first:key()] = d end
  end
  for key in pairs(A.found) do if B.found[key] then
    local there, first = path(A, key)
    local back, last = path(B, key)
    local d = { src = first.graph, dst = last.graph, there = there, back = back,
                meet = { A.found[key].term.graph, B.found[key].term.graph } }
    d.plain = is_plain(d, first, last)
    offer(first, d)
  end end
  for _, step in ipairs(A.zero) do
    local there, first = path(A, step.from)
    there[#there + 1] = step
    if not (best[first:key()] or {}).dst then offer(first, { src = first.graph, there = there }) end
  end
  local out = {}
  for _, x in ipairs(left) do
    if x[2].place then out[x[2].place] = best[x[2]:key()] end
  end
  return out
end

-- Searches with at most some terms:  the two sides, and whether the search came to an end.
local function search(left, right, rules, limit, shrink)
  local A, B = side(left), side(right)
  local self = { rules = rules, limit = limit, count = #left + #right, relations = Linear.relations() }
  setmetatable(self, Search)
  local goal = {}
  for i, x in ipairs(Sum.minus(left, right)) do goal[i] = { x[1], x[2]:key() } end
  self.goal = self.relations:vector(goal)
  self.done = self:is_done()
  if shrink then self:shrink_all(A); self:shrink_all(B) end
  for _ = 1, DEPTH do
    if self.done or #A.front + #B.front == 0 or self.count > limit then break end
    local forward = #A.front > 0 and (#B.front == 0 or #A.front <= #B.front)
    self:advance(forward and A or B)
  end
  return self.done and { A, B }, self.count <= limit
end

-- The derivations of  left = right , by the place of their pictures on the left.  If there are
-- none: nothing, and a reason if the search was given up.
function Derive.search(left, right, rules)
  local sides, ended = search(left, right, rules, SOON, false)
  if not (sides or ended) then sides, ended = search(left, right, rules, LIMIT, true) end
  if sides then return derivations(sides[1], sides[2], left) end
  return nil, not ended and 'no derivation among the first ' .. LIMIT .. ' networks' or nil
end

return Derive
