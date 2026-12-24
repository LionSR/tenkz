-- tenkz2, drawing: a network with its layout becomes strokes.  The places of tensors are decided
-- in layout, wires are drawn by strand and remarks by notes; here are the tensors.
--
-- In a solid picture every wire and tensor has a depth of its own, far things first.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local L = require_tenkz 'layout'
local Pen = require_tenkz 'pen'
local Strand = require_tenkz 'strand'
local Notes = require_tenkz 'notes'
local M = require_tenkz 'measure'
local Theme = require_tenkz 'theme'
local D = {}
local abs = math.abs
local num, pt, unit, chain = G.num, G.pt, G.unit, Pen.chain
local SIDE = Pen.SIDE

-- ---------------------------------------------------------------- depth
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

local function tensor_depth(pen, n)
  return pen.rank and pen.rank[n] or n.floating and Pen.NODE + .5 or Pen.NODE
end

-- ---------------------------------------------------------------- tensors
-- paint: what is there gets another style
local function paint(pen)
  for _, mark in ipairs(pen.net.remarks) do if mark.look.remark == 'paint' then
    local seen, style = {}, chain(Pen.colour(mark.look.tint), mark.sty.wire, mark.sty.tensor)
    for _, n in ipairs(pen.net.nodes) do
      for _, l in ipairs(n.legs) do if mark.wires[l] then Strand.style(l, style, seen) end end
      if mark.tensors[n] then
        n.look.tint, n.tinted = mark.look.tint or n.look.tint, n.tinted or mark.look.tint ~= nil
        n.sty.tensor = chain(n.sty.tensor, mark.sty.tensor)
      end
    end
  end end
end

local function fill_of(pen, n)
  local dot, tint = n.class == 'dot', Pen.colour(n.look.tint) or n.bend and 'orange' or 'gray'
  if dot then                                  -- black, or the full colour that was asked for
    return n.tinted and tint ~= 'none' and 'fill=' .. tint .. ',draw=' .. tint or ''
  end
  local fill = Pen.fill(n.look, tint, n.tinted and pen.st.asked or pen.st.colour)
  return chain(fill, Pen.outline(n.look))
end

-- Each of these draws a shape at some depth and returns the place of its text.
-- a union of boxes: the text stands in the largest of them
local function union(pen, n, depth, style)
  local V, best, area = pen.frame.V, n, 0
  for _, b in ipairs(n.boxes or {}) do
    local k = (b.hi[1] - b.lo[1] + 1) * (b.hi[V] - b.lo[V] + 1)
    if k > area then best, area = b, k end
  end
  local p = pen.frame:point(Space.middle(best))
  pen:stroke(depth, 'tnoutline', style, n.contour)
  return p[1], p[2]
end

local function polygon(pen, n, depth, style)
  local c, t = {}, n.turn or { 1, 0, 0, 1 }
  for i, q in ipairs(n.points) do
    c[i] = { n.x + t[1] * q[1] + t[3] * q[2], n.y + t[2] * q[1] + t[4] * q[2] }
  end
  pen:stroke(depth, 'tnoutline', style, G.polyline(c) .. '--cycle')
  return n.x + n.tx, n.y + n.ty
end

local function shape(pen, n, depth, style)
  local turn = 'rotate=' .. num((n.angle or 0) + (tonumber(n.look.rotate) or 0))
  local lean = (n.look.lying or n.def.lying) and pen.frame.E[pen.frame.V]
  if lean then turn = 'cm={1,0,' .. num(lean[1]) .. ',' .. num(lean[2]) .. ',(0,0)}' end
  pen:stroke(depth, 'tnshapeat', style, n.shape, n.x, n.y, n.w, n.h, turn)
  return n.x, n.y
end

-- the side on which the label has the shortest way to a free place, the first of them, and that way
local AROUND = { 'below', 'above', 'upright', 'upleft', 'downright', 'downleft', 'right', 'left' }
local function empty_side(pen, n)
  local best, least
  for _, name in ipairs(AROUND) do
    local side = SIDE[name]
    local way = pen:clearance(Pen.edge(n, side), side, n.text, 'T', n)
    if way == 0 then return side, 0 end
    if not least or way < least then best, least = side, way end
  end
  return best, least
