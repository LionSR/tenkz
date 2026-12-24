-- tenkz2, calculations: one rewriting as a calculation that Lean can follow.
--
-- A copy of P in a graph G is replaced by Q, which gives H.  In formulas:
--   G  =  ∑ rest * (P)        the sums and the factors are put in another order
--      =  ∑ rest * (Q)        by the cited equation
--      =  H                   once more another order
-- A wire without a tensor in P or Q is a delta.  It is carried out in a step of its own.
--
--   setting  .step              the rewriting                                    (see match)
--            .signature .at     the types; the names at the open ends of G and H
--            .fresh             a source of new names
--            .G .H .P .Q        formulas                                       (see formula)
--            .seam[x]           the index at the open end x of the rule
--            .frame             the indices summed outside the brackets
--            .rest              the factors and deltas outside the brackets
--            .cut[e]            the new name at an end of G whose wire has been cut
--            .replaced[name]    true for an open leg that belongs to a wire of the copy
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'meaning'
local Match = require_tenkz 'match'
local Formula = require_tenkz 'formula'
local is_open, split = Graph.is_open, Graph.split
local sum, product, text = Formula.sum, Formula.product, Formula.text
local Calc = {}

-- ---------------------------------------------------------------- another order
-- a proof that acts below the first k sums
local function below(names, k, proof)
  for i = k, 1, -1 do
    if i < k then proof = '(' .. proof .. ')' end
    proof = 'Finset.sum_congr rfl fun ' .. names[i] .. ' _ => ' .. proof
  end
  return proof
end

local function enter(name) return 'refine Finset.sum_congr rfl fun ' .. name .. ' _ => ?_' end

