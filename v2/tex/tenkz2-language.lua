-- tenkz2, languages: a kind of object has a command of its own and is written in its own terms.
--   \tn{ A & B }     \braid{ s_1 s_2^{-1} }     \tree{ ((a b)_e c)_d }     \circuit{ H(a); X(b)|a }
--
-- \tnlanguage{\braid}{braid}  declares a command.  A language is a layout of that name and, if it
-- has statements of its own, a reader that translates them into rows and lines.  Behind the
-- reader there is one text only, so what is drawn, checked and exported is the same for all.
--
-- A language changes only what a statement is.  Everything else is one for all of them:
--   \\  ends a line          {x : options}  is a cell, wherever a label may stand
--   \for \where             repeat a statement
--   \at \on \wire \face ...   are lines about places, with the same meaning everywhere
local S = require_tenkz 'syntax'
local Read = require_tenkz 'read'
local W = require_tenkz 'world'
local Language = {}
local languages = {}

-- read(lines, given, world, time)  gets the statements and returns a list of rows and lines and, perhaps,
-- options of the picture;  time  is the way in which the picture is read.
-- `words' are options of the language and not of the picture:  given  holds those that are there;
-- `between' stands between the statements that a loop makes.
function Language.reader(name, words, read, between)
  local known = {}
  for word in words:gmatch '%a+' do known[word] = true end
  languages[name] = { words = known, read = read, between = between or ' ' }
end

-- A language whose text is no picture but says where one is:  find(body, given)  returns this picture, as
-- its command, options and body.
function Language.finder(name, words, find)
  Language.reader(name, words)
  languages[name].find = find
end

local function sort_out(options, words)
  local given, others = {}, {}
  for _, part in ipairs(S.list(options)) do
    local o = S.options(part)[1]
    if o and words[o.key] then given[o.key] = o.value or true else others[#others + 1] = part end
  end
  return given, others
end

local function time_of(w, options)
  local time = 'right'
  for _, o in ipairs(W.options(w, S.options(options))) do if o.key == 'time' then time = o.value end end
  return time
end

-- the options and the text that a picture has as a picture of  \tn
function Language.translate(w, picture)
  local name = w.languages[picture.command]
  if not name or name == '' then return picture.opt, picture.body end
  local language = languages[name]
  if not language then return name .. ', ' .. picture.opt, picture.body end
  local given, others = sort_out(picture.opt, language.words)
  if language.find then
    local found = language.find(picture.body, given)
    found.opt = table.concat({ found.opt, table.unpack(others) }, ', ')
    return Language.translate(w, found)
  end
  local own, free = Read.statements(picture.body, w.words, language.between)
  table.insert(others, 1, name)
  local lines, more = language.read(own, given, w, time_of(w, table.concat(others, ', ')))
  table.move(free, 1, #free, #lines + 1, lines)
  if more then table.insert(others, 2, more) end
  return table.concat(others, ', '), table.concat(lines, ' \\\\ ')
end

-- ---------------------------------------------------------------- what readers share
-- A symbol with its scripts:  s_1^{-1}  is  { name = 's', sub = '1', sup = '-1' } .  Returns it
-- and the place behind it.
function Language.symbol(s, i)
  local name, after = S.token(s, i)
  local out, behind = Language.scripts(s, after)
  out.name = name
  return out, behind
end

-- the scripts _{...} and ^{...} at i, and the place behind them
function Language.scripts(s, i)
  local out = {}
  while true do
    local sign, from = s:match('^%s*([_^])%s*()', i)
    if not sign then return out, i end
    local arg, after = S.token(s, from)
    out[sign == '_' and 'sub' or 'sup'], i = S.unbrace(arg), after
  end
end

-- the text inside the bracket ( that opens at i, and the place behind it
function Language.bracket(s, i)
  local depth, j = 0, i
  while j <= #s do
    local t, after = S.token(s, j)
    if t == '(' then depth = depth + 1 elseif t == ')' then depth = depth - 1 end
    if depth == 0 then return s:sub(i + 1, j - 1), after end
    j = after
  end
  S.fail('a ( is not closed in  %s', s)
end

return Language
