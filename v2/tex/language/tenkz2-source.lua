-- tenkz2, sources: the pictures, equations and proofs of a TeX document, read without TeX.
--
--   source    .text .world     its text without comments and verbatim, and what it declares
--             .worlds[k]       { world, from the character }: what is declared up to there, as TeX reads it
--             :pictures() :equations() :proofs()
--   picture   .command .opt .body    \tn[opt]{body} , \braid[opt]{body} , ...  (see language)
--             .world       what was declared before it
--             .at          where it begins in the text of the source
--             .line        its line in the document, only from source:pictures()
--   formula   { text, picture, text, ... , text }: texts at odd places, pictures at even ones
--   chain     formulas with an equality sign between each and the next one
--   equations the picture equations with a label, in order;  .named[label]  is one of them
--             .label .number   its label and its place among them
--             .world           what was declared before it
--             [i]              a pair { formula, formula } that it says are equal
--   proof     .line .steps      .first .last  its first and last character
--             .checked         a tnproof, which LuaLaTeX checks where it stands
--   step      .before .after   the formulas on both sides of  \by[rel]{reason}
--             .line_of         the formula of the whole line that ends with .before
--             .rel .reason     as written, = and empty if they are left out
--             .line            the line of the \by
local S = require_tenkz 'syntax'
local Declare = require_tenkz 'declare'
local Source = {}
Source.__index = Source

-- A function that gives the line of the i-th character.  It counts from the place of the last question on, so
-- questions in the order of the text take no longer than one.
local function lines_in(src)
  local place, line = 0, 1
  return function(i)
    if i < place then place, line = 0, 1 end
    line, place = line + select(2, src:sub(place + 1, i):gsub('\n', '')), i
    return line
  end
end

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

-- The text of a file in a folder with its \input and \include files, without comments; each of them is read
-- once.  In the count of lines a whole \input is one line.
local function load_text(folder, path)
  local seen, text = {}, nil
  local function included(name)
    if seen[name] or name:match('^tenkz2') then return '' end
    seen[name] = true
    name = name:match('%.%a+$') and name or name .. '.tex'
    local s = text(folder .. name) or text(name)
    return s and s:gsub('\n', '\r') or ''
  end
  function text(file)
    local f = open(file)
    if not f then return nil end
    local s = strip_comments(f:read('a')):gsub('(\\begin) +{', '%1{'):gsub('(\\end) +{', '%1{')
    f:close()
    return (s:gsub('\\input%s*{([^}]*)}', included):gsub('\\include%s*{([^}]*)}', included))
  end
  return text(path) or S.fail('there is no file %s', path)
end

-- What stands in verbatim is not typeset.  Its place is kept, so that lines keep their numbers.
local function blank_verbatim(src)
  local function blank(text) return (text:gsub('[^\n]', ' ')) end
  return (src:gsub('\\begin{verbatim}.-\\end{verbatim}', blank)
             :gsub('\\begin{verbatim%*}.-\\end{verbatim%*}', blank))
end

