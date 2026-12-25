-- tenkz2, pen: the strokes of one picture.
--
-- A stroke is a command of tenkz2.sty with a depth; strokes are written from the back to the
-- front, equal depths in the order of drawing.  The pen also knows the room that tensors,
-- wires and texts take on paper, so a text can look for a free place.
local S = require_tenkz 'syntax'
local G = require_tenkz 'geometry'
local W = require_tenkz 'world'
local M = require_tenkz 'measure'
local Space = require_tenkz 'space'
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local num, pt, chain = G.num, G.pt, W.chain

local Pen = { BACK = -1e6, WIRE = 0, STRING = 1, NODE = 2, OVER = 1e5, FRONT = 1e6 }
Pen.__index = Pen

-- where a text stands, seen from the thing it belongs to
Pen.SIDE = {
  above = { 0, 1 }, below = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 }, inside = { 0, 0 },
  upright = { .72, .72 }, upleft = { -.72, .72 }, downright = { .72, -.72 }, downleft = { -.72, -.72 },
}
local TIKZ = { ['above right'] = 'upright', ['above left'] = 'upleft',
  ['below right'] = 'downright', ['below left'] = 'downleft' }
-- the direction of a side,  above , or  above right  as TikZ says it
function Pen.side(name)
  return Pen.SIDE[TIKZ[name] or name]
    or S.unknown('side', name, Pen.SIDE, TIKZ)
end

-- The side of a text beside a line of direction d: above, or to the right of an upright one.  A
-- word, as in  label=below , chooses between the two sides of the line, or  inside , on it.
function Pen.beside(d, word)
  local wish = word and Pen.side(word)
  if word == 'inside' then return wish end
  local side = { d[1] * d[2] > 0 and -abs(d[2]) or abs(d[2]), abs(d[1]) }
  if abs(d[2]) < .05 then side = Pen.SIDE.above elseif abs(d[1]) < .05 then side = Pen.SIDE.right end
  if wish and wish[1] * side[1] + wish[2] * side[2] < -.05 then return { -side[1], -side[2] } end
  return side
end

-- a tensor that is only a dot, to which wires give its legs
function Pen.is_point(n) return n.class == 'dot' and #n.type.ports == 0 end

-- where the label of a small tensor starts on one of its sides
function Pen.edge(n, side)
  local function sign(x) return x > .3 and 1 or x < -.3 and -1 or 0 end
  local k = sign(side[1]) ~= 0 and sign(side[2]) ~= 0 and .7 or 1
  return { n.x + k * sign(side[1]) * n.w / 2, n.y + k * sign(side[2]) * n.h / 2 }
end

-- ---------------------------------------------------------------- depth
-- In a solid picture every tensor has a depth of its own, far things first.
local function farther(a, b)
  for _, axis in ipairs { 2, 3, 1 } do
    local d = a.lo[axis] - b.lo[axis]
    if axis == 2 then d = -d end                   -- the back comes first, then the bottom
    if abs(d) > 1e-6 then return d < 0 end
  end
  return false
end

local function rank_nodes(net)
  local list = { table.unpack(net.nodes) }
  table.sort(list, farther)
  local rank = {}
  for i, n in ipairs(list) do rank[n] = i end
  return rank
end

-- a pen for the network of a frame, whose layout is done
function Pen.new(frame)
  local net = frame.net
  local pen = { net = net, frame = frame, st = net.st, sizes = frame.sizes, strokes = {} }
  pen.texts, pen.names, pen.grounds = {}, {}, {}
  pen.rank = frame.solid and rank_nodes(net)
  return setmetatable(pen, Pen)
end

-- the depth of a tensor
function Pen:depth_of(n)
  return self.rank and self.rank[n] or n.floating and Pen.NODE + .5 or Pen.NODE
end

-- the depth of a wire: in a solid picture just behind the farther one of its tensors
function Pen:depth_between(n, m)
  return self.rank and min(self.rank[n], self.rank[m]) - .5 or Pen.WIRE
end

-- ---------------------------------------------------------------- strokes

