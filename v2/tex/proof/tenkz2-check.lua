-- tenkz2, the checker: does a step of a proof in pictures follow from the equations it cites?
--
-- A step
--   P \by{\eqref{a}, \eqref{b}} Q
-- holds when the labelled equations a and b lead from P to Q.  All of these are sums of pictures
-- with factors (see sum), most often a single picture.  A column of dots stands for any number of
-- copies, so a step with dots is checked with 0, 1 and 2 more of them.  In a picture with
-- braids lines may also be moved, which a step may give as its reason:  \by{isotopy} .
--
--   law      { plan, plan, name =, part = }: one of the equations with a label      (see sum)
--   rule     as in derive, and
--              .law
--              .copies    the number of extra copies for its dots
--              .bar       true for its complex conjugate
--              .flip      true when it is read from right to left
--           or .isotopy   a move of lines                                    (see isotopy)
--   result   .line .reason   of the step                                    (see source)
--            .status         ok, wrong, or unchecked
--            .why            the reason if the step is not ok
--            .rewrites       how many rewritings it takes, for each number of copies
--            .paths[n]       the derivations with n extra copies, one for each picture on the
--                            left                                           (see derive)
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local Graph = require_tenkz 'meaning'
local Sum = require_tenkz 'sum'
local Derive = require_tenkz 'derive'
local Isotopy = require_tenkz 'isotopy'
local Source = require_tenkz 'source'
local Change = require_tenkz 'change'
local C = {}

local MORE = 2                                     -- extra copies for the dots, at most

-- the graph of a picture with some more copies for its dots
function C.build(w, picture, copies)
  return Graph.of(N.elaborate(w, picture, copies or 0))
end

local function has_dots(...)
  for _, plan in ipairs { ... } do for _, p in ipairs(plan) do
    if p.picture and S.has_dots(p.picture.body) then return true end
  end end
  return false
end

local function same_outside(left, right)
  local outside
  for _, sum in ipairs { left, right } do for _, x in ipairs(sum) do
    outside = outside or x[2].graph:outside()
    if x[2].graph:outside() ~= outside then return false end
  end end
  return true
end

-- The two sides of an equation, where all pictures have the same open ends.  These are compared
-- by their places or else by their labels; nothing if they differ.
local function sides(w, p, q, copies)
  local function build(picture) return C.build(w, picture, copies) end
  local left, right = Sum.of(p, build), Sum.of(q, build)
  if same_outside(left, right) then return left, right end
  local known = true
  local function by_name(picture)
    local G = build(picture)
    local H = G:by_name()
    known = known and H ~= nil
    return H or G
  end
  left, right = Sum.of(p, by_name), Sum.of(q, by_name)
  if known and same_outside(left, right) then return left, right end
end

