-- tenkz2, sources: the declarations, equations and proofs of a TeX document, read without TeX.
--
--   picture   .command .opt .body    \tn[opt]{body} , \braid[opt]{body} , ...  (see language)
--             .at          where it begins in the text it was read from
--             .line        its line in the document, only from Source.pictures
--   formula   { text, picture, text, ... , text }: texts at odd places, pictures at even ones
--   chain     formulas with an equality sign between each and the next one
--   equations the picture equations with a label, in order;  .named[label]  is one of them
--             .label .number   its label and its place among them
--             [i]              a pair { formula, formula } that it says are equal
--   proof     .line .steps      .first .last  its first and last character
--             .checked         a tnproof, which LuaLaTeX checks where it stands
--   step      .before .after   the formulas on both sides of  \by[rel]{reason}
--             .line_of         the formula of the whole line that ends with .before
--             .rel .reason     as written, = and empty if they are left out
--             .line            the line of the \by
local S = require_tenkz 'syntax'
local Source = {}

-- the line of the i-th character
local function line_at(src, i) return select(2, src:sub(1, i):gsub('\n', '')) + 1 end

-- ---------------------------------------------------------------- files
-- In  \\%  and  \\[  the second backslash does not belong to what follows.  Both are hidden, so
-- that a sign can be looked for as it is; every character keeps its place.
local function hide_newlines(s) return (s:gsub('\\\\', '\1\1')) end

local function strip_comments(s)
  s = hide_newlines(s):gsub('\\%%', '\2\2'):gsub('%%[^\n]*', '')
  return (s:gsub('\2\2', '\\%%%%'):gsub('\1\1', '\\\\'))
end

-- a file by its path, or where TeX would find it
local function open(path)
  local f = io.open(path)
  if f then return f end
  local found = kpse and kpse.find_file(path, 'tex')
  return found and io.open(found) or io.open(path .. '.tex')
end

-- The text of a file with its \input and \include files, without comments; each of them is read once.  In
-- the count of lines a whole \input is one line.  Files beside it get its folder.
function Source.load(path)
  local seen, text = {}, nil
  local dir = path:match('^(.*/)') or ''
  local function included(name)
    if seen[name] or name:match('^tenkz2') then return '' end
    seen[name] = true
    local s = text(dir .. (name:match('%.%a+$') and name or name .. '.tex'))
    return s and s:gsub('\n', '\r') or ''
  end
  function text(file)
    local f = open(file)
    if not f then return nil end
    local s = strip_comments(f:read('a')):gsub('(\\begin) +{', '%1{'):gsub('(\\end) +{', '%1{')
    f:close()
    s = s:gsub('\\input%s*{([^}]*)}', included):gsub('\\include%s*{([^}]*)}', included)
    return (s:gsub('(\\tninput%s*%b[]%s*{)', '%1' .. dir):gsub('(\\tninput%s*{)', '%1' .. dir))
  end
  return text(path) or S.fail('there is no file %s', path)
end

-- ---------------------------------------------------------------- arguments
-- The argument at i without its brackets, and the place behind it.  If there is none:
-- nothing, and the place of what is there instead.
local function mandatory(s, i)                     -- {argument}
  i = s:match('^%s*()', i)
  if s:sub(i, i) ~= '{' then return nil, i end
  local t, after = S.token(s, i)
  return t:sub(2, -2), after
end

local function optional(s, i)                      -- [argument]
  i = s:match('^%s*()', i)
  local after = S.behind_optional(s, i)
  if after == i then return nil, i end
  return s:sub(i + 1, after - 1):match '^(.*)%]', after
end

-- ---------------------------------------------------------------- declarations
-- The arguments of a command, and the place behind them.  Its form has a letter for each:
--   m  mandatory      o  optional      e  optional, empty if it is not there
-- Nothing if a mandatory one is missing.
local function arguments(s, i, form)
  local args, complete = {}, true
  for k = 1, #form do
    local kind, arg = form:sub(k, k), nil
    if kind == 'm' then arg, i = mandatory(s, i) else arg, i = optional(s, i) end
    if kind == 'm' and not arg then complete = false end
    args[k] = arg or kind == 'e' and '' or nil
  end
  return complete and args or nil, i
end

-- Run the declarations of a source text in the world w; T holds the commands.  One in the body of a
-- macro, with #1 , says nothing before the macro is used.
function Source.declare(T, w, src)
  local i = 1
  while true do
    local _, last, name = src:find('\\(tn%a+)', i)
    if not last then return end
    i = last + 1
    local form = T.arguments[name]
    if form then
      local args, after = arguments(src, i, form)
      if args then
        local waits = name ~= 'tndefine' and table.concat(args, ' ', 2, #form):find '#%d'
        if not waits then T.declare[name](w, table.unpack(args, 1, #form)) end
        i = after
      end
    end
  end
end

-- ---------------------------------------------------------------- pictures
-- the next command of a language of the world w from i on, and the place behind it
local function next_command(w, s, i)
  for a, command, b in s:sub(i):gmatch '()(\\%a+)()' do
    if w.languages[command] then return i + a - 1, command, i + b - 1 end
  end
end

function Source.formula(w, s)
  local out, from = {}, 1
  while true do
    local a, command, b = next_command(w, s, from)
    if not a then break end
    local opt, body, i
    opt, i = optional(s, b)
    body, i = mandatory(s, i)
    if not body then S.fail('%s without a body', command) end
    out[#out + 1] = s:sub(from, a - 1)
    out[#out + 1] = { command = command, opt = opt or '', body = body, at = a }
    from = i
  end
  out[#out + 1] = s:sub(from)
  return out
end

function Source.pictures_in(formula)
  local out = {}
  for k = 2, #formula, 2 do out[#out + 1] = formula[k] end
  return out
end

-- What stands in verbatim is not typeset.  Its place is kept, so that lines keep their numbers.
local function blank_verbatim(src)
  local function blank(text) return (text:gsub('[^\n]', ' ')) end
  return (src:gsub('\\begin{verbatim}.-\\end{verbatim}', blank)
             :gsub('\\begin{verbatim%*}.-\\end{verbatim%*}', blank))
end

-- every picture of a document that is typeset
function Source.pictures(w, src)
  src = blank_verbatim(src)
  local out = Source.pictures_in(Source.formula(w, src))
  for _, picture in ipairs(out) do picture.line = line_at(src, picture.at) end
  return out
end

-- ---------------------------------------------------------------- equations
local DISPLAY = { equation = true, multline = true, align = true, alignat = true, flalign = true,
                  gather = true }
local ONE_EQUATION = { equation = true, multline = true }

-- A display may say several things side by side, with a space, a word or another relation in between.
local BETWEEN = {}
for word in ([[\quad \qquad \text \mbox ; \ne \neq \approx \simeq \sim \cong \propto \to \mapsto
  \le \ge \leq \geq < > \Rightarrow \implies \iff \Leftrightarrow \Longrightarrow]]):gmatch '%S+' do
  BETWEEN[word] = true
end

--   chains   .all                the chains so far
--            .apart              what has there been since the last thing that counts?  'sign' for
--                                something of BETWEEN,  'column' for only  &  or the end of a line
local Chains = {}
Chains.__index = Chains

function Chains:chain() return self.all[#self.all] end
function Chains:side() local chain = self:chain(); return chain[#chain] end

local function is_empty(side) return #side == 1 and not side[1]:find '%S' end
local function goes_on(side) return side[#side]:find '[+-]%s*$' ~= nil end

-- something that counts is written: it goes on with the side, or begins a new chain
function Chains:begin()
  local side = self:side()
  if self.apart and not is_empty(side) and not goes_on(side) then table.insert(self.all, { { '' } }) end
  self.apart = nil
end

function Chains:text(s)
  local i = 1
  while i <= #s do
    local t, j = S.token(s, i)
    if t == '\\by' then
      local rel
      rel, j = optional(s, j)
      j = select(2, mandatory(s, j))
      t = S.trim(rel or '=')
    end
    if t == '=' then
      table.insert(self:chain(), { '' })
      self.apart = nil
    elseif BETWEEN[t] then
      self.apart = 'sign'
      if t == '\\text' or t == '\\mbox' then j = select(2, mandatory(s, j)) end
    elseif t == '&' or t == '\\\\' then
      self.apart = self.apart or 'column'
      if t ~= '&' then j = select(2, optional(s, j)) end          -- \\[2pt]
    elseif t == '\\label' or t == '\\tag' then j = select(2, mandatory(s, j))
    else
      if (t == '+' or t == '-') and self.apart == 'column' then self.apart = nil end
      if not S.is_silent(t) then self:begin() end
      local side = self:side()
      side[#side] = side[#side] .. s:sub(i, j - 1)
    end
    i = j
  end
end

function Source.chains(formula)
  local chains = setmetatable({ all = { { { '' } } } }, Chains)
  for k, x in ipairs(formula) do
    if k % 2 == 1 then chains:text(x)
    else
      chains:begin()
      local side = chains:side()
      side[#side + 1], side[#side + 2] = x, ''
    end
  end
  return chains.all
end

-- the sides in a formula that are equal, if one of them has a picture: neighbours, and the two ends
-- of a chain, which are what one means by citing it
local function equal_pairs(formula)
  local out = {}
  local function add(p, q) if #p + #q > 2 then out[#out + 1] = { p, q } end end
  for _, chain in ipairs(Source.chains(formula)) do
    for k = 2, #chain do add(chain[k - 1], chain[k]) end
    if #chain > 2 then add(chain[1], chain[#chain]) end
  end
  return out
end

-- An equation between matrices is one for each entry:  ( a b ) = ( c d )  is read as  a = c \quad b = d .
-- An empty entry is zero, and  *  says nothing.
local MATRIX = '\\begin%s*{%a*matrix}(.-)\\end%s*{%a*matrix}'
local function entries(matrix)
  local out = {}
  for _, row in ipairs(S.split(matrix, '\\\\')) do
    for _, x in ipairs(S.split(row, '&')) do out[#out + 1] = x:find '%S' and S.trim(x) or '0' end
  end
  return out
end

local function entrywise(matrices)
  local out = {}
  for k = 1, #matrices[1] do
    local sides, known = {}, true
    for i, m in ipairs(matrices) do
      sides[i] = m[k] or S.fail('two matrices of different size are equal')
      known = known and sides[i] ~= '*'
    end
    if known then out[#out + 1] = table.concat(sides, ' = ') end
  end
  return table.concat(out, ' \\quad ')
end

local function without_matrices(s)
  local out, i = {}, 1
  while true do
    local from, last, matrix = s:find(MATRIX, i)
    if not from then return table.concat(out) .. s:sub(i) end
    local equal = {}
    repeat
      equal[#equal + 1] = entries(matrix)
      local stop = last
      last, matrix = select(2, s:find('^[%s&]*=[%s&]*' .. MATRIX, stop + 1))
      last = last or stop
    until not matrix
    out[#out + 1] = s:sub(i, from - 1) .. (#equal > 1 and entrywise(equal) or s:sub(from, last))
    i = last + 1
  end
end

-- the lines of an alignment; one that begins with a relation or a sign goes on with the line before
local function lines_of(body)
  local out = {}
  for k, line in ipairs(S.split(body, '\\\\')) do
    if k > 1 then line = line:gsub('^%b[]', '') end                  -- \\[2pt]
    local first = S.token(line, line:match '^[%s&]*()')
    local goes_on = first == '=' or first == '\\by' or first == '+' or first == '-'
    out[k] = { own = line, all = k > 1 and goes_on and out[k - 1].all .. line or line }
  end
  return out
end

-- the picture equations with a label
function Source.equations(w, src)
  local equations = { named = {} }
  for env, first in src:gmatch('\\begin%s*{(%a+)}()') do if DISPLAY[env] then
    local stop = src:find('\\end{' .. env .. '}', first, true) or S.fail('\\begin{%s} is not closed', env)
    local body = without_matrices(src:sub(first, stop - 1))
    for _, line in ipairs(ONE_EQUATION[env] and { { own = body, all = body } } or lines_of(body)) do
      local label = line.own:match('\\label%s*{([^}]*)}')
      local equation = label and equal_pairs(Source.formula(w, line.all))
      if equation and #equation > 0 then
        equation.label, equation.number = label, #equations + 1
        equations[equation.number], equations.named[label] = equation, equation
      end
    end
  end end
  return equations
end

-- ---------------------------------------------------------------- proofs
-- the texts between the \by of a chain; .by is the place of the \by in front of a text
local function links(body)
  local out, from, by = {}, 1, nil
  for a, after in body:gmatch('()\\by%f[%A]()') do
    out[#out + 1] = { text = body:sub(from, a - 1), by = by }
    from, by = after, a
  end
  out[#out + 1] = { text = body:sub(from), by = by }
  return out
end

-- options for every picture of a formula
local function with_options(formula, opt)
  for _, picture in ipairs(Source.pictures_in(formula)) do
    if opt then picture.opt = opt .. ',' .. picture.opt end
  end
  return formula
end

-- The proof in a display from first to last; nothing if there is no \by .  The options of
-- tnproof  are options of all its pictures.
local function read_proof(w, src, first, last)
  local options, from = optional(src, first)
  local chain = links(src:sub(from, last))
  if #chain == 1 then return nil end
  local steps, before = {}, with_options(Source.formula(w, chain[1].text), options)
  for k = 2, #chain do
    local text, by = chain[k].text, chain[k].by
    local rel, reason, i
    rel, i = optional(text, 1)
    reason, i = mandatory(text, i)
    local after = with_options(Source.formula(w, text:sub(i)), options)
    local chains, next_ones = Source.chains(before), Source.chains(after)
    steps[#steps + 1] = { before = chains[#chains][#chains[#chains]], after = next_ones[1][1],
                          line_of = before, rel = S.trim(rel or '='), reason = S.trim(reason or ''),
                          line = line_at(src, from + by - 1) }
    before = after
  end
  return { line = line_at(src, first - 1), steps = steps }
end

-- the same for what stands inside a display
function Source.proof(w, text) return read_proof(w, text, 1, #text) end

-- The next display from i on in a text with hidden newlines: .first and .last character inside it,
-- the place .behind it, and its environment
local function next_display(src, i)
  local function up_to(first, sign, env)
    local stop = src:find(sign, first, true) or #src
    return { first = first, last = stop - 1, behind = stop + 1, env = env }
  end
  while true do
    local a, b, env = src:find('\\begin%s*{(%a+%*?)}', i)
    local c, d = src:find('\\[', i, true)
    if not a and not c then return nil end
    if not a or c and c < a then return up_to(d + 1, '\\]') end
    if env == 'tnproof' or DISPLAY[env:match('%a+')] then return up_to(b + 1, '\\end{' .. env .. '}', env) end
    i = b + 1
  end
end

function Source.proofs(w, src)
  local out, signs = {}, hide_newlines(src)
  local display = next_display(signs, 1)
  while display do
    local ok, proof = pcall(read_proof, w, src, display.first, display.last)
    if not ok then S.fail('proof at line %d: %s', line_at(src, display.first - 1), S.reason(proof)) end
    if proof then
      proof.checked, proof.first, proof.last = display.env == 'tnproof', display.first, display.last
      out[#out + 1] = proof
    end
    display = next_display(signs, display.behind)
  end
  return out
end

return Source
