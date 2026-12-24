-- tenkz2, the Lean back end: a proof in pictures becomes a Lean theorem with its proof.
--
-- The cited equations are the hypotheses, the first and the last picture of the chain the two
-- sides of the conclusion, and the proof is made of the rewritings that the checker found.
-- Lean checks the result, so neither the drawing nor the checker has to be trusted.
--
--   law       a cited equation with its variables and dots filled in, used as a hypothesis
--             .name .a .b     its name, and its two sides as graphs
--             .scope          the name of its open ends                         (see formula)
--             .ends           the open ends that are its arguments, in order
--             .bar            is its complex conjugate used?
--   theorem   .derivations    one for each step of the proof                    (see match)
--             .laws .law[s]   the laws in order; the law of a rewriting s
--             .signature      its tensors and types                             (see formula)
--             .legs           the open legs of all pictures
--             .hypotheses     lines
--             .lines .count   the proof as lines, and the number of facts in it
--             .chain          terms that prove the conclusion one after the other
local S = require_tenkz 'syntax'
local C = require_tenkz 'check'
local Source = require_tenkz 'source'
local Match = require_tenkz 'match'
local Formula = require_tenkz 'formula'
local Calc = require_tenkz 'calc'
local pick, text, equation = Formula.pick, Formula.text, Formula.equation
local L = {}
local Theorem = {}
Theorem.__index = Theorem

