-- tenkz2, sources: the declarations, equations and proofs of a TeX document, read without TeX.
--
--   picture   .command .opt .body    \tn[opt]{body} , \braid[opt]{body} , ...  (see language)
--             .at          where it begins in the text it was read from
--             .line        its line in the document, only from Source.pictures
--   formula   { text, picture, text, ... , text }: texts at odd places, pictures at even ones
--   rules     label of an equation -> the pairs { picture, picture } that it says are equal
--   proof     .line .steps
--   step      .before .after   the formulas on both sides of  \by[rel]{reason}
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
-- the count of lines a whole \input is one line.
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
    local s = strip_comments(f:read('a'))
    f:close()
    return (s:gsub('\\input%s*{([^}]*)}', included):gsub('\\include%s*{([^}]*)}', included))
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

-- run the declarations of a source text in the world w; T holds the commands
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
        T.declare[name](w, table.unpack(args, 1, #form))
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

-- What a text says besides the alignment, spaces and labels of a display.
local SILENT = { '\\quad', '\\qquad', '\\[;,! ]', '\\label%s*{[^}]*}', '\\tag%s*{[^}]*}', '\\notag',
                 '\\nonumber', '[&{}%s%.,]' }
function Source.words(text)
  for _, pattern in ipairs(SILENT) do text = text:gsub(pattern, '') end
  return text
end

-- ---------------------------------------------------------------- equations
local DISPLAY = { equation = true, multline = true, align = true, alignat = true, flalign = true,
                  gather = true }
local ONE_EQUATION = { equation = true, multline = true }

-- the neighbours in a formula that are joined by = or by \by
local function equal_pairs(formula)
  local out = {}
  for k = 2, #formula - 2, 2 do
    local relation = Source.words(formula[k + 1])
    if relation == '=' or relation:match('^\\by') then out[#out + 1] = { formula[k], formula[k + 2] } end
  end
  return out
end

-- the picture equations with a label, and their labels in order
function Source.rules(w, src)
  local rules, order = {}, {}
  for env, first in src:gmatch('\\begin%s*{(%a+)}()') do if DISPLAY[env] then
    local stop = src:find('\\end{' .. env .. '}', first, true) or S.fail('\\begin{%s} is not closed', env)
    local body = src:sub(first, stop - 1)
    for _, line in ipairs(ONE_EQUATION[env] and { body } or S.split(body, '\\\\')) do
      local name = line:match('\\label%s*{([^}]*)}')
      local found = name and equal_pairs(Source.formula(w, (line:gsub('\\label%s*{[^}]*}', ''))))
      if found and #found > 0 then rules[name], order[#order + 1] = found, name end
    end
  end end
  return rules, order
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
    steps[#steps + 1] = { before = before, after = after, rel = S.trim(rel or '='),
                          reason = S.trim(reason or ''), line = line_at(src, from + by - 1) }
    before = after
  end
  return { line = line_at(src, first - 1), steps = steps }
end

-- The first and the last character inside the next display from i on, and the place behind it;
-- src is a text with hidden newlines.
local function next_display(src, i)
  local function up_to(first, sign)
    local stop = src:find(sign, first, true) or #src
    return first, stop - 1, stop + 1
  end
  while true do
    local a, b, env = src:find('\\begin%s*{(%a+%*?)}', i)
    local c, d = src:find('\\[', i, true)
    if not a and not c then return nil end
    if not a or c and c < a then return up_to(d + 1, '\\]') end
    if env == 'tnproof' or DISPLAY[env:match('%a+')] then return up_to(b + 1, '\\end{' .. env .. '}') end
    i = b + 1
  end
end

function Source.proofs(w, src)
  local out, signs = {}, hide_newlines(src)
  local first, last, after = next_display(signs, 1)
  while first do
    local ok, proof = pcall(read_proof, w, src, first, last)
    if not ok then S.fail('proof at line %d: %s', line_at(src, first - 1), S.reason(proof)) end
    out[#out + 1] = proof
    first, last, after = next_display(signs, after)
  end
  return out
end

return Source
