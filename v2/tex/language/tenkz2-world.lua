-- tenkz2, the world: what a document has declared, and the one rule for options.
-- Types, names, shapes, layouts and themes are data; nothing here knows what they mean.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Number = require_tenkz 'number'
local DIR, DIAGONAL = Space.DIR, Space.DIAGONAL
local W = {}


-- ---------------------------------------------------------------- declarations
-- A world holds everything a document declares; layouts may have names of their own.
--   .types .shapes .themes .colours   by their names
--   .names[scope][label]     the options of a tensor with this label, in a layout or everywhere
--   .layouts .options        the options that a layout stands for; those of all pictures
--   .words .variables        what \tndefine and \tnvar declare
--   .languages[command]      the name of the language in which the body of a command is written
--   .is_tikz(key)   does TikZ know this option?  Set where TikZ is at hand.
--   .sheet(w, name)          reads the file of a theme in the world w, see  theme
--   .sheets()                the names of the files there are
--   .elsewhere(type)         is this a type of a module that is not loaded?
--   .used[name]              the modules and sheets that are read
--   .said                    the text of every declaration of the document, in order
--   .folder                  of the document, as it stands in front of the names of its files
function W.new()
  return { types = {}, names = { [''] = {} }, shapes = {}, layouts = {}, themes = {}, colours = {},
    variables = {}, options = {}, words = {}, languages = {}, used = {}, said = {}, folder = '',
    is_tikz = function() return true end }
end

-- A world with the same declarations; what is declared in one of them later is not known in the other.
function W.copy(w)
  local function shallow(x)
    if type(x) ~= 'table' then return x end
    local out = {}
    for k, v in pairs(x) do out[k] = v end
    return out
  end
  local out = {}
  for k, v in pairs(w) do out[k] = shallow(v) end
  for scope, names in pairs(w.names) do out.names[scope] = shallow(names) end
  return out
end