-- add to the proof
function Theorem:say(...) self.lines[#self.lines + 1] = string.format(...) end

-- ---------------------------------------------------------------- laws
local function derivations(w, equations, proof, copies)
  local out = {}
  for k, step in ipairs(proof.steps) do
    local result = C.step(w, equations, step)
    if result.status ~= 'ok' then S.fail('step %s is not verified: %s', k, result.why) end
    local d = (result.paths[copies] or result.paths[0])[1]
    if not (d and d.plain) then S.fail('there is no translation of the sums and factors in step %s', k) end
    out[k] = d
  end
  return out
end

function Theorem:rewritings()
  local out = {}
  for _, d in ipairs(self.derivations) do for _, path in ipairs { d.there, d.back } do
    for _, s in ipairs(path) do out[#out + 1] = s end
  end end
  return out
end

-- A name for the law of a rewriting, and a key that is the same only for the same law.
local function name_law(s)
  local law, copies, vars = s.rule.law, s.rule.copies, {}
  for v in pairs(s.env) do vars[#vars + 1] = v end
  table.sort(vars)
  local name = 'h_' .. law.name:gsub('^%a+:', ''):gsub('%W', '_')
  if law.part > 1 then name = name .. '_' .. law.part end
  if copies > 0 then name = name .. '_n' .. copies end
  local key = { law.name, law.part, copies }
  for _, v in ipairs(vars) do
    name = name .. '_' .. Formula.identifier(s.env[v])
    key[#key + 1] = v .. S.key(s.env[v])
  end
  return name, table.concat(key, '/')
end

-- the two sides of the cited equation, as it is written in the document
local function law_sides(s)
  local a, b = s.rule.term.graph, s.rule.sum[1][2].graph
  if s.rule.flip then a, b = b, a end
  if s.rule.bar then a, b = a:conjugate(), b:conjugate() end
  return Match.instance(a, s.env), Match.instance(b, s.env)
end

-- Lean knows no crossings, in none of the pictures on the way
function Theorem:refuse_braids()
  local graphs = {}
  for _, d in ipairs(self.derivations) do table.move({ d.src, d.dst }, 1, 2, #graphs + 1, graphs) end
  for _, s in ipairs(self:rewritings()) do table.move({ s.start, s.net }, 1, 2, #graphs + 1, graphs) end
  for _, G in ipairs(graphs) do
    if G:has_braids() then S.fail('there is no translation of a crossing over or under') end
  end
end

function Theorem:find_laws()
  local known = {}
  for _, s in ipairs(self:rewritings()) do
    local name, key = name_law(s)
    local law = known[key]
    if not law then
      local a, b = law_sides(s)
      law = { name = name, a = a, b = b, scope = '#' .. #self.laws }
      known[key], self.laws[#self.laws + 1] = law, law
    end
    if s.rule.bar then law.bar = true end
    self.law[s] = law
  end
end

-- ---------------------------------------------------------------- the statement
local GOAL = 'goal'                                -- the scope of all pictures of the proof

function Theorem:learn_types()
  local signature = self.signature
  for _, law in ipairs(self.laws) do
    signature:learn(law.a, law.scope)
    signature:learn(law.b, law.scope)
  end
  for _, d in ipairs(self.derivations) do
    signature:learn(d.src, GOAL)
    signature:learn(d.dst, GOAL)
  end
  for _, s in ipairs(self:rewritings()) do
    signature:learn(s.start, GOAL)
    signature:learn(s.net, GOAL)
  end
end

function Theorem:intro(indent, names)
  if #names > 0 then self:say('%sintro %s', indent, table.concat(names, ' ')) end
end

local STAR = 'star_sum, star_mul\', star_star, apply_ite star, star_one, star_zero'

-- a law as a hypothesis, and a proof of its complex conjugate if that is used
function Theorem:assume(law)
  local signature = self.signature
  local function state(a, b)
    local fresh = Formula.names()
    local legs = signature:legs(a, law.scope, fresh)
    local F, H = signature:formula(a, legs.at, fresh), signature:formula(b, legs.at, fresh)
    return equation(legs.binders, F, H), legs
  end
  local statement, legs = state(law.a, law.b)
  law.ends = legs.ends
  self.hypotheses[#self.hypotheses + 1] = '    (' .. law.name .. ' : ' .. statement .. ')'
  if law.bar then
    local names = pick(legs.binders, 1)
    statement = state(law.a:conjugate(), law.b:conjugate())
    self:say('  have %s_star : %s := by', law.name, statement)
    self:intro('    ', names)
    local fact = table.concat({ law.name, table.unpack(names) }, ' ')
    self:say('    simpa only [%s] using congrArg star (%s)', STAR, fact)
  end
end

-- the formula of a picture of the proof
function Theorem:formula(G)
  local at = self.legs.at
  return self.signature:formula(G, at, Formula.names(at))
end

-- ---------------------------------------------------------------- the proof
-- prove that two formulas are equal, and give this fact a name
function Theorem:have(left, right, proof)
  self.count = self.count + 1
  self:say('  have s%d : %s\n      = %s := by\n    %s', self.count, left, right, proof)
  return 's' .. self.count
end

function Theorem:rewrite(s)
  local law = self.law[s]
  local name = law.name .. (s.rule.bar and '_star' or '')
  return self:have(Calc.step(self.signature, s, self.legs.at, name, law.ends))
end

-- from a graph to an equal one, which may have its tensors in another order
function Theorem:renumber(G, H)
  local F, E, partner = self:formula(G), self:formula(H), {}
  for v, w in pairs(G:partners(H)) do partner[w] = F.factors[v] end
  if text(F) == text(E) then return end
  local proof = table.concat(Calc.reorder(F, E, partner), '\n    ')
  self.chain[#self.chain + 1] = self:have(text(F), text(E), proof)
end

-- one step of the proof: forward from its first picture, and backward from its last one
function Theorem:follow(d)
  for _, s in ipairs(d.there) do self.chain[#self.chain + 1] = self:rewrite(s) end
  self:renumber(d.meet[1], d.meet[2])
  for i = #d.back, 1, -1 do self.chain[#self.chain + 1] = self:rewrite(d.back[i]) .. '.symm' end
end

-- Do the open legs have the same names in both readings of the picture between two steps?
local function check_seam(before, after, k)
  for a, b in pairs(before.dst.mate) do
    if after.src.mate[a] ~= b then
      S.fail('the pictures around step %s name their open legs differently', k)
    end
  end
end

function Theorem:prove(proof)
  self:intro('  ', pick(self.legs.binders, 1))
  for k, d in ipairs(self.derivations) do
    if k > 1 then check_seam(self.derivations[k - 1], d, k) end
    local reason = proof.steps[k].reason:gsub('%s+', ' ')
    self:say('  -- step %d: %s', k, reason ~= '' and reason or 'the same network')
    self:follow(d)
  end
  local term = self.chain[1] or 'rfl'
  for i = 2, #self.chain do term = '(' .. term .. ').trans ' .. self.chain[i] end
  self:say('  exact %s', term)
end

-- ---------------------------------------------------------------- the theorem as text
function Theorem:write(title)
  local d = self.derivations
  local conclusion = equation(self.legs.binders, self:formula(d[1].src), self:formula(d[#d].dst))
  local out = { 'theorem ' .. title }
  local parameters = self.signature:parameters()   -- this may add type variables
  local types = pick(self.signature.types, 'name')
  if #types > 0 then
    out[2] = '    {' .. table.concat(types, ' ') .. ' : Type*}'
      .. ' [Fintype ' .. table.concat(types, '] [Fintype ') .. ']'
      .. ' [DecidableEq ' .. table.concat(types, '] [DecidableEq ') .. ']'
  end
  out[#out + 1] = '    ' .. parameters
  for _, line in ipairs(self.hypotheses) do out[#out + 1] = line end
  out[#out] = out[#out] .. ' :'
  out[#out + 1] = '    ' .. conclusion .. ' := by'
  for _, line in ipairs(self.lines) do out[#out + 1] = line end
  return table.concat(out, '\n')
end

local function theorem(w, equations, proof, copies)
  local t = setmetatable({ derivations = derivations(w, equations, proof, copies), laws = {}, law = {},
                           signature = Formula.signature(), hypotheses = {}, lines = {}, count = 0,
                           chain = {} }, Theorem)
  t:refuse_braids()
  t:find_laws()
  t:learn_types()
  for _, law in ipairs(t.laws) do t:assume(law) end
  t.legs = t.signature:legs(t.derivations[1].src, GOAL, Formula.names())
  t:prove(proof)
  return t:write('picture_' .. proof.line)
end

-- ---------------------------------------------------------------- a document
local HEAD = [[
import Mathlib.Analysis.Complex.Basic
import Mathlib.Tactic.Ring

/-! Proofs in pictures, written by `tn to lean`. -/

open scoped BigOperators
set_option linter.all false
-- sums over many indices are put in another order step by step, which takes long
set_option maxHeartbeats 0]]

-- every proof of a source, with some number of extra copies in place of the dots
function L.document(source, copies)
  local equations, out = source:equations(), { HEAD }
  for _, proof in ipairs(source:proofs()) do
    local ok, e = pcall(theorem, source.world, equations, proof, copies)
    if not ok then
      local why = S.reason(e)
      e = '-- the proof at line ' .. proof.line .. ' was not translated: ' .. why
    end
    out[#out + 1] = e
  end
  return table.concat(out, '\n\n') .. '\n'
end

return L