-- some code of TikZ at a depth, in front of what is there already
function Pen:put(depth, code)
  self.strokes[#self.strokes + 1] = { depth, #self.strokes, code }
end

-- all of it, from the back to the front
function Pen:code()
  table.sort(self.strokes, function(a, b)
    if a[1] ~= b[1] then return a[1] < b[1] end
    return a[2] < b[2]
  end)
  local out = {}
  for i, s in ipairs(self.strokes) do out[i] = s[3] end
  return table.concat(out, '%\n')
end

-- \command[style]{argument}{argument}... ; numbers are written with three digits
function Pen:stroke(depth, command, style, ...)
  local arguments = { ... }
  for i, x in ipairs(arguments) do arguments[i] = type(x) == 'number' and num(x) or x end
  self:put(depth, '\\' .. command .. '[' .. (style or '') .. ']{' .. table.concat(arguments, '}{') .. '}')
end

-- The fill of a thing with some percent of a colour.  Its tone is  hollow , only the outline;  pale ,
-- as it is without a word;  strong , twice as much;  full .  One that is  bare  has no outline, and one
-- sees through one that is  clear .
function Pen.fill(look, tint, percent)
  if look.tone == 'hollow' or tint == 'none' then return 'fill=none' end
  if look.tone == 'strong' then percent = min(100, 2 * percent) end
  if look.tone == 'full' then percent = max(percent, M.full) end
  return 'fill=' .. tint .. '!' .. num(percent) .. '!paper'
end
-- the style of its outline
function Pen.outline(look, colour)
  local line = look.bare and 'draw=none' or colour and 'draw=' .. colour
  return chain(line, look.clear and 'opacity=' .. M.clear)
end

-- ---------------------------------------------------------------- wires
-- A thin line with a colour looks black from afar unless it is wider than the others.
local PLAIN = S.set 'ink gray label note paper'
local function hue_of(pen, style)
  local hue
  for _, o in ipairs(S.options(style or '')) do
    if pen.net.world.colours[o.key] and not o.value then hue = not PLAIN[o.key] end
  end
  return hue and chain('tnhue', style) or style
end

-- a line without a width
function Pen:wire(depth, path, style)
  self:stroke(depth, 'tnwire', hue_of(self, style), path:tikz())
end

-- a line of a remark, in front of everything
function Pen:line(style, path)
  self:stroke(Pen.FRONT, 'tnline', style, path)
end

-- mark is > or < (along d or against it) or / (a stroke)
function Pen:arrow(depth, p, d, mark, style)
  if mark == '/' then return self:stroke(depth, 'tnslash', style, p[1], p[2]) end
  local angle = math.deg(math.atan(d[2], d[1])) + (mark == '<' and 180 or 0)
  self:stroke(depth, 'tnarrow', style, p[1], p[2], angle)
end

-- ---------------------------------------------------------------- texts
local NOTHING = { w = .5, h = .5, d = 0 }
-- the size of a text on paper,  { w =, h =, d = } , that TeX has measured
function Pen:size(body, style) return self.sizes[(style or 'S') .. body] or NOTHING end

-- The place of a text of size m at the point p, moved by `off' further to the side d:
-- the reference point, its anchor, and the rectangle the text takes.
local function anchor_at(p, d, m, off)
  local x, y, rise, t = p[1], p[2], (m.h - m.d) / 2, M.text
  if d[1] == 0 and d[2] == 0 then y = y - rise
  elseif abs(d[1]) < .01 then
    y = d[2] > 0 and y + t.above + m.d + off or y - t.below - max(m.h, t.high) - off
  elseif abs(d[2]) < .01 then
    x, y = x + d[1] * (t.beside + off), y - rise
    local x1 = d[1] > 0 and x or x - m.w
    return x, y, d[1] > 0 and 'base west' or 'base east', { x1, y - m.d, x1 + m.w, y + m.h }
  else
    x = x + d[1] * (m.w / 2 + t.corner[1] + off)
    y = y + d[2] * ((m.h + m.d) / 2 + t.corner[2] + off) - rise
  end
  return x, y, 'base', { x - m.w / 2, y - m.d, x + m.w / 2, y + m.h }
end

-- only the rectangle
function Pen.spot(p, d, m, off)
  local _, _, _, box = anchor_at(p, d, m, off)
  return box
end

-- how much further on its side d a text has to be from a sloping line than from a point
function Pen.slope(d, m)
  local a, b = abs(d[1]), abs(d[2])
  return a * (1 - a) * m.w / 2 + b * (1 - b) * (m.h + m.d) / 2
end

-- a direction close to an axis becomes the axis
function Pen.straighten(d)
  for _, e in ipairs { Pen.SIDE.above, Pen.SIDE.below, Pen.SIDE.left, Pen.SIDE.right } do
    if d[1] * e[1] + d[2] * e[2] > .99 then return e end
  end
  return d
end

-- A text above or below may hang over the sides of the picture by 1em, so that it does not
-- push the rest of the formula away.
local function hang(pen, box)
  local x1, x2 = box[1] + 1, box[3] - 1
  if x1 > x2 then x1 = (x1 + x2) / 2; x2 = x1 end
  pen:put(Pen.FRONT, '\\path' .. pt { x1, box[2] } .. pt { x2, box[4] } .. ';')
end

-- how.size  S small or T text size;  how.off  extra distance;  how.style  TikZ options;
-- how.room  the size to place it by, when it is not its own;  how.hang  see above
function Pen:text(p, d, body, how)
  if not body or body == '' then return end
  how = how or {}
  local size = how.size or 'S'
  local x, y, anchor, box = anchor_at(p, d, how.room or self:size(body, size), how.off or 0)
  self.texts[#self.texts + 1] = box
  if how.hang then hang(self, box) end
  local style = chain('anchor=' .. anchor, how.hang and 'overlay', self.st.sty.note, how.style)
  local set = size == 'T' and '\\textstyle ' or '\\scriptstyle '
  self:stroke(Pen.FRONT, 'tntext', style, x, y, set .. S.tex(body))
  return box
end

-- The name of a tensor, in the middle of it:  rise  is how far its middle is above the line of the text.
function Pen:name(depth, style, x, y, rise, body)
  local m = self:size(body, 'T')
  self.names[#self.names + 1] = { x - m.w / 2, y - rise - m.d, x + m.w / 2, y - rise + m.h }
  self:stroke(depth, 'tnlabel', style, x, y - rise, S.tex(body))
end

-- ---------------------------------------------------------------- room
-- a path takes the room of the rectangle around it
function Pen:take(path)
  local b = { math.huge, math.huge, -math.huge, -math.huge }
  for _, s in ipairs(path:segments()) do for _, p in ipairs { s[1], s[2] } do
    b = { min(b[1], p[1]), min(b[2], p[2]), max(b[3], p[1]), max(b[4], p[2]) }
  end end
  self.texts[#self.texts + 1] = b
end

-- a ground takes no room, a text may stand on it, but it belongs to the picture
function Pen:cover(box) self.grounds[#self.grounds + 1] = box end

-- the wires as straight segments, with the legs they belong to
function Pen:lines()
  if self.segments then return self.segments end
  self.segments = {}
  local seen = {}
  for _, n in ipairs(self.net.nodes) do for _, l in ipairs(n.legs) do
    if l.curve and not seen[l.curve] then
      seen[l.curve] = true
      for _, s in ipairs(l.curve:segments()) do
        s.leg = l
        self.segments[#self.segments + 1] = s
      end
    end
  end end
  return self.segments
end

-- the rectangle around a tensor:  { left, below, right, above }
function Pen.box(n) return { n.x - n.w / 2, n.y - n.h / 2, n.x + n.w / 2, n.y + n.h / 2 } end

-- the rectangle around a range of sites and the tensors that stand in it
function Pen:around(range)
  local p, q = self.frame:point(range.lo), self.frame:point(range.hi)
  local b = { min(p[1], q[1]), min(p[2], q[2]), max(p[1], q[1]), max(p[2], q[2]) }
  for _, n in ipairs(self.net.nodes) do if Space.covers(range, n.lo) and Space.covers(range, n.hi) then
    local c = self.box(n)
    b = { min(b[1], c[1]), min(b[2], c[2]), max(b[3], c[3]), max(b[4], c[4]) }
  end end
  return b
end

-- does a rectangle meet nothing?  The tensor or the line  own , to which it belongs, does not count.
function Pen:is_free(box, air, own)
  for _, t in ipairs(self.texts) do if G.overlap(box, t, air) then return false end end
  for _, n in ipairs(self.net.nodes) do
    if n.w > 0 and n ~= own and G.overlap(box, self.box(n), air) then return false end
  end
  local x1, y1, x2, y2 = box[1] - air, box[2] - air, box[3] + air, box[4] + air
  for _, c in ipairs(self:lines()) do
    local mine = own and c.leg.way and c.leg.way.line == own
    if not mine and G.segment_meets(c[1], c[2], x1, y1, x2, y2) then return false end
  end
  return true
end

-- the least t, from `start', at which all rectangles of  boxes(t)  are free
function Pen:slide(boxes, start, air, own)
  for step = 0, 400 do
    local t, free = start + step * .1, true
    for _, box in ipairs((boxes(t))) do free = free and self:is_free(box, air, own) end
    if free then return t end
  end
  return start
end

-- how much further a text at p, which belongs to the tensor  own  if there is one, must move to the
-- side d until it meets nothing
function Pen:clearance(p, d, body, size, own)
  if d[1] == 0 and d[2] == 0 then return 0 end
  local m = self:size(body, size)
  return self:slide(function(t) return { Pen.spot(p, d, m, t) } end, 0, .08, own)
end

-- the rectangle around tensors, wires, texts and grounds
function Pen:extent()
  local b = { math.huge, math.huge, -math.huge, -math.huge }
  local function add(x1, y1, x2, y2)
    b = { min(b[1], x1, x2), min(b[2], y1, y2), max(b[3], x1, x2), max(b[4], y1, y2) }
  end
  for _, n in ipairs(self.net.nodes) do add(table.unpack(self.box(n))) end
  for _, c in ipairs(self:lines()) do add(c[1][1], c[1][2], c[2][1], c[2][2]) end
  for _, t in ipairs(self.texts) do add(table.unpack(t)) end
  for _, t in ipairs(self.grounds) do add(table.unpack(t)) end
  return b[1] <= b[3] and b or { 0, 0, 0, 0 }
end

return Pen
