-- tenkz2, the checker: does a step of a proof in pictures follow from the equations it cites?
--
-- A labelled picture equation is a rewrite rule.  A step
--   P \by{\eqref{a}, \eqref{b}} Q
-- holds when the rules a and b lead from P to Q.  A column of dots stands for any number of
-- copies, so a step with dots is checked with 0, 1 and 2 more of them.  In a picture with
-- braids lines may also be moved, which a step may give as its reason:  \by{isotopy} .
--
--   rule     { P, Q } as in match, and
--              .law       { picture, picture, name =, part = }: a cited equation
--              .copies    the number of extra copies for its dots
--              .bar       true for its complex conjugate
--              .flip      true when it is read from right to left
--           or .isotopy   a move of lines                                    (see isotopy)
--   result   .line .reason   of the step                                    (see source)
--            .status         ok, wrong, or unchecked
--            .why            a remark, or the reason if the step is not ok
--            .rewrites       how many rewritings it takes, for each number of copies
--            .paths[n]       the derivation with n extra copies             (see match)
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local Graph = require_tenkz 'graph'
local Match = require_tenkz 'match'
local Isotopy = require_tenkz 'isotopy'
local Source = require_tenkz 'source'
local Change = require_tenkz 'change'
local C = {}

local MORE = 2                                     -- extra copies for the dots, at most

function C.build(w, picture, copies)
  return Graph.of(N.elaborate(w, picture, copies or 0))
end

local function has_dots(p, q) return S.has_dots(p.body) or S.has_dots(q.body) end

-- Two sides with the same open ends, compared by their places or else by their labels;
-- nothing if they differ.
local function sides(w, p, q, copies)
  local G, H = C.build(w, p, copies), C.build(w, q, copies)
  if G:outside() == H:outside() then return G, H end
  G, H = G:by_name(), H:by_name()
  if G and H and G:outside() == H:outside() then return G, H end
end

-- ---------------------------------------------------------------- rules
-- the equations cited in a reason
local function cited(rules, reason)
  local laws, unknown = {}, {}
  for labels in reason:gmatch('\\%a*ref%s*{([^}]*)}') do for _, name in ipairs(S.list(labels)) do
    if not rules[name] then unknown[#unknown + 1] = name end
    for part, pair in ipairs(rules[name] or {}) do
      laws[#laws + 1] = { pair[1], pair[2], name = name, part = part }
    end
  end end
  if #laws == 0 and #unknown > 0 then
    S.fail('%s is not a picture equation', table.concat(unknown, ', '))
  elseif #laws == 0 and reason ~= '' and not reason:find 'isotopy' then
    S.fail('no picture equation is cited')
  end
  return laws
end

-- add the rules that a law gives with some number of copies, in both directions
local function add_rules(rules, w, law, copies)
  local P, Q = sides(w, law[1], law[2], copies)
  if not P then S.fail('a cited equation has different open legs on its two sides') end
  local function add(p, q, bar)
    rules[#rules + 1] = { p, q, law = law, copies = copies, bar = bar }
    rules[#rules + 1] = { q, p, law = law, copies = copies, bar = bar, flip = true }
  end
  add(P, Q)
  local barP, barQ = P:conjugate(), Q:conjugate()
  if barP:key() ~= P:key() or barQ:key() ~= Q:key() then add(barP, barQ, true) end
end

local function rules_of(w, laws)
  local rules = {}
  for _, law in ipairs(laws) do
    for copies = 0, has_dots(law[1], law[2]) and MORE or 0 do add_rules(rules, w, law, copies) end
  end
  return rules
end

-- ---------------------------------------------------------------- one step
-- the only picture on a side of a step, and what is written around it
local function only_picture(formula)
  if #formula ~= 3 then S.fail('a side is not a single picture') end
  return formula[2], Source.words(formula[1]) .. Source.words(formula[3])
end

-- the derivation of a step with some number of copies; or nothing, a status and a reason
local function derive(w, p, q, laws, copies)
  local G, H = sides(w, p, q, copies)
  if not G then return nil, 'wrong', 'the two sides have different open legs' end
  local rules, graphs = rules_of(w, laws), { G, H }
  for _, rule in ipairs(rules) do table.move(rule, 1, 2, #graphs + 1, graphs) end
  local moves = Isotopy.rules(graphs)
  table.move(moves, 1, #moves, #rules + 1, rules)
  local derivation, why = Match.search(G, H, rules, w.variables)
  if derivation then return derivation end
  local where = has_dots(p, q) and ' (' .. copies .. ' extra copies for the dots)' or ''
  if why then return nil, 'unchecked', why .. where end
  local means = #laws == 0 and 'moving lines does' or 'the cited equations do'
  return nil, 'wrong', means .. ' not lead from one side to the other' .. where
end

-- fill in the result of a step; fails if the step is not one that can be checked
local function verify(w, rules, step, result)
  local p, before = only_picture(step.before)
  local q, after = only_picture(step.after)
  if step.rel ~= '=' then S.fail('the relation is %s', step.rel) end
  local laws, paths, counts = cited(rules, step.reason), {}, {}
  for copies = 0, has_dots(p, q) and MORE or 0 do
    local derivation, status, why = derive(w, p, q, laws, copies)
    if not derivation then
      result.status, result.why = status, why
      return
    end
    paths[copies] = derivation
    counts[#counts + 1] = #derivation.there + #derivation.back
  end
  result.status, result.paths, result.rewrites = 'ok', paths, counts
  if before .. after ~= '' then result.why = 'factors are not checked' end
end

function C.step(w, rules, step)
  local result = { line = step.line, reason = step.reason, status = 'unchecked', why = '' }
  local ok, e = pcall(verify, w, rules, step, result)
  if not ok then result.why = S.reason(e) end
  return result
end

-- ---------------------------------------------------------------- a proof in the document
-- Check a proof that is being typeset.  Returns the results of its steps, for each of its
-- pictures, in order, what the next step changes there, and for each step the tensors that
-- are found again; false if that is not known.
function C.proof(w, rules, text)
  local proof = Source.proofs(w, text)[1]
  local results, changes, kept = {}, {}, {}
  for k, step in ipairs(proof and proof.steps or {}) do
    local result = C.step(w, rules, step)
    results[k], kept[k] = result, result.status == 'ok' and Change.kept(result.paths[0])
    for _ in ipairs(Source.pictures_in(step.before)) do
      changes[#changes + 1] = result.status == 'ok' and Change.of { result.paths[0], result.paths[1] }
    end
  end
  return results, changes, kept
end

-- ---------------------------------------------------------------- a document
-- The proofs of a document, each as  { line =, steps = results } , and the labels of its
-- equations.
function C.check(T, src)
  local w, report = T.fresh(src), {}
  local rules, order = Source.rules(w, src)
  for i, proof in ipairs(Source.proofs(w, src)) do
    local results = {}
    for k, step in ipairs(proof.steps) do results[k] = C.step(w, rules, step) end
    report[i] = { line = proof.line, steps = results }
  end
  return report, order
end

return C
