-- tenkz2, the Lean back end.  A proof in pictures becomes a Lean theorem with its proof.
--   statement   a picture is a sum over the indices of its wires; the cited equations are
--               the hypotheses, the first and the last picture of the chain the conclusion
--   proof       the rewrites found by the checker, one after the other
-- Lean checks the result, so neither the drawing nor the checker has to be trusted.
local S = require_tenkz 'syntax'
local C = require_tenkz 'check'
local L = {}

-- ---------------------------------------------------------------- names and types
local GREEK = { alpha = 'α', beta = 'β', gamma = 'γ', delta = 'δ', epsilon = 'ε', eta = 'η', theta = 'θ', kappa = 'k', lambda = 'l', Lambda = 'Lam',
  mu = 'μ', nu = 'ν', xi = 'ξ', pi = 'p', rho = 'ρ', sigma = 'σ', tau = 'τ', phi = 'φ', chi = 'χ', psi = 'ψ', omega = 'ω', Delta = 'Δ', Gamma = 'Γ', Omega = 'Ω' }
local function identifier(l)
  local s = {}
  local function go(x)
    for i, y in ipairs(x) do
      if type(y) == 'table' then go(y)
      elseif y == '^' then s[#s + 1] = '_'
      elseif y == '_' then s[#s + 1] = '_'
      elseif y == '-' or y == '- 1' then s[#s + 1] = 'inv'
      elseif y:match('^%w$') then if not (y == '1' and s[#s] == 'inv') then s[#s + 1] = y end
      elseif GREEK[y:sub(2)] then s[#s + 1] = GREEK[y:sub(2)]
      elseif y:sub(1, 1) == '\\' then s[#s + 1] = y:gsub('%A', '') end
    end
  end
  go(l)
  return (table.concat(s):gsub('__+', '_'):gsub('^_', 'x_'))
end
local ORDER = { up = 1, down = 2, left = 3, right = 4, back = 5, front = 6 }
local function port_rank(p) local w, i = p:match('^(%a+)(%d*)$'); return (ORDER[w] or 9) * 100 + (tonumber(i) or 1) end
local function is_out(e) return e:byte(1) == 33 end
local function split_end(e) local v, p = e:match('^(%d+)%.(.*)$'); return tonumber(v), p end
local function side_of(e) return e:match('^!(%a+)') end
local function sorted_ends(G) local out = {}; for a in pairs(G.mate) do out[#out + 1] = a end; table.sort(out); return out end

-- ---------------------------------------------------------------- one theorem
local Theorem = {}; Theorem.__index = Theorem
local function theorem() return setmetatable({ parent = {}, physical = {}, tensors = {}, order = {}, types = {}, vars = {}, scope = 0 }, Theorem) end

-- Types are inferred: the two ends of a wire, equal ports of equal tensors and equal outer
-- legs of the two sides of an equation agree.  Every class becomes a type variable.
function Theorem:find(x)
  local p = self.parent; p[x] = p[x] or x
  while p[x] ~= x do x = p[x] end
  return x
end
function Theorem:class(G, e, scope)
  if is_out(e) then
    local c = scope .. e
    if side_of(e) == 'up' or side_of(e) == 'down' then self.physical[self:find(c)] = true end
    return c
  end
  local v, p = split_end(e)
  local c = S.key(S.star(G.label[v])) .. '.' .. p
  if p:match('^up') or p:match('^down') then self.physical[self:find(c)] = true end
  return c
end
function Theorem:learn(G, scope)
  for v = 1, G.n do
    local base = S.star(G.label[v]); local k = S.key(base)
    if not self.tensors[k] then
      local ports = { table.unpack(G.ports[v]) }
      table.sort(ports, function(a, b) return port_rank(a) < port_rank(b) end)
      self.tensors[k] = { name = identifier(base), ports = ports }; self.order[#self.order + 1] = k
    end
  end
  for _, a in ipairs(sorted_ends(G)) do
    local x, y = self:find(self:class(G, a, scope)), self:find(self:class(G, G.mate[a], scope))
    if x ~= y then self.parent[y] = x; self.physical[x] = self.physical[x] or self.physical[y] end
  end
end
function Theorem:type_of(c)
  local r = self:find(c)
  if not self.types[r] then
    local ph, n = self.physical[r] or false, 0
    for _, v in ipairs(self.vars) do if v.physical == ph then n = n + 1 end end
    self.types[r] = (ph and 'ι' or 'κ') .. ("'"):rep(n); self.vars[#self.vars + 1] = { name = self.types[r], physical = ph }
  end
  return self.types[r]
end

-- ---------------------------------------------------------------- formulas
-- sums: list of { name, type };  factors: { tensor, conjugate, at = port -> name, id };
-- deltas: { name, name }
local LETTERS = { ['ι'] = { 'i', 'j', 'k', 'l' }, ['κ'] = { 'a', 'b', 'c', 'd', 'e' } }
local function names(taken)                 -- fresh index names
  local used = {}
  for _, x in pairs(taken or {}) do used[x] = true end
  return function(ty)
    local pool, n = LETTERS[ty:match('^ι') or 'κ'], 0
    while true do
      for _, x in ipairs(pool) do local y = x .. (n > 0 and n or ''); if not used[y] then used[y] = true; return y end end
      n = n + 1
    end
  end
end
function Theorem:outer(G, scope, fresh)     -- the open legs, with names and types
  local ends, at, binders = {}, {}, {}
  for e in pairs(G.mate) do if is_out(e) then ends[#ends + 1] = e end end
  table.sort(ends, function(a, b) return port_rank((a:sub(2):gsub('%.', ''))) < port_rank((b:sub(2):gsub('%.', ''))) end)
  for _, e in ipairs(ends) do local ty = self:type_of(self:class(G, e, scope)); at[e] = fresh(ty); binders[#binders + 1] = { at[e], ty } end
  return at, binders, ends
end
-- the formula of a network whose open legs carry the names `at'
function Theorem:formula(G, at, fresh)
  if G.loops > 0 then S.fail('a closed circle has no formula yet') end
  local F = { sums = {}, factors = {}, deltas = {}, index = {} }
  for _, a in ipairs(sorted_ends(G)) do
    local b = G.mate[a]
    if is_out(a) and is_out(b) then if a < b then F.deltas[#F.deltas + 1] = { at[a], at[b] } end
    elseif not is_out(a) and not F.index[a] then
      if is_out(b) then F.index[a] = at[b]
      else
        local ty = self:type_of(self:class(G, a)); local x = fresh(ty)
        F.index[a], F.index[b] = x, x; F.sums[#F.sums + 1] = { x, ty }
      end
    end
  end
  for v = 1, G.n do
    local base, conj = S.star(G.label[v])
    local f = { tensor = self.tensors[S.key(base)], conjugate = conj, at = {}, id = v }
    for _, p in ipairs(f.tensor.ports) do f.at[p] = F.index[v .. '.' .. p] end
    F.factors[v] = f
  end
  return F
end
local function sum(vars, body)
  local s = {}
  for i, v in ipairs(vars) do s[i] = '∑ ' .. v[1] .. ' : ' .. v[2] .. ', ' end
  return table.concat(s) .. body
end
local function product(F, ren)
  ren = ren or {}
  local out = {}
  for _, f in ipairs(F.factors) do
    local t = { f.tensor.name }
    for _, p in ipairs(f.tensor.ports) do t[#t + 1] = ren[f.at[p]] or f.at[p] end
    out[#out + 1] = f.conjugate and 'star (' .. table.concat(t, ' ') .. ')' or table.concat(t, ' ')
  end
  for _, d in ipairs(F.deltas) do out[#out + 1] = ('(if %s = %s then 1 else 0)'):format(ren[d[1]] or d[1], ren[d[2]] or d[2]) end
  return #out > 0 and table.concat(out, ' * ') or '1'
end
local function text(F) return sum(F.sums, product(F)) end

-- Two formulas of equal networks: rename the sums, reorder the factors.
local function tuple(l) return #l == 1 and l[1] or '(' .. table.concat(l, ', ') .. ')' end
local function pick(l, i) local out = {}; for k, x in ipairs(l) do out[k] = x[i] end; return out end
local function reorder(F, H, partner, nested)   -- partner: factor of H -> factor of F
  local ren = {}
  for i, h in ipairs(H.factors) do
    local f = partner[i]
    for p, x in pairs(h.at) do ren[x] = f.at[p] end
  end
  local now, out = pick(F.sums, 1), {}
  local function under(k, proof) for i = k, 1, -1 do proof = 'Finset.sum_congr rfl fun ' .. now[i] .. ' _ => ' .. (i < k and '(' .. proof .. ')' or proof) end; return proof end
  for i, v in ipairs(H.sums) do             -- bring the sums into the order of H by exchanging neighbours
    local j = i; while now[j] ~= ren[v[1]] do j = j + 1 end
    while j > i do
      out[#out + 1] = 'refine Eq.trans (' .. under(j - 2, 'Finset.sum_comm') .. ') ?_'
      now[j - 1], now[j] = now[j], now[j - 1]; j = j - 1
    end
  end
  for _, x in ipairs(now) do out[#out + 1] = 'refine Finset.sum_congr rfl fun ' .. x .. ' _ => ?_' end
  out[#out + 1] = 'ring'
  if nested then                           -- the product of a sum is first multiplied out
    for i, t in ipairs(out) do out[i] = 'all_goals ' .. t end
    table.insert(out, 1, 'simp only [Finset.mul_sum]')
  end
  return table.concat(out, '\n      ')
end

-- ---------------------------------------------------------------- one rewrite
local function instance(G, env)
  local H = setmetatable({}, { __index = G }); H.label = {}
  for v = 1, G.n do H.label[v] = C.substitute(G.label[v], env) end
  return H
end
-- A sum in which some indices are tied by deltas, and the same sum without them.
local SIMP = 'simp only [Finset.mul_sum, mul_ite, mul_one, one_mul, mul_zero, Finset.sum_ite_irrel, Finset.sum_ite_eq, Finset.sum_ite_eq\', Finset.sum_const_zero, Finset.mem_univ, if_true]'
local function untie(frame, rest, inner)
  local rank, name = {}, {}
  for i, v in ipairs(frame) do rank[v[1]] = i end
  local function rep(x) while name[x] do x = name[x] end; return x end
  local left = {}
  for _, d in ipairs(inner.deltas) do
    local a, b = rep(d[1]), rep(d[2])
    if a == b then S.fail('a closed circle has no formula yet') end
    if (rank[a] or 0) < (rank[b] or 0) then a, b = b, a end
    if rank[a] then name[a] = b else left[#left + 1] = { d[1], d[2] } end
  end
  local E = { sums = {}, factors = {}, deltas = left }
  for _, v in ipairs(frame) do if not name[v[1]] then E.sums[#E.sums + 1] = v end end
  local function copy(f) local g = { tensor = f.tensor, conjugate = f.conjugate, id = f.id, at = {} }; for p, x in pairs(f.at) do g.at[p] = rep(x) end; return g end
  local r, k = { factors = {}, deltas = rest.deltas }, { factors = {}, deltas = left }
  for i, f in ipairs(rest.factors) do r.factors[i] = copy(f) end
  for i, f in ipairs(inner.factors) do k.factors[i] = copy(f) end
  local outer = { table.unpack(E.sums) }
  for _, v in ipairs(inner.sums) do E.sums[#E.sums + 1] = v end
  for _, f in ipairs(r.factors) do E.factors[#E.factors + 1] = f end
  for _, f in ipairs(k.factors) do E.factors[#E.factors + 1] = f end
  E.deltas = {}; for _, d in ipairs(rest.deltas) do E.deltas[#E.deltas + 1] = d end; for _, d in ipairs(left) do E.deltas[#E.deltas + 1] = d end
  E.nested = sum(outer, product(r) .. ' * (' .. sum(inner.sums, product(k)) .. ')')
  E.tied = #inner.deltas > 0
  return E
end

function Theorem:rewrite(x, at, law, name)
  local G, H = x.start, x.net
  local new = names(at)
  local FG, FH = self:formula(G, at, new), self:formula(H, at, new)
  local P, Q = instance(x.rule[1], x.env), instance(x.rule[2], x.env)
  local inv = {}; for v, w in pairs(x.map) do inv[w] = v end
  -- the names at the seam between the matched part and the rest
  local seam, port, frame, cut, inside = {}, {}, {}, {}, {}
  for e in pairs(P.mate) do
    if not is_out(e) then
      local v, p = split_end(e); local g = x.map[v] .. '.' .. p
      if is_out(P.mate[e]) then seam[P.mate[e]] = FG.index[g] else inside[FG.index[g]] = true end
    end
  end
  local extra = {}
  for _, c in ipairs(x.cuts) do
    local a, b = c[3], c[4]
    if is_out(a) and is_out(b) then seam[c[1]], seam[c[2]] = at[a], at[b]; cut[at[a] .. '=' .. at[b]] = true
    else
      if is_out(b) then a, b = b, a; seam[c[2]] = at[a] elseif is_out(a) then seam[c[1]] = at[a] end
      -- b is a leg of a tensor of the rest; it gets a name of its own
      local ty = self:type_of(self:class(G, b)); local y = new(ty)
      port[b] = y; extra[#extra + 1] = { y, ty }
      if c[3] == a then seam[c[1]] = seam[c[1]] or FG.index[a]; seam[c[2]] = y
      else seam[c[2]] = seam[c[2]] or FG.index[a]; seam[c[1]] = y end
    end
  end
  for _, v in ipairs(FG.sums) do if not inside[v[1]] then frame[#frame + 1] = v end end
  for _, v in ipairs(extra) do frame[#frame + 1] = v end
  local rest = { factors = {}, deltas = {} }
  for _, f in ipairs(FG.factors) do if not inv[f.id] then
    local g = { tensor = f.tensor, conjugate = f.conjugate, id = f.id, at = {} }
    for p, y in pairs(f.at) do g.at[p] = port[f.id .. '.' .. p] or y end
    rest.factors[#rest.factors + 1] = g
  end end
  for _, d in ipairs(FG.deltas) do if not (cut[d[1] .. '=' .. d[2]] or cut[d[2] .. '=' .. d[1]]) then rest.deltas[#rest.deltas + 1] = d end end
  local FP, FQ = self:formula(P, seam, new), self:formula(Q, seam, new)
  local function with(F) return sum(frame, product(rest) .. ' * (' .. text(F) .. ')') end
  local EP, EQ = untie(frame, rest, FP), untie(frame, rest, FQ)
  local k = #rest.factors
  local pG, pH = {}, {}
  for i, f in ipairs(rest.factors) do pG[f.id] = EP.factors[i]; pH[x.old[f.id]] = EQ.factors[i] end
  for v, w in pairs(x.map) do pG[w] = EP.factors[k + v] end
  for v, w in pairs(x.new) do pH[w] = EQ.factors[k + v] end
  local function turned(E, F, partner) local inverse = {}; for i, f in pairs(partner) do for j, g in ipairs(E.factors) do if g == f then inverse[j] = F.factors[i] end end end; return inverse end
  -- the rule, at the names of the seam
  local args = {}
  for i, e in ipairs(law.ends) do args[i] = seam[e] end
  local use = '(' .. name .. (#args > 0 and ' ' .. table.concat(args, ' ') or '') .. ')' .. (x.rule.flip and '.symm' or '')
  local out = { 'calc ' .. text(FG) }
  local function line(F, how) out[#out + 1] = '    _ = ' .. F .. ' := by\n      ' .. how end
  line(EP.nested, reorder(FG, EP, turned(EP, FG, pG), #FP.sums > 0))
  if EP.tied then line(with(FP), SIMP) end
  local cong = {}; for _, v in ipairs(frame) do cong[#cong + 1] = 'refine Finset.sum_congr rfl fun ' .. v[1] .. ' _ => ?_' end
  cong[#cong + 1] = 'exact congrArg (fun t => ' .. product(rest) .. ' * t) ' .. use
  line(with(FQ), table.concat(cong, '\n      '))
  if EQ.tied then line(EQ.nested, SIMP) end
  line(text(FH), reorder(EQ, FH, pH, #FQ.sums > 0))
  return text(FG), text(FH), table.concat(out, '\n')
end

-- ---------------------------------------------------------------- a chain of pictures
local function for_all(binders, statement)
  if #binders == 0 then return statement end
  local b = {}; for i, v in ipairs(binders) do b[i] = '(' .. v[1] .. ' : ' .. v[2] .. ')' end
  return '∀ ' .. table.concat(b, ' ') .. ',\n      ' .. statement
end
function L.proof(w, rules, p, copies, title)
  local T, steps = theorem(), {}
  for k, s in ipairs(p.steps) do
    local r = C.step(w, rules, s)
    if r.status ~= 'ok' then S.fail('step %s is not verified: %s', k, r.why) end
    steps[k] = r.paths[copies] or r.paths[0]
  end
  -- the hypotheses are the instances of the cited equations that are used
  local laws, order = {}, {}
  local function each(f) for k, d in ipairs(steps) do for _, x in ipairs(d.there) do f(x, k) end; for _, x in ipairs(d.back) do f(x, k) end end end
  each(function(x)
    local r, env = x.rule, {}
    for v, l in pairs(x.env) do env[#env + 1] = v .. S.key(l) end; table.sort(env)
    local id = r.law.name .. '/' .. r.law.part .. '/' .. r.copies .. '/' .. table.concat(env, ',')
    if not laws[id] then
      local a, b = r[1], r[2]
      if r.flip then a, b = b, a end
      if r.bar then a, b = a:bar(), b:bar() end
      local name = 'h_' .. r.law.name:gsub('^%a+:', ''):gsub('%W', '_') .. (r.law.part > 1 and '_' .. r.law.part or '') .. (r.copies > 0 and '_n' .. r.copies or '')
      for _, l in pairs(x.env) do name = name .. '_' .. identifier(l) end
      laws[id] = { name = name, a = instance(a, x.env), b = instance(b, x.env), scope = '#' .. #order }; order[#order + 1] = laws[id]
    end
    x.law = laws[id]; if r.bar then x.law.bar = true end
  end)
  for _, l in ipairs(order) do T:learn(l.a, l.scope); T:learn(l.b, l.scope) end
  local function goal(G) T:learn(G, 'goal') end
  for _, d in ipairs(steps) do goal(d.src); goal(d.dst) end
  each(function(x) goal(x.start); goal(x.net) end)

  local hyps, start = {}, {}
  for _, l in ipairs(order) do
    local fresh = names()
    local at, binders, ends = T:outer(l.a, l.scope, fresh)
    l.ends = ends
    hyps[#hyps + 1] = '    (' .. l.name .. ' : ' .. for_all(binders, text(T:formula(l.a, at, fresh)) .. '\n        = ' .. text(T:formula(l.b, at, fresh))) .. ')'
    if l.bar then
      local fr = names(); local at2, b2 = T:outer(l.a, l.scope, fr)
      start[#start + 1] = ('  have %s_star : %s := by\n    intro %s\n    simpa only [star_sum, star_mul\', star_star, apply_ite star, star_one, star_zero] using congrArg star (%s %s)')
        :format(l.name, for_all(b2, text(T:formula(l.a:bar(), at2, fr)) .. '\n        = ' .. text(T:formula(l.b:bar(), at2, fr))),
          table.concat(pick(b2, 1), ' '), l.name, table.concat(pick(b2, 1), ' '))
    end
  end
  local G0, G1 = steps[1].src, steps[#steps].dst
  local fresh = names(); local at, binders = T:outer(G0, 'goal', fresh)
  local function named(G) return T:formula(G, at, names(at)) end
  local body, chain, n = {}, {}, 0
  local function have(statement, proof) n = n + 1; body[#body + 1] = ('  have s%d : %s := by\n    %s'):format(n, statement, proof); return 's' .. n end
  local function same(A, B)                 -- equal networks, numbered differently
    A:key(); B:key()
    local FA, FB, partner = named(A), named(B), {}
    for i, v in ipairs(A.order) do partner[B.order[i]] = FA.factors[v] end
    if text(FA) == text(FB) then return end
    chain[#chain + 1] = have(text(FA) .. '\n      = ' .. text(FB), (reorder(FA, FB, partner):gsub('\n  ', '\n')))
  end
  local last
  for k, d in ipairs(steps) do
    if last then for a, b in pairs(last.mate) do if d.src.mate[a] ~= b then S.fail('the pictures around step %s name their open legs differently', k) end end end
    body[#body + 1] = '  -- step ' .. k .. ': ' .. (p.steps[k].reason ~= '' and p.steps[k].reason or 'the same network')
    local function apply(x) return T:rewrite(x, at, x.law, x.law.name .. (x.rule.bar and '_star' or '')) end
    for _, x in ipairs(d.there) do local a, b, how = apply(x); chain[#chain + 1] = have(a .. '\n      = ' .. b, how) end
    same(d.meet[1], d.meet[2])
    for i = #d.back, 1, -1 do local a, b, how = apply(d.back[i]); chain[#chain + 1] = have(a .. '\n      = ' .. b, how) .. '.symm' end
    last = d.dst
  end
  local conclusion = for_all(binders, text(named(G0)) .. '\n        = ' .. text(named(G1)))
  local head, out = {}, { 'theorem ' .. title }
  local params = {}
  for _, k in ipairs(T.order) do
    local t, ts = T.tensors[k], {}
    for i, q in ipairs(t.ports) do ts[i] = T:type_of(k .. '.' .. q) .. ' → ' end
    params[#params + 1] = '(' .. t.name .. ' : ' .. table.concat(ts) .. 'ℂ)'
  end
  local tv = pick(T.vars, 'name')
  if #tv > 0 then out[#out + 1] = '    {' .. table.concat(tv, ' ') .. ' : Type*} [Fintype ' .. table.concat(tv, '] [Fintype ') .. '] [DecidableEq ' .. table.concat(tv, '] [DecidableEq ') .. ']' end
  out[#out + 1] = '    ' .. table.concat(params, ' ')
  for _, h in ipairs(hyps) do out[#out + 1] = h end
  out[#out] = out[#out] .. ' :'
  out[#out + 1] = '    ' .. conclusion .. ' := by'
  for _, h in ipairs(start) do out[#out + 1] = h end
  if #binders > 0 then out[#out + 1] = '  intro ' .. table.concat(pick(binders, 1), ' ') end
  for _, h in ipairs(body) do out[#out + 1] = h end
  local term = chain[1] or 'rfl'
  for i = 2, #chain do term = '(' .. term .. ').trans ' .. chain[i] end
  out[#out + 1] = '  exact ' .. term
  return table.concat(out, '\n')
end

function L.document(T, src, copies)
  local w, rules, out = T.fresh(src), C.rules(src), {}
  out[1] = 'import Mathlib.Analysis.Complex.Basic\nimport Mathlib.Tactic.Ring\n\n/-! Written by `tn lean` from the pictures of a document. -/\n\nopen scoped BigOperators\nset_option linter.all false'
  for _, p in ipairs(C.proofs(src)) do
    local ok, e = pcall(L.proof, w, rules, p, copies or 0, 'picture_' .. p.line)
    out[#out + 1] = ok and e or '-- the proof at line ' .. p.line .. ' was not translated: ' .. (type(e) == 'table' and e.tenkz or error(e, 0))
  end
  return table.concat(out, '\n\n') .. '\n'
end
return L
