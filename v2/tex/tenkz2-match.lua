-- tenkz2, matching: copies of one graph in another, and derivations by rewriting.
--
--   rule        { P, Q }: two graphs with the same open ends, P may be replaced by Q; other
--               fields belong to the caller
--   copy        of P in a graph G
--     .map[v]     the tensor of G that is tensor v of P
--     .turned[v]  is it a crossing that has to be turned by half a turn for that?
--     .used[w]    true for these tensors of G
--     .env        binding: variable -> the tokens it stands for
--     .cuts       for every wire of P without a tensor  { x, y, a, b }: its ends, x and y, lie
--                 on the wire of G from a to b
--   step        one rewriting
--     .start .net   the graphs before and after
--     .rule         and  .map .env .cuts  of the copy that was replaced
--     .old .new     tensors of start, and tensors of Q -> tensors of net
--     .laid         the wires of net that are wires of Q without a tensor
--     .from         the key of start
--   derivation  .src .dst     from one graph to another
--               .there .back  the steps from src, and those from dst, up to where they meet
--               .meet         the last graph of either side; they are equal
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'graph'
local is_open, split, half = Graph.is_open, Graph.split, Graph.half
local Match = {}

local function clone(t)
  local out = {}
  for k, x in pairs(t) do out[k] = x end
  return out
end

-- ---------------------------------------------------------------- labels
-- the variable a pattern consists of, alone or as a label of one token
local function variable(pattern, vars)
  local v = type(pattern) == 'table' and #pattern == 1 and pattern[1] or pattern
  return type(v) == 'string' and vars['{' .. v .. '}'] and v or nil
end

local function bind(env, v, tokens)
  if env[v] then return S.key(env[v]) == S.key(tokens) and env or nil end
  env = clone(env)
  env[v] = tokens
  return env
end

-- the binding env, extended so that the pattern becomes the label; nothing if that cannot be
local function unify(pattern, label, vars, env)
  local v = variable(pattern, vars)
  if v then
    local whole = type(pattern) == 'table' and type(label) == 'table'
    return bind(env, v, whole and label or { label })
  end
  if type(pattern) ~= type(label) then return nil end
  if type(pattern) == 'string' then return pattern == label and env or nil end
  if #pattern ~= #label then return nil end
  for i = 1, #pattern do
    env = unify(pattern[i], label[i], vars, env)
    if not env then return nil end
  end
  return env
end