-- ---------------------------------------------------------------- rules
-- the labels in a reason, and those between the two ends of  \eqref{a}--\eqref{b}
local function labels_in(equations, reason)
  local out = {}
  for before, labels in reason:gmatch('([^\\]*)\\%a*ref%s*{([^}]*)}') do
    local list = S.list(labels)
    local from, to = equations.named[out[#out]], equations.named[list[1]]
    if from and to and (before:find('--', 1, true) or before:find '–') then
      for k = from.number + 1, to.number - 1 do out[#out + 1] = equations[k].label end
    end
    table.move(list, 1, #list, #out + 1, out)
  end
  return out
end

-- the equations cited in a reason
local function cited(equations, reason)
  local laws, unknown = {}, {}
  for _, label in ipairs(labels_in(equations, reason)) do
    local equation = equations.named[label]
    if not equation then unknown[#unknown + 1] = label end
    for part, pair in ipairs(equation or {}) do
      laws[#laws + 1] = { Sum.plan(pair[1]), Sum.plan(pair[2]), name = label, part = part }
    end
  end
  if #laws == 0 and #unknown > 0 then
    S.fail('%s is not a picture equation', table.concat(unknown, ', '))
  elseif #laws == 0 and reason ~= '' and not reason:find 'isotopy' then
    S.fail('no picture equation is cited')
  end
  return laws
end

-- add the rules that a law gives with some number of copies, one for each of its terms
local function add_rules(rules, w, law, copies)
  local left, right = sides(w, law[1], law[2], copies)
  if not left then S.fail('a cited equation has different open legs on its two sides') end
  local zero = Sum.minus(left, right)
  local function add(sum, bar)
    for i = 1, #sum do
      local rule = Derive.rule(sum, i, w.variables)
      if rule then
        rule.law, rule.copies, rule.bar, rule.flip = law, copies, bar, i > #left
        rules[#rules + 1] = rule
      end
    end
  end
  add(zero, false)
  local conjugate = Sum.conjugate(zero)
  if Sum.key(conjugate) ~= Sum.key(zero) then add(conjugate, true) end
end

local function rules_of(w, laws)
  local rules = {}
  for _, law in ipairs(laws) do
    for copies = 0, has_dots(law[1], law[2]) and MORE or 0 do add_rules(rules, w, law, copies) end
  end
  return rules
end

-- the moves of lines in all pictures of a step
local function add_moves(rules, left, right)
  local graphs = {}
  for _, sum in ipairs { left, right } do for _, x in ipairs(sum) do graphs[#graphs + 1] = x[2].graph end end
  for _, rule in ipairs(rules) do
    graphs[#graphs + 1] = rule.term.graph
    for _, x in ipairs(rule.sum) do graphs[#graphs + 1] = x[2].graph end
  end
  for _, move in ipairs(Isotopy.rules(graphs)) do
    local before, after = Sum.term(move[1], {}, {}), Sum.term(move[2], {}, {})
    local rule = Derive.rule({ { { 1, 1 }, before }, { { -1, 1 }, after } }, 1, {})
    rule.isotopy = true
    rules[#rules + 1] = rule
  end
end

-- ---------------------------------------------------------------- one step
-- the derivations of a step with some number of copies; or nothing, a status and a reason
local function derive(w, p, q, laws, copies)
  local left, right = sides(w, p, q, copies)
  if not left then return nil, 'wrong', 'the two sides have different open legs' end
  local rules = rules_of(w, laws)
  add_moves(rules, left, right)
  local derivations, why = Derive.search(left, right, rules)
  if derivations then return derivations end
  local where = has_dots(p, q) and ' (' .. copies .. ' extra copies for the dots)' or ''
  if why then return nil, 'unchecked', why .. where end
  local means = #laws == 0 and 'moving lines does' or 'the cited equations do'
  return nil, 'wrong', means .. ' not lead from one side to the other' .. where
end

-- fill in the result of a step; fails if the step is not one that can be checked
local function verify(w, equations, step, result)
  if step.rel ~= '=' then S.fail('the relation is %s', step.rel) end
  local p, q = Sum.plan(step.before), Sum.plan(step.after)
  if #step.before + #step.after == 2 then S.fail('there is no picture') end
  local laws, paths, counts = cited(equations, step.reason), {}, {}
  for copies = 0, has_dots(p, q) and MORE or 0 do
    local derivations, status, why = derive(w, p, q, laws, copies)
    if not derivations then
      result.status, result.why = status, why
      return
    end
    paths[copies], counts[#counts + 1] = derivations, 0
    for _, d in pairs(derivations) do counts[#counts] = counts[#counts] + d.length end
  end
  result.status, result.paths, result.rewrites = 'ok', paths, counts
end

-- the result of a step
function C.step(w, equations, step)
  local result = { line = step.line, reason = step.reason, status = 'unchecked', why = '' }
  local ok, e = pcall(verify, w, equations, step, result)
  if not ok then result.why = S.reason(e) end
  return result
end

-- ---------------------------------------------------------------- a proof in the document
-- Check a proof that is being typeset.  Returns the results of its steps, for each of its
-- pictures, in order, what the next step changes there, and for each step the tensors that
-- are found again; false if that is not known.
function C.proof(w, equations, text)
  local proof = Source.proof(w, text)
  local results, changes, kept = {}, {}, {}
  for k, step in ipairs(proof and proof.steps or {}) do
    local result = C.step(w, equations, step)
    local paths = result.paths or { [0] = {} }
    results[k], kept[k] = result, paths[0][1] and paths[0][1].dst and Change.kept(paths[0][1])
    local all, own = #step.line_of // 2, #step.before // 2
    for place = 1 - (all - own), own do
      local d = paths[0][place]
      changes[#changes + 1] = d and Change.of { d, paths[1] and paths[1][place] }
    end
  end
  return results, changes, kept
end

-- ---------------------------------------------------------------- a document
-- The proofs of a document, each as  { line =, steps = results } , and its equations.  Without
-- those that are checked where they stand, if only_rest is true.
function C.check(T, src, only_rest)
  local w, report = T.fresh(src), {}
  local equations = Source.equations(w, src)
  for _, proof in ipairs(Source.proofs(w, src)) do if not (only_rest and proof.checked) then
    local results = {}
    for k, step in ipairs(proof.steps) do results[k] = C.step(w, equations, step) end
    report[#report + 1] = { line = proof.line, steps = results }
  end end
  return report, equations
end

return C
