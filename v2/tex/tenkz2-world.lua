-- tenkz2, the world: what a document has declared, and the one rule for options.
-- Types, names, shapes, layouts and themes are data; nothing here knows what they mean.
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Spell = require_tenkz 'spell'
local W = {}

-- the directions of the lattice by their words
W.DIR = {
  left = { -1, 0, 0 }, right = { 1, 0, 0 }, back = { 0, 1, 0 }, front = { 0, -1, 0 },
  up = { 0, 0, 1 }, down = { 0, 0, -1 },
}
-- the same between two axes of the paper
W.DIAGONAL = { upleft = { -1, 1 }, upright = { 1, 1 }, downleft = { -1, -1 }, downright = { 1, -1 } }
local DIR, DIAGONAL = W.DIR, W.DIAGONAL

-- ---------------------------------------------------------------- declarations
-- A world holds everything a document declares; layouts may have names of their own.
--   .types .shapes .themes .colours   by their names
--   .names[scope][label]     the options of a tensor with this label, in a layout or everywhere
--   .layouts .options        the options that a layout stands for; those of all pictures
--   .words .variables        what \tndefine and \tnvar declare
--   .languages[command]      the name of the language in which the body of a command is written
--   .is_tikz(key)   does TikZ know this option?  Set where TikZ is at hand.
--   .sheet(name) .sheets()   reads the file of a theme; the names of the files there are.  See  theme .
--   .elsewhere(type)         is this a type of a module that is not loaded?
function W.new()
  return { types = {}, names = { [''] = {} }, shapes = {}, layouts = {}, themes = {}, colours = {},
    variables = {}, options = {}, words = {}, languages = {}, is_tikz = function() return true end }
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

-- legs:  left|up, right|down, up*2, up!, out>, up[red]  -- alternatives (poses), multiplicity and look
local function read_port(o)
  local p, s = { alt = {}, count = '*', style = o.style }, o.key
  local body, mark = s:match('^(.-)%s*([<>])$')
  if body then s, p.arrow = body, mark end
  local a, n = s:match('^(.-)%s*%*%s*(%d+)$')
  if a then s, p.count = a, tonumber(n) end
  if s:sub(-1) == '!' then s, p.count = S.trim(s:sub(1, -2)), 1 end
  for _, d in ipairs(S.split(s, '|')) do p.alt[#p.alt + 1] = S.trim(d) end
  p.name = p.alt[1]
  return p
end
-- \tntype :  .ports  the legs,  .poses  how many ways to turn it they have,  .look  its options
--   port   .name .count      its first direction, and how many legs it has:  *  is one on every line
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
-- A module adds words of its own, which are found in  look .
function W.word(...) for _, k in ipairs { ... } do LOOK[k] = 'text' end end
-- the same for words whose value is a number
function W.quantity(...) for _, k in ipairs { ... } do LOOK[k] = 'number' end end
W.word('tint', 'shape', 'label', 'note', 'badge', 'name', 'auto', 'fan', 'coarse', 'lying', 'remark')
W.word('reach', 'passes', 'hidden', 'bare', 'clear', 'legs')
W.quantity('size', 'rotate', 'pad', 'extend', 'pose')
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
-- a colour, or a number that chooses one:  tint=mod(x-y,3) ;  red!50  is mixed with white
function W.colour(t)
  if not t then return nil end
  if t:find '!%d+$' then return t .. '!white' end
  if not t:find '^%-?%d' and not t:find '%(' then return t end
  return COLOURS[math.floor(Number.value(t)) % #COLOURS + 1]
end

local function chain(a, b) return a and a ~= '' and (b and b ~= '' and a .. ',' .. b or a) or b end
W.chain = chain                                    -- see above
-- .words of what the options are for: those that only it knows;  .untyped : it is a wire
local function unknown(w, n, o)
  if o.value and (w.types[o.key] or w.shapes[o.key]) then
    S.fail('%s  says what a thing is and has no value:  %s', o.key, o.text)
  elseif o.style then Spell.fail('part', o.key, PART, LOOK, DIR, DIAGONAL) end
  Spell.fail('option', o.key, n.untyped and {} or w.types, w.shapes, w.colours, PART, LOOK, NUMBER,
    SHORT, TONE, DIR, DIAGONAL, n.words or {})
end

local function number(k, v) return tonumber(v or '') or S.fail('%s=%s is not a number', k, v or '') end

-- Give the options to a thing:  .look[word]  .sty[part]  .asked  the legs that it names, and its numbers.
-- own : the options stand at the thing itself, not in its type, so a leg with a style is asked for.
function W.apply(w, n, list, own)
  for _, o in ipairs(list) do
    local k, v = n.time and n.time:word(o.key) or o.key, o.value
    local word = k:match('^(%a+)')
    local way = DIR[word] or DIAGONAL[word] or k:sub(1, 1) == '('
    local mine = n.words and n.words[k]            -- a word only things of this kind know
    if o.style and not (way or PART[k] or LOOK[k]) then unknown(w, n, o) end
    local inside, style = false, o.style
    --  in[inside]=x  is a name in the tensor
    if way and style then inside, style = S.take(style, 'inside') end
    if style then n.sty[k] = chain(n.sty[k], style) end
    if way and (own or not o.style) then
      n.asked[#n.asked + 1] = { dir = k, value = v, inside = inside, style = style }
    elseif way then -- the style of a leg the tensor may have, kept in n.sty
    elseif mine then n.look[k] = v or true
    elseif NUMBER[k] then n[k] = number(k, v)
    elseif k == 'mid' then n.tall = 2; n.centred = true
    elseif k == 'trace' then n.trace = true
    elseif not v and SHORT[k] then n.look.label = k       -- short for label=above
    elseif not v and TONE[k] and not n.untyped then n.look.tone = k
    elseif LOOK[k] == 'number' then n.look[k] = number(k, v)
    elseif LOOK[k] then if v or not o.style then n.look[k] = v or true end
    elseif PART[k] then if v then n.sty[k] = chain(n.sty[k], v) end
    elseif not v and w.types[k] and not n.untyped then -- read before
    elseif not v and w.shapes[k] then n.look.shape = k
    elseif not v and (w.colours[k] or k:find('!')) then n.look.tint = k
    elseif not w.is_tikz(k) then unknown(w, n, o)
    else n.sty.tensor = chain(n.sty.tensor, k .. (v and '={' .. v .. '}' or '')) end
  end
end

return W
