-- tenkz2, formulas: the sum that a graph stands for, in the notation of Lean.  A tensor is a
-- function of its indices, a wire between two tensors an index that is summed over.
--
--   index      { name, type }
--   formula    .sums        the indices that are summed over
--              .factors[v]  the tensor v of the graph:
--                             .tensor     { name =, ports = }
--                             .conjugate  is it conjugated?
--                             .at[port]   the name of the index at a port
--                             .id         v
--              .deltas      { name, name }: a wire without a tensor makes two indices equal
--              .index[e]    the name of the index at the end e of a tensor
--   legs       .ends        the open ends of a graph in the order of the arguments
--              .binders     their indices
--              .at[e]       the name of the index at an open end
--   signature  what a theorem speaks about
--              .tensors[key] .order   its tensors by the key of their label; these keys in order
--              .types       its type variables  { name =, physical = }
--              .parent[c]   a class of ends that has the same type as the class c
--              .physical[c] .type[c]  is it physical?  and its type, once somebody has asked
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'meaning'
local is_open, split = Graph.is_open, Graph.split
local Formula = {}

-- the entries  x[key]  of the things in a list
function Formula.pick(list, key)
  local out = {}
  for i, x in ipairs(list) do out[i] = x[key] end
  return out
end

-- ---------------------------------------------------------------- names
local GREEK = {
  alpha = 'α', beta = 'β', gamma = 'γ', delta = 'δ', epsilon = 'ε', eta = 'η', theta = 'θ', kappa = 'k',
  lambda = 'l', mu = 'μ', nu = 'ν', xi = 'ξ', pi = 'p', rho = 'ρ', sigma = 'σ', tau = 'τ', phi = 'φ',
  chi = 'χ', psi = 'ψ', omega = 'ω', Gamma = 'Γ', Delta = 'Δ', Lambda = 'Lam', Omega = 'Ω',
}

