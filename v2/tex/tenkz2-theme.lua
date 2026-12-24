-- tenkz2, themes: how pictures look when nothing else is said.
--
--   theme    a list of options of a picture, and a palette.  It may begin with another theme, and it
--            says how things look, never what they are: with any theme a picture has the same network.
--   sheet    the file of a theme,  tenkz2-theme-NAME.tex ; it is read when its name is used first
--   looks    what theme and picture say together:  .size .gap ...  the numbers,  .sty[part]  a style,
--            .of[type]  .called[name]  the options of the tensors of a type, of those with a name
local S = require_tenkz 'syntax'
local Spell = require_tenkz 'spell'
local W = require_tenkz 'world'
local Theme = {}

local function words(s)
  local set = {}
  for word in s:gmatch '%a+' do set[word] = true end
  return set
end
local NUMBER = words 'size gap rowgap leg dot stroke rounding colour asked'
local OPTION = words 'theme palette shape'
local LOOK = words 'tint shape label size rotate bare clear lying pad mark'
Theme.NUMBER = NUMBER

-- ---------------------------------------------------------------- looks
local function append(list, more)
  local out = table.move(list or {}, 1, #(list or {}), 1, {})
  return table.move(more, 1, #more, #out + 1, out)
end

-- A word of two letters or more is a type, a part or a side, unless a tensor was declared with this
-- name;  A , A_L  and  \bar A  are names.
local function is_name(w, word)
  if not word:find '^%a%a+$' then return true end
  for _, names in pairs(w.names) do if names[S.key(S.label(word))] then return true end end
end

-- One option of a theme or a picture.  A sheet may speak of a type whose module is not loaded.
function Theme.set(w, looks, o)
  local k = o.key
  if not o.style then
    local number = NUMBER[k] and tonumber(o.value or '')
    if NUMBER[k] and not number then S.fail('%s=%s is not a number', k, o.value or '') end
    looks[k] = number or o.value
    return
  end
  local type, name = w.types[k], is_name(w, k) and not W.PART[k]
  if type then looks.of[k] = append(looks.of[k], S.options(o.style)) end
  if name then
    local key = S.key(S.label(k))
    looks.called[key] = append(looks.called[key], S.options(o.style))
  elseif W.PART[k] or W.DIR[k] then looks.sty[k] = W.chain(looks.sty[k], o.style)
  elseif not type and not (w.elsewhere and w.elsewhere(k)) then
    Spell.fail('part', k, W.PART, W.DIR, w.types)
  end
end

-- ---------------------------------------------------------------- themes
function Theme.find(w, name)
  if not w.themes[name] and w.sheet then w.sheet(name) end
  return w.themes[name] or Spell.fail('theme', name, w.themes, w.sheets and w.sheets() or {})
end

-- its options, those of the theme it begins with first
function Theme.options(w, name)
  local out = {}
  for _, o in ipairs(Theme.find(w, name)) do
    if o.key == 'theme' then out = append(out, Theme.options(w, o.value)) else out[#out + 1] = o end
  end
  return out
end

function Theme.looks(w, name)
  local looks = { sty = {}, of = {}, called = {} }
  for _, o in ipairs(Theme.options(w, name)) do
    if o.key ~= 'palette' then Theme.set(w, looks, o) end
  end
  return looks
end

-- its colours in order:  { name, six hexadecimal digits }
function Theme.palette(w, name)
  local out, at = {}, {}
  for _, o in ipairs(Theme.options(w, name)) do if o.key == 'palette' then
    for _, c in ipairs(S.options(o.value)) do
      at[c.key] = at[c.key] or #out + 1
      out[at[c.key]] = { c.key, c.value }
    end
  end end
  return out
end

-- ---------------------------------------------------------------- declaring one
local function read_palette(w, text)
  for _, c in ipairs(S.options(text)) do
    if not (c.value or ''):find '^%x%x%x%x%x%x$' then
      S.fail('the colour  %s  needs six hexadecimal digits, like  %s=2C6FB0', c.key, c.key)
    end
    w.colours[c.key] = true
  end
end

-- the options of a type or a name in a theme
local function only_looks(w, of, style)
  for _, o in ipairs(S.options(style)) do
    local k = o.key
    local meaning = not o.style and (w.types[k] or W.DIR[k] or W.DIAGONAL[k])
      or not LOOK[k] and (W.LOOK[k] or W.NUMBER[k] or W.SHORT[k])
    if meaning and not (LOOK[k] or W.PART[k]) then
      S.fail('%s[%s] changes more than the look; it belongs to a type or a picture, not to a theme', of, k)
    end
  end
end

function Theme.declare(w, name, how)
  local list = S.options(how)
  for _, o in ipairs(list) do
    if o.key == 'theme' then Theme.find(w, o.value)
    elseif o.key == 'palette' then read_palette(w, o.value)
    elseif o.style then
      if not W.PART[o.key] then only_looks(w, o.key, o.style) end
    elseif not (NUMBER[o.key] or OPTION[o.key]) then
      Spell.fail('option of a theme', o.key, NUMBER, OPTION)
    end
  end
  w.themes[name] = list
  local ok, e = pcall(Theme.looks, w, name)
  if not ok then
    w.themes[name] = nil
    error(e, 0)
  end
end

return Theme