-- The source with this text and files in this folder.  Somebody who has read all in front of
-- \begin{document}  gives the world there.
function Source.of(text, folder, world)
  text = blank_verbatim(text)
  local body = world and text:match '\\begin%s*{document}()' or 1
  world = world or Declare.library(text, folder)
  local worlds = { { world, 1 } }
  for _, d in ipairs(Declare.list(text)) do if d.behind > body then
    world = Declare.after(world, d)
    worlds[#worlds + 1] = { world, d.behind }
  end end
  return setmetatable({ text = text, worlds = worlds, world = world }, Source)
end

-- what is declared before the i-th character
local function world_at(source, i)
  local k = #source.worlds
  while source.worlds[k][2] > i do k = k - 1 end
  return source.worlds[k][1]
end

-- the world of the document where its body begins, and the text in front of it if there is one
function Source:preamble()
  local text, i = self.text:match '^(.-)()\\begin%s*{document}'
  return world_at(self, i or 1), text
end

-- the source in a file
function Source.open(path, world)
  local folder = path:match '^(.*/)' or ''
  return Source.of(load_text(folder, path), folder, world)
end

-- ---------------------------------------------------------------- pictures
-- the next command of a language of the world w from i on, and the place behind it; the name in
-- \tndefine{\tree}  is none, though there is a language with it
local function next_command(w, s, i)
  local a, b = s:find('\\%a+', i)
  while a do
    local command, named = s:sub(a, b), s:sub(math.max(1, a - 15), a - 1):find '\\tndefine%s*{%s*$'
    if w.languages[command] and not named then return a, command, b + 1 end
    a, b = s:find('\\%a+', b + 1)
  end
end

-- a text as a formula, in a world; it stands behind so many characters of the source
function Source.formula(w, s, behind)
  local out, from = {}, 1
  while true do
    local a, command, b = next_command(w, s, from)
    if not a then break end
    local opt, body, i
    opt, i = S.optional(s, b)
    body, i = S.mandatory(s, i)
    if not body then S.fail('%s without a body', command) end
    out[#out + 1] = s:sub(from, a - 1)
    out[#out + 1] = { command = command, opt = opt or '', body = body, at = (behind or 0) + a, world = w }
    from = i
  end
  out[#out + 1] = s:sub(from)
  return out
end

-- its pictures
function Source.pictures_in(formula)
  local out = {}
  for k = 2, #formula, 2 do out[#out + 1] = formula[k] end
  return out
end

-- every picture of a document
function Source:pictures()
  local out, line_at = Source.pictures_in(Source.formula(self.world, self.text)), lines_in(self.text)
  for _, picture in ipairs(out) do
    picture.line, picture.world = line_at(picture.at), world_at(self, picture.at)
  end
  return out
end

-- ---------------------------------------------------------------- equations
local DISPLAY = S.set 'equation multline align alignat flalign gather'
local ONE_EQUATION = S.set 'equation multline'

-- A display may say several things side by side, with a space, a word or another relation in between.
local BETWEEN = S.set [[
  \quad \qquad \text \mbox ; \ne \neq \approx \simeq \sim \cong \propto \to \mapsto
  \le \ge \leq \geq < > \Rightarrow \implies \iff \Leftrightarrow \Longrightarrow]]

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
      rel, j = S.optional(s, j)
      j = select(2, S.mandatory(s, j))
      t = S.trim(rel or '=')
    end
    if t == '=' then
      table.insert(self:chain(), { '' })
      self.apart = nil
    elseif BETWEEN[t] then
      self.apart = 'sign'
      if t == '\\text' or t == '\\mbox' then j = select(2, S.mandatory(s, j)) end
    elseif t == '&' or t == '\\\\' then
      self.apart = self.apart or 'column'
      if t ~= '&' then j = select(2, S.optional(s, j)) end          -- \\[2pt]
    elseif t == '\\label' or t == '\\tag' then j = select(2, S.mandatory(s, j))
    else
      if (t == '+' or t == '-') and self.apart == 'column' then self.apart = nil end
      if not S.is_silent(t) then self:begin() end
      local side = self:side()
      side[#side] = side[#side] .. s:sub(i, j - 1)
    end
    i = j
  end
end

local function chains_of(formula)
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
  for _, chain in ipairs(chains_of(formula)) do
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
function Source:equations()
  local src, equations = self.text, { named = {} }
  for env, first in src:gmatch('\\begin%s*{(%a+)}()') do if DISPLAY[env] then
    local w = world_at(self, first)
    local stop = src:find('\\end{' .. env .. '}', first, true) or S.fail('\\begin{%s} is not closed', env)
    local body = without_matrices(src:sub(first, stop - 1))
    for _, line in ipairs(ONE_EQUATION[env] and { { own = body, all = body } } or lines_of(body)) do
      local label = line.own:match('\\label%s*{([^}]*)}')
      local equation = label and equal_pairs(Source.formula(w, line.all))
      if equation and #equation > 0 then
        equation.label, equation.number, equation.world = label, #equations + 1, w
        equations[equation.number], equations.named[label] = equation, equation
      end
    end
  end end
  return equations
end

-- ---------------------------------------------------------------- proofs
-- the texts between the \by of a chain; one begins at .first , behind the \by at .by
local function links(body)
  local out, from, by = {}, 1, nil
  for a, after in body:gmatch('()\\by%f[%A]()') do
    out[#out + 1] = { text = body:sub(from, a - 1), first = from, by = by }
    from, by = after, a
  end
  out[#out + 1] = { text = body:sub(from), first = from, by = by }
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
local function read_proof(w, src, first, last, line_at)
  local line, options, from = line_at(first - 1), S.optional(src, first)
  local chain = links(src:sub(from, last))
  if #chain == 1 then return nil end
  -- what stands in a text of the chain from its i-th character on
  local function formula(text, i)
    return with_options(Source.formula(w, text.text:sub(i), from + text.first + i - 3), options)
  end
  local steps, before = {}, formula(chain[1], 1)
  for k = 2, #chain do
    local text, by = chain[k].text, chain[k].by
    local rel, reason, i
    rel, i = S.optional(text, 1)
    reason, i = S.mandatory(text, i)
    local after = formula(chain[k], i)
    local chains, next_ones = chains_of(before), chains_of(after)
    steps[#steps + 1] = { before = chains[#chains][#chains[#chains]], after = next_ones[1][1],
                          line_of = before, rel = S.trim(rel or '='), reason = S.trim(reason or ''),
                          line = line_at(from + by - 1) }
    before = after
  end
  return { line = line, steps = steps }
end

-- the same for what stands inside a display
function Source.proof(w, text) return read_proof(w, text, 1, #text, lines_in(text)) end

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

-- all proofs of a document
function Source:proofs()
  local src, out, line_at = self.text, {}, lines_in(self.text)
  local signs = hide_newlines(src)
  local display = next_display(signs, 1)
  while display do
    local ok, proof = pcall(read_proof, world_at(self, display.first), src, display.first, display.last,
                            line_at)
    if not ok then S.fail('proof at line %d: %s', line_at(display.first - 1), S.reason(proof)) end
    if proof then
      proof.checked, proof.first, proof.last = display.env == 'tnproof', display.first, display.last
      out[#out + 1] = proof
    end
    display = next_display(signs, display.behind)
  end
  return out
end

return Source