-- a label with its variables replaced
local function substitute(label, env)
  if type(label) == 'string' then return label end
  local out = {}
  for _, x in ipairs(label) do
    if type(x) == 'string' and env[x] then
      for _, y in ipairs(env[x]) do out[#out + 1] = y end
    else out[#out + 1] = substitute(x, env) end
  end
  return out
end

-- The same for tensors: a variable stands for any tensor, and  \bar X  for its conjugate.  In
-- a binding the conjugate has a bar in front.
local function unify_tensors(P, v, G, w, vars, env)
  local pattern, label = P.label[v], G.label[w]
  if variable(pattern, vars) then
    if P.bar[v] ~= G.bar[w] then label = { '\\bar', table.unpack(label) } end
  elseif P.bar[v] ~= G.bar[w] then return nil end
  return unify(pattern, label, vars, env)
end

local function substitute_tensor(label, bar, env)
  if #label > 1 or not env[label[1]] then return substitute(label, env), bar end
  local base, conjugate = S.bar(env[label[1]])
  return base, bar ~= conjugate
end

-- a graph of a rule as it is used in a step
function Match.instance(P, env)
  return P:relabel(function(label, bar) return substitute_tensor(label, bar, env) end)
end

-- ---------------------------------------------------------------- copies of a graph
--   search   .P .G .vars   copies of P in G; the names that are variables in P
--            .parts        the connected parts of P
--            .bare         the wires of P without a tensor
--            .wires        the wires of G, if there is such a wire in P
--            .visit        called with every copy; returns true to stop
local Search = {}
Search.__index = Search

-- the binding under which tensor v of P can be tensor w of G
function Search:compare(v, w, env)
  local p, g = self.P.ports[v], self.G.ports[w]
  if #p ~= #g or self.P.braid[v] ~= self.G.braid[w] then return nil end
  for i = 1, #p do if p[i] ~= g[i] then return nil end end
  return unify_tensors(self.P, v, self.G, w, self.vars, env)
end

-- If v goes to w then its neighbours in P go to the neighbours of w.  Adds these pairs to the
-- list of what is to be done, and is false if G has other wires than P.
function Search:neighbours(v, w, turned, todo)
  for _, p in ipairs(self.P.ports[v]) do
    local e = self.P.mate[v .. '.' .. p]
    if e and not is_open(e) then
      local f = self.G.mate[w .. '.' .. half(p, turned)]
      if not f or is_open(f) then return false end
      local x, port = split(e)
      local y, other = split(f)
      local turn = self.P.braid[x] and port ~= other or false
      if half(port, turn) ~= other then return false end
      todo[#todo + 1] = { x, y, turn }
    end
  end
  return true
end

-- the copy, extended by the part of P that contains v, where v goes to w, which may be turned
function Search:grow(copy, v, w, turn)
  local map, turned, used, env = clone(copy.map), clone(copy.turned), clone(copy.used), copy.env
  local todo = { { v, w, turn } }
  while #todo > 0 do
    v, w, turn = table.unpack(table.remove(todo))
    if map[v] then
      if map[v] ~= w or turned[v] ~= turn then return nil end
    else
      if used[w] then return nil end
      env = self:compare(v, w, env)
      if not env or not self:neighbours(v, w, turn, todo) then return nil end
      map[v], turned[v], used[w] = w, turn, true
    end
  end
  return { map = map, turned = turned, used = used, env = env, cuts = {} }
end

-- physical and virtual wires do not mix; an end known by its label may be either
local SORT = { up = 'site', down = 'site', left = 'bond', right = 'bond', back = 'bond', front = 'bond' }
local function sort_of(e) return SORT[Graph.side(e) or ''] end

-- Can a wire of P that ends at x lie on this wire of G?  Not if it touches the copy.
local function allows(wire, x, copy)
  for _, e in ipairs(wire) do
    if not is_open(e) and copy.used[split(e)] then return false end
    local s, t = sort_of(x), sort_of(e)
    if s and t and s ~= t then return false end
  end
  return true
end

-- lay the bare wires of P, beginning with the k-th, on different wires of G
function Search:lay_wires(copy, k, taken)
  if k > #self.bare then return self.visit(copy) end
  local x, y = table.unpack(self.bare[k])
  for i, wire in ipairs(self.wires) do if not taken[i] and allows(wire, x, copy) then
    local a, b = table.unpack(wire)
    taken[i] = true
    copy.cuts[k] = { x, y, a, b }
    if self:lay_wires(copy, k + 1, taken) then return true end
    copy.cuts[k] = { x, y, b, a }
    if self:lay_wires(copy, k + 1, taken) then return true end
    taken[i], copy.cuts[k] = nil, nil
  end end
end

-- place the connected parts of P, beginning with the k-th
function Search:place_parts(copy, k)
  if k > #self.parts then return self:lay_wires(copy, 1, {}) end
  local v = self.parts[k][1]
  local function try(w, turn)
    local larger = self:grow(copy, v, w, turn)
    return larger and self:place_parts(larger, k + 1)
  end
  for w = 1, self.G.n do if not copy.used[w] then
    if try(w, false) or self.P.braid[v] and try(w, true) then return true end
  end end
end

-- Calls  visit(copy)  for every copy of P in G, until it returns true.  The list of cuts is
-- used again for the next copy.
local function each_copy(P, G, vars, visit)
  if P.loops > G.loops then return end
  local bare = {}
  for _, wire in ipairs(P:wires()) do
    if is_open(wire[1]) and is_open(wire[2]) then bare[#bare + 1] = wire end
  end
  local search = { P = P, G = G, vars = vars, visit = visit, parts = P:parts(), bare = bare,
                   wires = #bare > 0 and G:wires() or {} }
  setmetatable(search, Search):place_parts({ map = {}, turned = {}, used = {}, env = {}, cuts = {} }, 1)
end

-- ---------------------------------------------------------------- rewriting
-- Take the copy of P out of G and put Q in its place.  At every open end !x of the rule there
-- is a seam with two sides:  c!x  belongs to what is left of G and  q!x  to Q.  The pieces of
-- wire on both sides are collected first and joined across the seam at the end.
--
--   surgery  .G .P .Q .copy   as above
--            .H               the result
--            .back[w]         the tensor of P at tensor w of G
--            .old .new        as in a step
--            .mate            pieces of wire: end of H or of a seam -> the other end
local Surgery = {}
Surgery.__index = Surgery

local function is_seam(e) return e:match('^[cq]') ~= nil end
local function across(e) return (e:sub(1, 1) == 'c' and 'q' or 'c') .. e:sub(2) end

function Surgery:piece(a, b) self.mate[a], self.mate[b] = b, a end

function Surgery:move_tensors()
  local G, Q, H = self.G, self.Q, self.H
  for v, w in pairs(self.copy.map) do self.back[w] = v end
  for w = 1, G.n do
    if not self.back[w] then self.old[w] = H:add(G.label[w], G.bar[w], G.ports[w], G.braid[w]) end
  end
  for v = 1, Q.n do
    local label, bar = substitute_tensor(Q.label[v], Q.bar[v], self.copy.env)
    self.new[v] = H:add(label, bar, Q.ports[v], Q.braid[v])
  end
end

-- an end of G in what is left of it; nothing for the end of a wire inside the copy
function Surgery:outer_end(e)
  if is_open(e) then return e end
  local w, port = split(e)
  if self.old[w] then return self.old[w] .. '.' .. port end
  local v = self.back[w]
  local far = self.P.mate[v .. '.' .. half(port, self.copy.turned[v])]
  return is_open(far) and 'c' .. far or nil
end

function Surgery:outer_pieces()
  local is_cut = {}
  for _, cut in ipairs(self.copy.cuts) do
    local x, y, a, b = table.unpack(cut)
    is_cut[a], is_cut[b] = true, true
    self:piece(self:outer_end(a), 'c' .. x)
    self:piece('c' .. y, self:outer_end(b))
  end
  for _, wire in ipairs(self.G:wires()) do if not is_cut[wire[1]] then
    local a, b = self:outer_end(wire[1]), self:outer_end(wire[2])
    if a and b then self:piece(a, b) end
  end end
end

function Surgery:inner_pieces()
  local function inner_end(e)
    if is_open(e) then return 'q' .. e end
    local v, port = split(e)
    return self.new[v] .. '.' .. port
  end
  for _, wire in ipairs(self.Q:wires()) do self:piece(inner_end(wire[1]), inner_end(wire[2])) end
end

-- Join the pieces to wires of H.  Returns the ends at seams that were passed, and the wires
-- that pass from one seam to another through Q.
function Surgery:join_pieces()
  local mate, seen, laid = self.mate, {}, {}
  for a in pairs(mate) do if not is_seam(a) then
    local b, passes = mate[a], false
    while is_seam(b) do
      local inner = across(b)
      seen[b], seen[inner] = true, true
      b = mate[inner]
      passes = passes or inner:sub(1, 1) == 'q' and is_seam(b)
    end
    self.H.mate[a] = b
    if passes and a < b then laid[#laid + 1] = { a, b } end
  end end
  return seen, laid
end

-- the pieces that were not passed hang together in circles
function Surgery:count_circles(seen)
  local mate, count = self.mate, 0
  for a in pairs(mate) do if is_seam(a) and not seen[a] then
    count = count + 1
    local b = a
    while not seen[b] do
      local far = mate[b]
      seen[b], seen[far] = true, true
      b = across(far)
    end
  end end
  return count
end

local function rewrite(G, rule, copy)
  local P, Q, H = rule[1], rule[2], Graph.new()
  local surgery = setmetatable({ G = G, P = P, Q = Q, copy = copy, H = H,
                                 back = {}, old = {}, new = {}, mate = {} }, Surgery)
  H.name = G.name
  surgery:move_tensors()
  surgery:outer_pieces()
  surgery:inner_pieces()
  local seen, laid = surgery:join_pieces()
  H.loops = G.loops - P.loops + Q.loops + surgery:count_circles(seen)
  return { start = G, net = H, rule = rule, from = G:key(), old = surgery.old, new = surgery.new,
           laid = laid, map = copy.map, env = copy.env, cuts = { table.unpack(copy.cuts) } }
end

-- ---------------------------------------------------------------- searching
-- The search starts from both ends of a derivation and goes on, one rewriting further, where
-- fewer graphs are waiting.
--
--   side   .found[key]   the step that led to a graph;  { net = graph }  for the first one
--          .front        the graphs found last, whose rewritings are not known yet
local DEPTH, LIMIT = 10, 5000                      -- rounds, and graphs on both sides together

local function side(G) return { found = { [G:key()] = { net = G } }, front = { G } } end

-- Apply all rules to the graphs in front.  Returns the key of a graph that the other side has
-- found too, if there is one, and the number of graphs.
local function advance(mine, other, rules, vars, count)
  local front, meeting = mine.front, nil
  mine.front = {}
  for _, G in ipairs(front) do for _, rule in ipairs(rules) do
    each_copy(rule[1], G, vars, function(copy)
      local step = rewrite(G, rule, copy)
      local key = step.net:key()
      if mine.found[key] then return false end
      mine.found[key], count = step, count + 1
      mine.front[#mine.front + 1] = step.net
      meeting = other.found[key] and key
      return meeting or count > LIMIT
    end)
    if meeting or count > LIMIT then return meeting, count end
  end end
  return nil, count
end

-- the steps of one side up to a graph
local function path(from, key)
  local out, step = {}, from.found[key]
  while step.from do
    table.insert(out, 1, step)
    step = from.found[step.from]
  end
  return out
end

-- A derivation from src to dst.  If there is none: nothing, and a reason if the search was
-- given up.
function Match.search(src, dst, rules, vars)
  local A, B, count = side(src), side(dst), 2
  local meeting = A.found[dst:key()] and dst:key()
  for _ = 1, DEPTH do
    if meeting or #A.front + #B.front == 0 then break end
    local forward = #A.front > 0 and (#B.front == 0 or #A.front <= #B.front)
    if forward then meeting, count = advance(A, B, rules, vars, count)
    else meeting, count = advance(B, A, rules, vars, count) end
    if not meeting and count > LIMIT then
      return nil, 'no derivation among the first ' .. LIMIT .. ' networks'
    end
  end
  if not meeting then return nil end
  return { src = src, dst = dst, there = path(A, meeting), back = path(B, meeting),
           meet = { A.found[meeting].net, B.found[meeting].net } }
end

return Match