end

local function label_beside(pen, n, style)
  local side, way = nil, 0
  if n.beside == 'auto' then side, way = empty_side(pen, n) else side = Pen.side(n.beside) end
  local how = { size = 'T', style = style, off = M.text.label + way }
  pen:text(Pen.edge(n, side), side, n.text, how)
end

-- The label stands in the middle of its tensor; between names of legs it moves aside, and if a wire passes
-- there it stands between the first two rows.
local function place_of_label(pen, n, x, y)
  local V = pen.frame.V
  for _, v in ipairs(n.passed or {}) do if v == Space.middle(n)[V] then
    local p = Space.middle(n)
    p[V] = n.hi[V] - .5
    y = pen.frame:point(p)[2]
  end end
  return x + (n.shift or 0), y
end

local function names_of_legs(pen, n, style)
  for _, l in ipairs(n.legs) do if l.inner then
    pen:text(l.p, { -l.d[1], -l.d[2] }, l.inner, { style = chain('text=label', style) })
  end end
end

local function tensor(pen, n)
  local style = chain(fill_of(pen, n), pen.st.sty.tensor, n.sty.tensor)
  local depth, label = tensor_depth(pen, n), chain(pen.st.sty.label, n.sty.label)
  -- a label stands on its tensor, or on the paper like a note, or has itself the colour of the tensor
  if n.def.text and n.tinted then label = chain('text=' .. Pen.colour(n.look.tint), label)
  elseif n.def.text or n.beside or n.look.tone == 'hollow' then label = chain('text=note', label) end
  local x, y = (n.outline and union or n.points and polygon or shape)(pen, n, depth, style)
  if n.beside then label_beside(pen, n, label)
  elseif n.class == 'label' then
    x, y = place_of_label(pen, n, x, y)
    pen:stroke(depth, 'tnlabel', label, x, y - n.rise, S.tex(n.text))
    names_of_legs(pen, n, n.sty.label)
  end
end

local function tensors(pen)
  for _, n in ipairs(pen.net.nodes) do
    if n.dots then
      local drop = n.text == '\\vdots' and M.cell.vdrop or M.cell.drop
      pen:stroke(Pen.NODE, 'tnlabel', 'text=note', n.x, n.y - drop, n.text)
    elseif n.kind ~= 'wire' and not n.look.hidden then tensor(pen, n) end
  end
end

-- ---------------------------------------------------------------- coordinates for TikZ
-- draw={...} is TikZ code on top; it may use the names of tensors, or  1-2  for a site
local function own_code(pen)
  local code = pen.net.opt.draw
  if type(code) ~= 'string' then return end
  local c = {}
  local function mark(name, p) c[#c + 1] = '\\coordinate(' .. name .. ')at' .. pt(p) .. ';' end
  for _, n in ipairs(pen.net.nodes) do
    local name = n.look.name or not n.floating and num(n.lo[1]) .. '-' .. num(n.hi[pen.net.V])
    if name then
      mark(name, { n.x, n.y })
      for _, l in ipairs(n.legs) do if l.word then mark(name .. ' ' .. l.word, l.e or l.p) end end
    end
  end
  pen:put(Pen.FRONT, table.concat(c) .. code)
end

function D.draw(net, sizes)
  L.layout(net, sizes)
  local pen = Pen.new(net, sizes)
  pen.rank = net.frame.solid and rank_nodes(net)
  Strand.style_all(net)
  paint(pen)
  Strand.draw(pen)
  tensors(pen)
  Notes.write(pen)
  own_code(pen)
  local st, colours = net.st, net.opt.theme and D.palette(net.world, net.opt.theme) or ''
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.rounding) .. '}{' .. num(net.axis)
    .. '}{' .. colours .. '}' .. pen:code() .. '\\end{tnpicture}'
end

-- the colours of a theme, as TeX code
function D.palette(world, name)
  local out = {}
  for i, c in ipairs(Theme.palette(world, name)) do
    out[i] = ('\\definecolor{%s}{HTML}{%s}'):format(c[1], c[2])
  end
  return table.concat(out)
end

return D
