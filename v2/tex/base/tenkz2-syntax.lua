-- tenkz2, syntax: TeX source as tokens, lists, options and labels.  No meaning, no numbers.
local S = {}

-- A mistake of the user is an error of its own kind, with a text as from  string.format ; any other error
-- is a mistake in here and goes on.
function S.fail(...) error({ tenkz = string.format(...) }, 0) end
function S.reason(e) return type(e) == 'table' and e.tenkz or error(e, 0) end

-- ---------------------------------------------------------------- words that nobody knows
-- how many letters must be changed, left out, added, or exchanged with their neighbour
local function distance(a, b)
  local rows = { [0] = {} }
  for j = 0, #b do rows[0][j] = j end
  for i = 1, #a do
    rows[i] = { [0] = i }
    for j = 1, #b do
      local same = a:byte(i) == b:byte(j)
      local d = math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + (same and 0 or 1))
      local swapped = i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j)
      if swapped then d = math.min(d, rows[i - 2][j - 2] + 1) end
      rows[i][j] = d
    end
  end
  return rows[#a][#b]
end

-- the known word most like this one; each list has the words it knows as keys
local function nearest(word, lists)
  local best, least = nil, math.max(1, #word // 3) + 1
  for _, list in ipairs(lists) do for known in pairs(list) do
    local d = known == '' and math.huge or distance(word, known)
    if d < least or d == least and best and known < best then best, least = known, d end
  end end
  return best
end

-- fail because there is no  what  with this name
function S.unknown(what, word, ...)
  local near = nearest(word, { ... })
  S.fail('there is no %s  %s%s', what, word, near and ' , but there is  ' .. near or '')
end

-- ---------------------------------------------------------------- scanning
local function group(s, i)                         -- the end of the group that begins at i
  local depth, j = 0, i
  while j <= #s do
    local c = s:sub(j, j)
    if c == '\\' then j = j + 1
    elseif c == '{' then depth = depth + 1
    elseif c == '}' then depth = depth - 1 end
    if depth == 0 then return j end
    j = j + 1
  end
  S.fail('unbalanced braces in  %s', s)
end

-- the end of the environment that begins at i with  \begin{name}
local function environment(s, i)
  local depth, name, j = 0, s:match('^\\begin%s*(%b{})', i), i
  while name do
    local _, stop, word, other = s:find('\\(%a+)%s*(%b{})', j)
    if not stop then break end
    if other == name then depth = depth + (word == 'begin' and 1 or word == 'end' and -1 or 0) end
    if depth == 0 then return stop end
    j = s:find('}', j, true) + 1
  end
  S.fail('an environment without end in  %s', s)
end

-- One token starting at i, and where the next one starts: a control word, an escaped sign,
-- a {group}, an environment, a "text" or a character.
local function token(s, i)
  local c = s:sub(i, i)
  if c == '\\' then
    local w = s:match('^\\%a+', i)
    if w == '\\begin' then
      local j = environment(s, i)
      return s:sub(i, j), j + 1
    end
    if w then return w, i + #w + #s:match('^%s*', i + #w) end
    return s:sub(i, i + 1), i + 2
  elseif c == '{' then
    local j = group(s, i)
    return s:sub(i, j), j + 1
  elseif c == '"' and s:find('"', i + 1, true) then
    local j = s:find('"', i + 1, true)
    return s:sub(i, j), j + 1
  end
  local ch = s:match('^[%z\1-\127\194-\253][\128-\191]*', i) or c
  return ch, i + #ch
end
S.token = token                                    -- see above

-- without the spaces at both ends; without them and a pair of braces around everything
function S.trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
function S.unbrace(s)
  s = S.trim(s)
  if s:sub(1, 1) == '{' then
    local g, j = token(s, 1)
    if j > #s then return S.trim(g:sub(2, -2)) end
  end
  return s
end

-- without all pairs of braces around everything
function S.bare(s)
  local inner = S.unbrace(s)
  return inner == s and s or S.bare(inner)
end

-- Split at a control word or a sign of one or two characters that is not inside braces.
function S.split(s, sep, limit)
  local out, from, i = {}, 1, 1
  local two = #sep == 2 and sep:sub(1, 1) ~= '\\'
  while i <= #s do
    local t, j = token(s, i)
    local found = t == sep or two and s:sub(i, i + 1) == sep
    if found and not (limit and #out + 1 >= limit) then
      if t ~= sep then j = i + 2 end
      out[#out + 1] = s:sub(from, i - 1); from = j
    end
    i = j
  end
  out[#out + 1] = s:sub(from)
  return out
end

-- Split where (...) and [...] are closed as well.  A bracket without a partner, as in  [0,1) ,
-- does not hold the rest together.
local function balanced(s)
  local bare = s:gsub('"[^"]*"', '')
  return select(2, bare:gsub('[%(%[]', '')) <= select(2, bare:gsub('[%)%]]', ''))
end
-- the parts between separators that are in no bracket, as long as the brackets match
function S.divide(s, sep)
  local out, item = {}, nil
  for _, x in ipairs(S.split(s, sep)) do
    item = item and item .. sep .. x or x
    if balanced(item) then out[#out + 1] = item; item = nil end
  end
  for _, x in ipairs(item and S.split(item, sep) or {}) do out[#out + 1] = x end
  return out
end

-- the parts between commas, trimmed; no part for an empty text
function S.list(s)
  local out = S.divide(s or '', ',')
  for i, x in ipairs(out) do out[i] = S.trim(x) end
  if #out == 1 and out[1] == '' then return {} end
  return out
end

-- word, word=value, word[style], word[style]=value  as a list, so that the order is kept
-- Before [style] stands a word or the name of a tensor, which may have braces of its own.
local function styled(part)
  local open = part:gsub('%b{}', function(b) return ('.'):rep(#b) end)
  local word, behind = open:match '^([^=%[]*[^=%[%s])%s*%b[]()'
  if not word then return end
  local style, rest = part:sub(#word + 1, behind - 1):match '^%s*%[(.*)%]$', S.trim(part:sub(behind))
  if rest:find '^[^=]' then S.fail('nothing but  =value  follows the style in  %s', part) end
  return part:sub(1, #word), style, rest
end

-- options in order:  { key =, value =, style =, text = }  for  key[style]=value , .text is all of it
function S.options(s)
  local out = {}
  for _, part in ipairs(S.list(s)) do
    if part ~= '' then
      local key, style, rest = styled(part)
      local kv = S.split(style and rest or part, '=', 2)
      out[#out + 1] = { key = key or S.trim(kv[1]), value = kv[2] and S.unbrace(kv[2]), style = style,
                        text = part }
    end
  end
  return out
end

-- Is this word one of a list?  And the list without it.
function S.take(list, word)
  local rest, found = {}, false
  for _, x in ipairs(S.list(list)) do
    if x == word then found = true else rest[#rest + 1] = x end
  end
  return found, table.concat(rest, ',')
end

-- ---------------------------------------------------------------- legs
-- up  is a side,  up*3  three legs there,  up*  one for every line,  up!  one in all and  up_{1,4}  the first
-- and the fourth: the word, how many, and which.
function S.leg(text)
  local alone = text:match '^(.-)%s*!$'
  if alone then return alone, 1 end
  local word, count = text:match '^(.-)%s*%*%s*(.*)$'
  if word then return word, count == '' and '*' or tonumber(count) or S.fail(
    '%s*%s:  %s*3  is three legs, and  %s_{3}  the third one', word, count, word, word) end
  local side, which = text:match '^(%a+)%s*_%s*(.+)$'
  if side then return side, nil, S.unbrace(which) end
  return text
end

-- A.up ,  A.up_2 ,  A.(1,-1)  is a leg of  A :  the tensor and the leg, or nothing
function S.leg_of(text)
  for _, leg in ipairs { '%a+', '%a+_%w', '%a+_%b{}', '%b()' } do
    local who, word = text:match('^(.-)%.(' .. leg .. ')$')
    if who then return S.trim(who), word end
  end
end

-- ---------------------------------------------------------------- texts
-- A text is mathematics;  "words"  in it are words, and  \\  breaks their line.
function S.is_words(s) return s:sub(1, 1) == '"' or s:match('^\\text%s*{') ~= nil end
function S.is_vector(s) return s:sub(1, 1) == '|' or s:match('^\\langle%A') ~= nil end
-- the text with args[1] for  #1  and so on.  A space keeps a control word from a letter:  \langle#1|
function S.fill(text, args)
  return (text:gsub('()#(%d)()', function(i, k, j)
    local arg, before, after = args[tonumber(k)], text:sub(1, i - 1), text:sub(j, j)
    if not arg then return nil end
    local first = before:match '\\%a+$' and arg:match '^%a' and ' ' or ''
    return first .. arg .. (arg:match '\\%a+$' and after:match '[%a#]' and ' ' or '')
  end))
end
-- the text as TeX reads it, with  "words"  as words
function S.tex(s)
  if not s:find('"', 1, true) then return s end
  local out, i = {}, 1
  while i <= #s do
    local t, j = token(s, i)
    out[#out + 1] = #t > 1 and t:sub(1, 1) == '"' and '\\tnwords{' .. t:sub(2, -2) .. '}' or s:sub(i, j - 1)
    i = j
  end
  return table.concat(out)
end

-- the set of the words in a text:  { word = true }
function S.set(words)
  local out = {}
  for word in words:gmatch '%S+' do out[word] = true end
  return out
end

-- ---------------------------------------------------------------- labels
local TEXT = S.set [[\text \textrm \textsf \texttt \textbf \textit \mbox]]

-- A label as nested lists.  A_i^{\dagger} and A^\dagger_i are the same label, and so are  {A B}  and  A B .
-- Spaces count only in  \text{two words} , which is one item.
local function label(s)
  local out, i = {}, 1
  local function item()
    while i <= #s and s:match('^[%s~]', i) do i = i + 1 end
    if i > #s then return end
    local t; t, i = token(s, i)
    if t:sub(1, 1) == '{' then return label(t:sub(2, -2)) end
    local group = TEXT[t] and s:match('^%s*(%b{})', i)
    if group then t, i = t .. group, s:find('{', i, true) + #group end
    return t
  end
  while true do
    local t = item()
    if not t then break end
    if t == '^' or t == '_' then
      local a = item() or {}
      if type(a) ~= 'table' then a = { a } end
      local n = #out
      if t == '_' and out[n - 1] == '^' then
        table.insert(out, n - 1, a); table.insert(out, n - 1, '_')
      else out[n + 1] = t; out[n + 2] = a end
    elseif type(t) == 'table' and #t == 1 then out[#out + 1] = t[1]
    elseif t ~= '\\,' and t ~= '\\!' and t ~= '\\;' then out[#out + 1] = t end
  end
  return #out == 1 and type(out[1]) == 'table' and out[1] or out
end
S.label = label                                    -- see above
-- one string for a label, equal for equal labels
function S.key(l)
  if type(l) ~= 'table' then return l end
  local out = {}
  for i, x in ipairs(l) do out[i] = S.key(x) end
  return '{' .. table.concat(out, ' ') .. '}'
end

-- a label with names replaced by the tokens they stand for
function S.substitute(l, env)
  if type(l) == 'string' then return l end
  local out = {}
  for _, x in ipairs(l) do
    if type(x) == 'string' and env[x] then
      for _, y in ipairs(env[x]) do out[#out + 1] = y end
    else out[#out + 1] = S.substitute(x, env) end
  end
  return out
end

-- A label without the bar over all of it, and whether there was one:  \bar V , \overline{V_g}
function S.bar(l)
  if #l < 2 or l[1] ~= '\\bar' and l[1] ~= '\\overline' then return l, false end
  if type(l[2]) ~= 'table' then return { table.unpack(l, 2) }, true end
  local out = { table.unpack(l[2]) }
  return table.move(l, 3, #l, #out + 1, out), true
end

-- A label without the sign of transposition at its end, whether there was one, and whether
-- it conjugates too:  V^T , V^\dagger
local TRANSPOSE = S.set [[{T} {t} {\top} {\intercal} {\dagger}]]
TRANSPOSE['{\\mathsf T}'], TRANSPOSE['{\\mathrm T}'] = true, true
-- the label without a sign of transposition; is there one, and does it conjugate too
function S.transposed(l)
  local n = #l
  local sign = n >= 3 and l[n - 1] == '^' and S.key(l[n])
  if not TRANSPOSE[sign] then return l, false, false end
  return { table.unpack(l, 1, n - 2) }, true, sign == '{\\dagger}'
end

local SIGN = S.set [[\bullet \circ \oplus \ominus \times \otimes]]
-- Is the label a sign?  Signs are real tensors, which have no conjugate, and one that is drawn as a mark
-- needs no name beside it.
function S.is_sign(l) return SIGN[l[1]] == true end

-- The nucleus of \bar{A}_i^{[k]} is A, that of \mathcal{E}_1 is \mathcal{E}.
local ACCENT = S.set [[\bar \overline \tilde \widetilde \hat \widehat \check \breve \dot \ddot \vec
  \underline \mathring]]
local FONT = S.set [[\mathcal \mathbb \mathbf \mathrm \mathsf \mathfrak \mathscr \boldsymbol \bm
  \operatorname \mathit \text]]
-- the place behind an optional argument [ ... ] at i, or i
local function behind_optional(s, i)
  if s:sub(i, i) ~= '[' then return i end
  local depth, j = 0, i
  while j <= #s do
    local t, after = token(s, j)
    if t == '[' then depth = depth + 1 elseif t == ']' then depth = depth - 1 end
    if depth == 0 then return after end
    j = after
  end
  S.fail('a [ is not closed')
end

local BARE = { ['\\frac'] = 2, ['\\tfrac'] = 2, ['\\dfrac'] = 2, ['\\binom'] = 2, ['\\sqrt'] = 1 }
-- the first symbol of a text with its font, without accents, scripts and what follows
function S.nucleus(s)
  s = S.trim(s)
  if s == '' then return '' end
  local t, i = token(s, 1)
  if t:sub(1, 1) == '{' then return S.nucleus(t:sub(2, -2)) end
  if ACCENT[t] then return S.nucleus(s:sub(i)) end
  if FONT[t] and i <= #s then
    local x = token(s, i)
    return t .. (x:sub(1, 1) == '{' and x or '{' .. x .. '}')
  end
  if #t > 1 and t:sub(1, 1) == '\\' then            -- \sqrt[3]{x}
    local j = behind_optional(s, i)
    t, i = t .. s:sub(i, j - 1), j
  end
  local bare = BARE[t] or 0                        -- \frac{1}{2} , \frac12 , \sqrt2
  while t:sub(1, 1) == '\\' and i <= #s and (s:sub(i, i) == '{' or bare > 0) do
    local x
    x, i = token(s, i)
    t, bare = t .. (x:sub(1, 1) == '{' and x or '{' .. x .. '}'), bare - 1
  end
  return t
end

-- a label without its lower or without its upper indices
local function without(l, sign)
  local out, i = {}, 1
  while i <= #l do
    if l[i] == sign then i = i + 2 else out[#out + 1], i = l[i], i + 1 end
  end
  return out
end

-- what stands between the parentheses of a label that has nothing else but indices behind them
local function in_parentheses(l)
  local depth, n = 0, #l
  while n >= 3 and (l[n - 1] == '^' or l[n - 1] == '_') do n = n - 2 end
  for i, x in ipairs(l) do
    depth = depth + (x == '(' and 1 or x == ')' and -1 or 0)
    if depth == 0 then return i > 2 and i == n and { table.unpack(l, 2, i - 1) } or nil end
  end
end

-- what a name loses, one after the other, until a list has it
local LESS = { {}, { upper = true }, { bar = true }, { lower = true }, { bar = true, upper = true },
  { upper = true, lower = true }, { bar = true, lower = true }, { bar = true, upper = true, lower = true } }
local function find_label(list, whole)
  local _, transposed = S.transposed(whole)
  for _, less in ipairs(LESS) do
    local l = less.bar and S.bar(whole) or whole
    if less.upper then l = without(l, '^') end
    if less.lower then l = without(l, '_') end
    local found = list[S.key(l)]
    if found then return found, less.upper and transposed or false end
  end
  local inner = in_parentheses(whole)
  if not inner then return end
  local found, turned = find_label(list, inner)
  return found, turned ~= transposed
end
-- What a list has for a name.  \bar F^<_g  is looked for as it is, then with less and less of the bar, the
-- upper and the lower indices, and  (XY)^T  as  XY ; then as  F .  Gives also whether the name is a transpose
-- of the one it found:  V^\dagger , found as  V .
function S.named(list, text)
  if not list then return end
  local whole = S.label(text)
  local found, turned = find_label(list, whole)
  if found then return found, turned end
  return list[S.key(S.label(S.nucleus(text)))], select(2, S.transposed(whole))
end

-- the symbol at i with its accent, its scripts and its primes, and the place behind it
function S.is_accent(t) return ACCENT[t] or FONT[t] end
function S.symbol(s, i)
  local first, j = i, i
  repeat
    local t
    t, j = token(s, j)
  until not S.is_accent(t) or j > #s
  while s:match("^%s*[_^']", j) do
    local script
    script, j = token(s, s:match('^%s*()', j))
    if script ~= "'" then j = select(2, token(s, s:match('^%s*()', j))) end
  end
  return s:sub(first, j - 1), j
end

-- a token that is only for the eye
local SILENT = S.set [[& , . {} \quad \qquad \, \; \: \! \cdot \displaystyle \textstyle \limits
  \notag \nonumber]]
-- does a token say nothing about the value of a formula
function S.is_silent(t) return SILENT[t] == true or t:match '^[%s~]$' ~= nil end

-- the names in a table in the order of the alphabet
function S.sorted(t)
  local out = {}
  for name in pairs(t) do out[#out + 1] = name end
  table.sort(out)
  return out
end

-- dots stand for a column or a row that repeats
function S.has_dots(body) return body:find('\\c?dots%A') or body:find('\\c?dots$') or body:find('\\vdots') end

-- ---------------------------------------------------------------- scripts and brackets
-- A symbol with its scripts:  s_1^{-1}  is  { name = 's', sub = '1', sup = '-1' } .  Returns it
-- and the place behind it.
function S.with_scripts(s, i)
  local name, after = S.token(s, i)
  local out, behind = S.scripts(s, after)
  out.name = name
  return out, behind
end

-- the scripts _{...} and ^{...} at i, and the place behind them
function S.scripts(s, i)
  local out = {}
  while true do
    local sign, from = s:match('^%s*([_^])%s*()', i)
    if not sign then return out, i end
    local arg, after = S.token(s, from)
    out[sign == '_' and 'sub' or 'sup'], i = S.unbrace(arg), after
  end
end

-- the text inside the bracket ( that opens at i, and the place behind it
function S.bracket(s, i)
  local depth, j = 0, i
  while j <= #s do
    local t, after = S.token(s, j)
    if t == '(' then depth = depth + 1 elseif t == ')' then depth = depth - 1 end
    if depth == 0 then return s:sub(i + 1, j - 1), after end
    j = after
  end
  S.fail('a ( is not closed in  %s', s)
end

-- ---------------------------------------------------------------- arguments of a command
-- The argument {...} at i without its brackets, and the place behind it.  If there is none:
-- nothing, and the place of what is there instead.
function S.mandatory(s, i)
  i = s:match('^%s*()', i)
  if s:sub(i, i) ~= '{' then return nil, i end
  local t, after = S.token(s, i)
  return t:sub(2, -2), after
end

-- the same for an argument [...]
function S.optional(s, i)
  i = s:match('^%s*()', i)
  local after = behind_optional(s, i)
  if after == i then return nil, i end
  return s:sub(i + 1, after - 1):match '^(.*)%]', after
end

-- The arguments of a command, and the place behind them.  Its form has a letter for each:
--   m  mandatory      o  optional      e  optional, empty if it is not there
-- Nothing if a mandatory one is missing.
function S.arguments(s, i, form)
  local args, complete = {}, true
  for k = 1, #form do
    local kind, arg = form:sub(k, k), nil
    if kind == 'm' then arg, i = S.mandatory(s, i) else arg, i = S.optional(s, i) end
    if kind == 'm' and not arg then complete = false end
    args[k] = arg or kind == 'e' and '' or nil
  end
  return complete and args or nil, i
end

return S