-- options with those of a layout in its place, behind the list  out  if there is one
function W.unfold(w, list, out)
  out = out or {}
  for _, o in ipairs(list) do
    local layout = not o.value and w.layouts[o.key]
    if layout then W.unfold(w, layout, out) else out[#out + 1] = o end
  end
  return out
end

-- the options of a picture behind those of all pictures
function W.options(w, given) return W.unfold(w, given, W.unfold(w, w.options)) end

-- legs:  left|up, right|down, up*2, up!, up_2, out>, up[red]  : alternatives (poses), how many, which, look
local function read_port(o)
  local p, s = { alt = {}, style = o.style }, o.key
  local body, mark = s:match('^(.-)%s*([<>])$')
  if body then s, p.arrow = body, mark end
  local side, count, which = S.leg(s)
  s, p.count, p.which = side, count or '*', which
  for _, d in ipairs(S.split(s, '|')) do p.alt[#p.alt + 1] = S.trim(d) end
  p.name = p.alt[1]
  return p
end
-- \tntype :  .ports  the legs,  .poses  how many ways to turn it they have,  .look  its options
--   port   .name .count      its first direction, and how many legs it has:  *  is one on every line
--          .which            only these of them,  up_2 : nothing if it is about all
--          .alt              its directions in all poses
--          .arrow .style     how its legs look
function W.declare_type(w, name, legs, look)
  local t = { name = name, ports = {}, poses = 1, look = S.options(look) }
  for i, o in ipairs(S.options(legs)) do
    t.ports[i] = read_port(o)
    t.poses = math.max(t.poses, #t.ports[i].alt)
  end
  w.types[name] = t
end
-- \tndeclare : options for some names, in the languages of this scope
function W.declare_names(w, scope, names, options)
  w.names[scope] = w.names[scope] or {}
  for _, x in ipairs(S.list(names)) do w.names[scope][S.key(S.label(x))] = S.options(options) end
end

-- the last of these options that is a type
function W.type_of(w, options)
  local kind
  for _, o in ipairs(options) do
    if not o.value and not o.style and w.types[o.key] then kind = o.key end
  end
  return kind
end
-- the value that a type has for a word, or nothing
function W.value_of(w, kind, word)
  for _, o in ipairs(w.types[kind] and w.types[kind].look or {}) do
    if o.key == word then return o.value or true end
  end
end

-- ---------------------------------------------------------------- transposes
local ACROSS = S.set 'left right in out'
-- Has a tensor of this type, with these options, only an input and an output, one opposite to the other?  In
-- one of its poses then all its legs are on opposite sides.
local function has_two_ends(w, kind, options)
  local function agree(sides)
    local seen = {}
    for _, side in ipairs(sides) do
      if not Space.OPPOSITE[side] then return false end
      seen[ACROSS[side] and 'across' or 'along'] = true
    end
    return not (seen.across and seen.along)
  end
  local asked, type = {}, w.types[kind]
  for _, o in ipairs(options) do
    local side = S.leg(o.key)
    if DIR[side] or Space.OPPOSITE[side] then asked[#asked + 1] = side end
  end
  for pose = 1, type and type.poses or 1 do
    local sides = { table.unpack(asked) }
    for _, p in ipairs(type and type.ports or {}) do sides[#sides + 1] = p.alt[pose] or p.alt[1] end
    if agree(sides) then return true end
  end
  return false
end

-- The options of the transpose: what was said about a leg holds for the opposite one, and a type of maps in
-- one direction becomes the one that it calls its  transpose .
local function transposed(w, kind, options)
  if not has_two_ends(w, kind, options) then return options end
  local out = {}
  for i, o in ipairs(options) do
    local word, rest = o.key:match '^(%a+)(.*)$'
    local key = Space.OPPOSITE[word] and Space.OPPOSITE[word] .. rest
      or o.key == kind and W.value_of(w, kind, 'transpose') or o.key
    out[i] = { key = key, value = o.value, style = o.style, text = o.text }
  end
  return out
end

-- What is declared for a tensor with this name in the languages of a scope, or nothing.  A  V^\dagger  or
-- V^T  without a declaration of its own is the transpose of  V .
--   usual    the type of a tensor whose name has none
function W.named(w, scope, text, usual)
  local own, turned = S.named(w.names[scope], text)
  return own and turned and transposed(w, W.type_of(w, own) or usual, own) or own
end

-- What the compiler knows about a shape: the size of its box and its outline, which is a
-- rectangle with round corners, an ellipse or a polygon.  Wires end on the outline.
function W.declare_shape(w, name, opt, code)
  local s = { class = 'label' }
  for _, o in ipairs(S.options(opt or '')) do
    if o.key == 'dot' then s.class, s.outline, s.solid = 'dot', 'round', true
    elseif o.key == 'solid' or o.key == 'lying' or o.key == 'axis' or o.key == 'text' then s[o.key] = true
    elseif o.key:match('^[%d.*]+x[%d.*]+$') then s.class = o.key
    elseif o.key == 'round' or o.key == 'ellipse' then s.outline = o.key
    else S.fail('a shape has no option  %s', o.key) end
  end
  if code and code:match('^%s*%(') then s.points = S.list(code) end
  w.shapes[name] = s
end
-- ---------------------------------------------------------------- options
-- One reading of options for tensors, wires, strings and remarks, at every level:
--   a type, a shape or a colour of the theme           mpo, round, red
--   a word of the list below, or a direction, with a value    wide=2, right=i
--   a part with a style                                bond[red], label[scale=.8]=below
--   everything else is an option of TikZ               dashed, opacity=.5
local PART = S.set 'tensor label note wire bond physical string remark'
local LOOK, NUMBER = {}, S.set 'wide tall'
local TONE = S.set 'hollow pale strong full'       -- how much colour is in a thing
local SHORT = S.set 'mid trace above below inside'
W.PART, W.LOOK, W.NUMBER, W.SHORT, W.TONE = PART, LOOK, NUMBER, SHORT, TONE
-- A module adds words of its own, which are found in  look : words that may stand alone, words with a
-- text and words with a number.
function W.word(...) for _, k in ipairs { ... } do LOOK[k] = 'word' end end
function W.text(...) for _, k in ipairs { ... } do LOOK[k] = 'text' end end
function W.quantity(...) for _, k in ipairs { ... } do LOOK[k] = 'number' end end
W.word('auto', 'fan', 'lying', 'transpose', 'reach', 'passes', 'hidden', 'bare', 'clear')
W.text('tint', 'shape', 'label', 'note', 'badge', 'name', 'coarse', 'remark', 'legs', 'mark')
W.quantity('size', 'rotate', 'pad', 'extend', 'pose')
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
-- a colour, or a number that chooses one:  tint=mod(x-y,3) ;  red!50  is mixed with white
function W.colour(t)
  if not t then return nil end
  if t:find '!%d+$' then return t .. '!white' end
  if not t:find '^%-?%d' and not t:find '%(' then return t end
  return COLOURS[math.floor(Number.value(t)) % #COLOURS + 1]
end

-- one style of several, from the general to the particular; nothing if all are empty
function W.chain(...)
  local out = {}
  for i = 1, select('#', ...) do
    local x = select(i, ...)
    if x and x ~= '' then out[#out + 1] = x end
  end
  return out[1] and table.concat(out, ',')
end
local chain = W.chain

-- .words of what the options are for: those that only it knows;  .untyped : it is a wire
local function unknown(w, n, o)
  if o.value and (w.types[o.key] or w.shapes[o.key]) then
    S.fail('%s  says what a thing is and has no value:  %s', o.key, o.text)
  elseif o.style then S.unknown('part', o.key, PART, LOOK, DIR, DIAGONAL) end
  S.unknown('option', o.key, n.untyped and {} or w.types, w.shapes, w.colours, PART, LOOK, NUMBER,
    SHORT, TONE, DIR, DIAGONAL, n.words or {})
end

-- the value of a word of some kind
local function value(kind, k, v)
  if kind == 'number' then return tonumber(v or '') or S.fail('%s=%s is not a number', k, v or '') end
  return v or kind == 'text' and S.fail('%s  needs a value:  %s=...', k, k) or true
end

-- Give the options to a thing:  .look[word]  .sty[part]  .asked  the legs that it names, and its numbers.
-- own : the options stand at the thing itself, not in its type, so a leg with a style is asked for.
function W.apply(w, n, list, own)
  for _, o in ipairs(list) do
    local k, v = n.time and n.time:word(o.key) or o.key, o.value
    local word = k:match('^(%a+)')
    local way = Space.is_direction(word or k)
    local mine = n.words and n.words[k]            -- a word only things of this kind know
    if o.style and not (way or PART[k] or LOOK[k]) then unknown(w, n, o) end
    local inside, style, side, count, which = false, o.style, S.leg(k)
    --  in[inside]=x  is a name in the tensor
    if way and style then inside, style = S.take(style, 'inside') end
    if style then
      local whose = way and not which and side or k     -- up*2[red]  is a look of all legs there
      n.sty[whose] = chain(n.sty[whose], style)
    end
    if way and (own or count or not o.style) then
      n.asked[#n.asked + 1] = { dir = k, value = v, inside = inside, style = style }
    elseif way then -- the style of a leg the tensor may have, kept in n.sty
    elseif mine then n.look[k] = value(mine, k, v)
    elseif NUMBER[k] then n[k] = value('number', k, v)
    elseif k == 'mid' then n.tall = 2; n.centred = true
    elseif k == 'trace' then n.trace = true
    elseif not v and SHORT[k] then n.look.label = k       -- short for label=above
    elseif not v and TONE[k] and not n.untyped then n.look.tone = k
    elseif not v and w.types[k] and not n.untyped then -- read before
    elseif LOOK[k] then if v or not o.style then n.look[k] = value(LOOK[k], k, v) end
    elseif PART[k] then if v then n.sty[k] = chain(n.sty[k], v) end
    elseif not v and w.shapes[k] then n.look.shape = k
    elseif not v and (w.colours[k] or k:find('!')) then n.look.tint = k
    elseif not w.is_tikz(k) then unknown(w, n, o)
    else n.sty.tensor = chain(n.sty.tensor, k .. (v and '={' .. v .. '}' or '')) end
  end
end

return W
