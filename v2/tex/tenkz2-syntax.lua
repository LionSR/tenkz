-- tenkz2, syntax: TeX source as tokens, lists, options and labels.  No meaning, no numbers.
local S = {}

function S.fail(...) error({ tenkz = string.format(...) }, 0) end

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

-- One token starting at i, and where the next one starts: a control word, an escaped sign,
-- a {group}, a "text" or a character.
local function token(s, i)
  local c = s:sub(i, i)
  if c == '\\' then
    local w = s:match('^\\%a+', i)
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
S.token = token

function S.trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
function S.unbrace(s)
  s = S.trim(s)
  if s:sub(1, 1) == '{' then
    local g, j = token(s, 1)
    if j > #s then return S.trim(g:sub(2, -2)) end
  end
  return s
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
function S.divide(s, sep)
  local out, item = {}, nil
  for _, x in ipairs(S.split(s, sep)) do
    item = item and item .. sep .. x or x
    if balanced(item) then out[#out + 1] = item; item = nil end
  end
  for _, x in ipairs(item and S.split(item, sep) or {}) do out[#out + 1] = x end
  return out
end

function S.list(s)
  local out = S.divide(s or '', ',')
  for i, x in ipairs(out) do out[i] = S.trim(x) end
  if #out == 1 and out[1] == '' then return {} end
  return out
end

-- word, word=value, word[style], word[style]=value  as a list, so that the order is kept
function S.options(s)
  local out = {}
  for _, part in ipairs(S.list(s)) do
    if part ~= '' then
      local kv = S.split(part, '=', 2)
      local key, value, style = S.trim(kv[1]), kv[2] and S.unbrace(kv[2]), nil
      local word, inside = part:match('^([%a%d ]-)%s*(%b[])')
      if word and word ~= '' then
        key, style = word, inside:sub(2, -2)
        local rest = S.trim(part:sub(#part:match('^[%a%d ]-%s*%b[]') + 1))
        value = rest:sub(1, 1) == '=' and S.unbrace(rest:sub(2)) or nil
      end
      out[#out + 1] = { key = key, value = value, style = style }
    end
  end
  return out
end

-- ---------------------------------------------------------------- texts
-- A text is mathematics;  "words"  in it are words, and  \\  breaks their line.
function S.is_words(s) return s:sub(1, 1) == '"' or s:match('^\\text%s*{') ~= nil end
function S.is_vector(s) return s:sub(1, 1) == '|' or s:match('^\\langle%A') ~= nil end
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

-- ---------------------------------------------------------------- labels
-- A label as nested lists.  A_i^{\dagger} and A^\dagger_i are the same label.
local function label(s)
  local out, i = {}, 1
  local function item()
    while i <= #s and s:match('^[%s~]', i) do i = i + 1 end
    if i > #s then return end
    local t; t, i = token(s, i)
    if t:sub(1, 1) == '{' then return label(t:sub(2, -2)) end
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
  return out
end
S.label = label
function S.key(l)
  if type(l) ~= 'table' then return l end
  local out = {}
  for i, x in ipairs(l) do out[i] = S.key(x) end
  return '{' .. table.concat(out, ' ') .. '}'
end

-- A label as base, complex conjugation and transposition:  V^\dagger is conjugate and
-- transposed, \bar V is conjugate, V^T is transposed.  Dots and signs are real.
local function set(words)
  local out = {}
  for w in words:gmatch '%S+' do out[w:gsub('_', ' ')] = true end
  return out
end
local TRANSPOSE = set [[{T} {t} {\top} {\mathsf_T} {\mathrm_T} {\intercal}]]
local REAL = set [[\bullet \circ \oplus \times \otimes]]
function S.star(l)
  local base, conj, turned = {}, false, false
  for i, x in ipairs(l) do base[i] = x end
  if (base[1] == '\\bar' or base[1] == '\\overline') and #base >= 2 then
    table.remove(base, 1); conj = true
    if type(base[1]) == 'table' then             -- \overline{V_g}
      local inner = table.remove(base, 1)
      for i = #inner, 1, -1 do table.insert(base, 1, inner[i]) end
    end
  end
  local n = #base
  if n >= 3 and base[n - 1] == '^' then
    local k = S.key(base[n])
    if k == '{\\dagger}' then conj, turned = not conj, true
    elseif TRANSPOSE[k] then turned = true end
    if turned then base[n] = nil; base[n - 1] = nil end
  end
  if REAL[base[1]] then conj = false end
  return base, conj, turned
end

-- The nucleus of \bar{A}_i^{[k]} is A.
local ACCENT = set [[\bar \overline \tilde \widetilde \hat \widehat \check \breve \dot \ddot \vec
  \underline \mathring]]
local FONT = set [[\mathcal \mathbb \mathbf \mathrm \mathsf \mathfrak \mathscr \boldsymbol \bm
  \operatorname \mathit \text]]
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
  return t
end

-- dots stand for a column or a row that repeats
function S.has_dots(body) return body:find('\\c?dots%A') or body:find('\\c?dots$') or body:find('\\vdots') end

return S