-- one token of a label after the piece `last' of a name;  X^{-1}  is  X_inv
local function spell(token, last)
  if token == '^' or token == '_' then return '_'
  elseif token == '-' then return 'inv'
  elseif token == '1' and last == 'inv' then return nil
  elseif token:match('^%w$') then return token
  elseif token:sub(1, 1) == '\\' then return GREEK[token:sub(2)] or (token:gsub('%A', '')) end
end

-- a label as a name in Lean
function Formula.identifier(label)
  local pieces = {}
  local function add(list)
    for _, x in ipairs(list) do
      if type(x) == 'table' then add(x) else pieces[#pieces + 1] = spell(x, pieces[#pieces]) end
    end
  end
  add(label)
  return (table.concat(pieces):gsub('__+', '_'):gsub('^_', 'x_'))
end

-- A source of names for indices that are not taken yet:  i j k l i1 ...  for physical types
-- and  a b c d e a1 ...  for virtual ones.
local LETTERS = { ['ι'] = { 'i', 'j', 'k', 'l' }, ['κ'] = { 'a', 'b', 'c', 'd', 'e' } }
-- a function that gives an index of a type the next name that is free
function Formula.names(taken)
  local used = {}
  for _, name in pairs(taken or {}) do used[name] = true end
  return function(index_type)
    local letters, n = LETTERS[index_type:match('^ι') or 'κ'], 0
    while true do
      for _, letter in ipairs(letters) do
        local name = letter .. (n > 0 and n or '')
        if not used[name] then used[name] = true; return name end
      end
      n = n + 1
    end
  end
end

-- ---------------------------------------------------------------- types
local Signature = {}
Signature.__index = Signature

-- a new one, that speaks about nothing
function Formula.signature()
  local new = { tensors = {}, order = {}, types = {}, parent = {}, physical = {}, type = {} }
  return setmetatable(new, Signature)
end

local ORDER = { up = 1, down = 2, left = 3, right = 4, back = 5, front = 6 }
local function port_rank(port)
  local word, i = port:match('^(%a+)(%d*)$')
  return (ORDER[word] or 9) * 100 + (tonumber(i) or 1)
end

-- An index at a leg up or down is physical, all others are virtual.  Ports may also be called
-- upleft and the like.
local function is_physical(e)
  if is_open(e) then return Graph.side(e) == 'up' or Graph.side(e) == 'down' end
  local _, port = split(e)
  return port:match('^up') or port:match('^down')
end

-- Equal ports of equal tensors have the same type, and equal open ends of the graphs of one
-- scope: the two sides of an equation, or all graphs of a proof.
local function class_of(G, e, scope)
  if is_open(e) then return scope .. e end
  local v, port = split(e)
  return S.key(G.label[v]) .. '.' .. port
end

function Signature:root(class)
  while self.parent[class] do class = self.parent[class] end
  return class
end

function Signature:learn_tensors(G)
  for v = 1, G.n do
    local key = S.key(G.label[v])
    if not self.tensors[key] then
      local ports = { table.unpack(G.ports[v]) }
      table.sort(ports, function(a, b) return port_rank(a) < port_rank(b) end)
      self.tensors[key] = { name = Formula.identifier(G.label[v]), ports = ports }
      self.order[#self.order + 1] = key
    end
  end
end

-- Types are inferred: the two ends of a wire agree.  Every class becomes a type variable.
function Signature:learn(G, scope)
  self:learn_tensors(G)
  for _, wire in ipairs(G:wires()) do
    local a, b = wire[1], wire[2]
    local x, y = self:root(class_of(G, a, scope)), self:root(class_of(G, b, scope))
    if x ~= y then self.parent[y] = x end
    if self.physical[y] or is_physical(a) or is_physical(b) then self.physical[x] = true end
  end
end

-- the type of a class:  ι ι' ι'' ...  if it is physical, else  κ κ' κ'' ...
function Signature:type_of(class)
  local x = self:root(class)
  if not self.type[x] then
    local physical, n = self.physical[x] or false, 0
    for _, t in ipairs(self.types) do if t.physical == physical then n = n + 1 end end
    self.type[x] = (physical and 'ι' or 'κ') .. ("'"):rep(n)
    self.types[#self.types + 1] = { name = self.type[x], physical = physical }
  end
  return self.type[x]
end

function Signature:type_at(G, e, scope) return self:type_of(class_of(G, e, scope)) end

-- all tensors as parameters of a theorem
function Signature:parameters()
  local out = {}
  for i, key in ipairs(self.order) do
    local tensor, arrows = self.tensors[key], {}
    for k, port in ipairs(tensor.ports) do arrows[k] = self:type_of(key .. '.' .. port) .. ' → ' end
    out[i] = '(' .. tensor.name .. ' : ' .. table.concat(arrows) .. 'ℂ)'
  end
  return table.concat(out, ' ')
end

-- ---------------------------------------------------------------- formulas
-- the open ends of a graph with names for their indices
function Signature:legs(G, scope, fresh)
  local legs = { ends = G:open_ends(), at = {}, binders = {} }
  local function rank(e) return port_rank((e:sub(2):gsub('%.', ''))) end
  table.sort(legs.ends, function(a, b)
    if rank(a) ~= rank(b) then return rank(a) < rank(b) end
    return a < b
  end)
  for i, e in ipairs(legs.ends) do
    local index_type = self:type_at(G, e, scope)
    legs.at[e] = fresh(index_type)
    legs.binders[i] = { legs.at[e], index_type }
  end
  return legs
end

-- the formula of a graph whose open ends carry the names at[e]
function Signature:formula(G, at, fresh)
  if G.loops > 0 then S.fail('a closed circle has no formula yet') end
  local F = { sums = {}, factors = {}, deltas = {}, index = {} }
  for _, wire in ipairs(G:wires()) do
    local a, b = wire[1], wire[2]                  -- if only one end is open it is a
    if is_open(b) then F.deltas[#F.deltas + 1] = { at[a], at[b] }
    elseif is_open(a) then F.index[b] = at[a]
    else
      local index_type = self:type_at(G, a)
      local name = fresh(index_type)
      F.index[a], F.index[b] = name, name
      F.sums[#F.sums + 1] = { name, index_type }
    end
  end
  for v = 1, G.n do
    local f = { tensor = self.tensors[S.key(G.label[v])], conjugate = G.bar[v], at = {}, id = v }
    for _, port in ipairs(f.tensor.ports) do f.at[port] = F.index[v .. '.' .. port] end
    F.factors[v] = f
  end
  return F
end

-- a factor with other indices:  change(name, port)  is the new name
function Formula.rename(f, change)
  local at = {}
  for port, name in pairs(f.at) do at[port] = change(name, port) end
  return { tensor = f.tensor, conjugate = f.conjugate, at = at, id = f.id }
end

-- ---------------------------------------------------------------- text
function Formula.sum(indices, body)
  local out = {}
  for i, v in ipairs(indices) do out[i] = '∑ ' .. v[1] .. ' : ' .. v[2] .. ', ' end
  return table.concat(out) .. body
end

-- the product of its tensors in Lean, without the sums
function Formula.product(F)
  local out = {}
  for i, f in ipairs(F.factors) do
    local words = { f.tensor.name }
    for _, port in ipairs(f.tensor.ports) do words[#words + 1] = f.at[port] end
    local text = table.concat(words, ' ')
    out[i] = f.conjugate and 'star (' .. text .. ')' or text
  end
  for _, d in ipairs(F.deltas) do out[#out + 1] = ('(if %s = %s then 1 else 0)'):format(d[1], d[2]) end
  return #out > 0 and table.concat(out, ' * ') or '1'
end

-- Lean takes the 0 and 1 of a formula without tensors for natural numbers unless it is told.
function Formula.text(F)
  local text = Formula.sum(F.sums, Formula.product(F))
  return #F.factors == 0 and '(' .. text .. ' : ℂ)' or text
end

-- the statement that two formulas are equal for all values of some indices
function Formula.equation(binders, F, H)
  local statement = Formula.text(F) .. '\n        = ' .. Formula.text(H)
  if #binders == 0 then return statement end
  local out = {}
  for i, v in ipairs(binders) do out[i] = '(' .. v[1] .. ' : ' .. v[2] .. ')' end
  return '∀ ' .. table.concat(out, ' ') .. ',\n      ' .. statement
end

return Formula