-- The tactics that turn a formula F into H when these are equal up to names and order:
-- partner[i] is the factor of F that is the i-th factor of H.
function Calc.reorder(F, H, partner)
  local called = {}                                -- name in H -> name in F
  for i, h in ipairs(H.factors) do
    for port, name in pairs(h.at) do called[name] = partner[i].at[port] end
  end
  local names, out = Formula.pick(F.sums, 1), {}
  for i, v in ipairs(H.sums) do                    -- exchange neighbours until the i-th sum is v
    local j = i
    while names[j] ~= called[v[1]] do j = j + 1 end
    for k = j, i + 1, -1 do
      out[#out + 1] = 'refine Eq.trans (' .. below(names, k - 2, 'Finset.sum_comm') .. ') ?_'
      names[k - 1], names[k] = names[k], names[k - 1]
    end
  end
  for _, name in ipairs(names) do out[#out + 1] = enter(name) end
  out[#out + 1] = 'ring'
  return out
end

-- the same where one of the two may have a sum in brackets, which is first multiplied out
local function reorder(F, H, partner, nested)
  local out = Calc.reorder(F, H, partner)
  if not nested then return out end
  for i, tactic in ipairs(out) do out[i] = 'all_goals ' .. tactic end
  table.insert(out, 1, 'simp only [Finset.mul_sum]')
  return out
end

-- ---------------------------------------------------------------- deltas
-- Which index stands for which when the deltas are carried out: an index of the frame gives
-- way to its partner.  Returns a function from names to names, and the deltas between indices
-- that are not summed over, which remain.
local function solve(frame, deltas)
  local rank, instead, left = {}, {}, {}
  for i, v in ipairs(frame) do rank[v[1]] = i end
  local function final(name)
    while instead[name] do name = instead[name] end
    return name
  end
  for _, d in ipairs(deltas) do
    local a, b = final(d[1]), final(d[2])
    if a == b then S.fail('a closed circle has no formula yet') end
    if (rank[a] or 0) < (rank[b] or 0) then a, b = b, a end
    if rank[a] then instead[a] = b else left[#left + 1] = { a, b } end
  end
  return final, left
end

-- the deltas in the way the formula F writes them, and the names of those that were turned
local function oriented(deltas, F)
  local out, turned, there = {}, {}, {}
  for _, d in ipairs(F.deltas) do there[d[1] .. ' ' .. d[2]] = true end
  for i, d in ipairs(deltas) do
    local turn = there[d[2] .. ' ' .. d[1]]
    out[i] = turn and { d[2], d[1] } or d
    if turn then turned[#turned + 1] = d[1] .. ' ' .. d[2] end
  end
  return out, turned
end

local function joined(p, q)
  local out = { table.unpack(p) }
  for _, x in ipairs(q) do out[#out + 1] = x end
  return out
end

-- The formula  ∑ rest * (inner)  with the deltas of inner carried out, as a step on the way to
-- or from the formula F:
--   .text              as it stands, with brackets
--   .sums .factors     multiplied out, those of inner last
--   .nested            is there a sum in the brackets?
--   .tied              was there a delta?
--   .turned            the deltas  a = b  that became  b = a
local function carry_out(frame, rest, inner, F)
  local final, left = solve(frame, inner.deltas)
  local deltas, turned = oriented(left, F)
  local function renamed(factors)
    local out = {}
    for i, f in ipairs(factors) do out[i] = Formula.rename(f, final) end
    return out
  end
  local sums = {}
  for _, v in ipairs(frame) do if final(v[1]) == v[1] then sums[#sums + 1] = v end end
  local outside = { factors = renamed(rest.factors), deltas = rest.deltas }
  local inside = { sums = inner.sums, factors = renamed(inner.factors), deltas = deltas }
  return {
    text = sum(sums, product(outside) .. ' * (' .. text(inside) .. ')'),
    sums = joined(sums, inner.sums), factors = joined(outside.factors, inside.factors),
    nested = #inner.sums > 0, tied = #inner.deltas > 0, turned = turned,
  }
end

-- ---------------------------------------------------------------- the copy and the rest
local Setting = {}
Setting.__index = Setting

-- the indices where the copy is joined to the rest, and the sums of G that are not inside it
function Setting:read_copy(P)
  local inside = {}
  for e, far in pairs(P.mate) do if not is_open(e) then
    local v, port = split(e)
    local name = self.G.index[self.step.map[v] .. '.' .. port]
    if is_open(far) then self.seam[far] = name else inside[name] = true end
  end end
  for _, v in ipairs(self.G.sums) do if not inside[v[1]] then self.frame[#self.frame + 1] = v end end
end

-- A wire of the rule without a tensor cuts the wire of G on which it lies.  One end keeps the
-- index of that wire, the other one, if it is at a tensor, gets an index of its own.
function Setting:cut_wire(x, y, a, b)
  if is_open(b) then x, y, a, b = y, x, b, a end
  self.seam[x] = is_open(a) and self.at[a] or self.G.index[a]
  if is_open(b) then
    self.seam[y] = self.at[b]
    self.replaced[self.at[a]], self.replaced[self.at[b]] = true, true
  else
    local index_type = self.signature:type_at(self.step.start, b)
    local name = self.fresh(index_type)
    self.seam[y], self.cut[b] = name, name
    self.frame[#self.frame + 1] = { name, index_type }
  end
end

function Setting:read_rest()
  local in_copy = {}
  for _, w in pairs(self.step.map) do in_copy[w] = true end
  for _, f in ipairs(self.G.factors) do if not in_copy[f.id] then
    self.rest.factors[#self.rest.factors + 1] = Formula.rename(f, function(name, port)
      return self.cut[f.id .. '.' .. port] or name
    end)
  end end
  for _, d in ipairs(self.G.deltas) do
    if not self.replaced[d[1]] then self.rest.deltas[#self.rest.deltas + 1] = d end
  end
end

local function setting(signature, step, at)
  local fresh = Formula.names(at)
  local new = { step = step, signature = signature, at = at, fresh = fresh, seam = {}, frame = {},
                rest = { factors = {}, deltas = {} }, cut = {}, replaced = {} }
  setmetatable(new, Setting)
  new.G, new.H = signature:formula(step.start, at, fresh), signature:formula(step.net, at, fresh)
  local P, Q = step.rule.term.graph, step.rule.sum[1][2].graph
  P, Q = Match.instance(P, step.env), Match.instance(Q, step.env)
  new:read_copy(P)
  for _, cut in ipairs(step.cuts) do new:cut_wire(table.unpack(cut)) end
  new:read_rest()
  new.P, new.Q = signature:formula(P, new.seam, fresh), signature:formula(Q, new.seam, fresh)
  return new
end

-- ---------------------------------------------------------------- the calculation
-- the factors of G in the order of  ∑ rest * (P)
function Setting:factors_before()
  local out, rest = {}, self.rest.factors
  for i, f in ipairs(rest) do out[i] = self.G.factors[f.id] end
  for v, w in pairs(self.step.map) do out[#rest + v] = self.G.factors[w] end
  return out
end

-- the factors of  ∑ rest * (Q) , given as one list, in the order of H
function Setting:factors_after(factors)
  local out, rest = {}, self.rest.factors
  for i, f in ipairs(rest) do out[self.step.old[f.id]] = factors[i] end
  for v, w in pairs(self.step.new) do out[w] = factors[#rest + v] end
  return out
end

-- the cited equation at the indices of the seam
function Setting:use(name, ends)
  local words = { name }
  for i, e in ipairs(ends) do words[i + 1] = self.seam[e] end
  return '(' .. table.concat(words, ' ') .. ')' .. (self.step.rule.flip and '.symm' or '')
end

function Setting:exchange(use)
  local out = {}
  for i, v in ipairs(self.frame) do out[i] = enter(v[1]) end
  out[#out + 1] = 'exact congrArg (fun t => ' .. product(self.rest) .. ' * t) ' .. use
  return out
end

local DELTAS = 'Finset.mul_sum, mul_ite, mul_one, one_mul, mul_zero, Finset.sum_ite_irrel, '
  .. 'Finset.sum_ite_eq, Finset.sum_ite_eq\', Finset.sum_const_zero, Finset.mem_univ, if_true'
-- the proof that a formula of carry_out is what it says
local function by_deltas(F)
  local lemmas = { DELTAS }
  for _, names in ipairs(F.turned) do lemmas[#lemmas + 1] = '@eq_comm _ ' .. names end
  return { 'simp only [' .. table.concat(lemmas, ', ') .. ']' }
end

-- The formulas before and after a step, and the proof that they are equal.  The cited
-- equation is the hypothesis `name' about the open ends `ends', in this order.
function Calc.step(signature, step, at, name, ends)
  local s = setting(signature, step, at)
  local before, after = carry_out(s.frame, s.rest, s.P, s.G), carry_out(s.frame, s.rest, s.Q, s.H)
  local function bracket(F) return sum(s.frame, product(s.rest) .. ' * (' .. text(F) .. ')') end
  local lines = { 'calc ' .. text(s.G) }
  local function line(formula, tactics)
    lines[#lines + 1] = '    _ = ' .. formula .. ' := by\n      ' .. table.concat(tactics, '\n      ')
  end
  line(before.text, reorder(s.G, before, s:factors_before(), before.nested))
  if before.tied then line(bracket(s.P), by_deltas(before)) end
  line(bracket(s.Q), s:exchange(s:use(name, ends)))
  if after.tied then line(after.text, by_deltas(after)) end
  line(text(s.H), reorder(after, s.H, s:factors_after(after.factors), after.nested))
  return text(s.G), text(s.H), table.concat(lines, '\n')
end

return Calc
