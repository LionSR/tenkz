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
  local percent = n.tinted and pen.st.strong or pen.st.colour
  return tint == 'none' and 'fill=none' or 'fill=' .. tint .. '!' .. num(percent) .. '!paper'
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

-- the first side of a small tensor that none of its legs takes
local AROUND = { 'below', 'above', 'upright', 'upleft', 'downright', 'downleft', 'right', 'left' }
local function empty_side(n)
  local taken = {}
  for _, l in ipairs(n.legs) do if not l.hidden then
    local e = l.d
    if e[1] == 0 and e[2] == 0 then
      local q = l.to and { l.to.node.x or 0, l.to.node.y or 0 } or l.e or { n.x, n.y }
      e = unit { q[1] - n.x, q[2] - n.y }
    end
    taken[#taken + 1] = e
  end end
  for _, side in ipairs(AROUND) do
    local free, v = true, unit(SIDE[side])
    for _, e in ipairs(taken) do free = free and e[1] * v[1] + e[2] * v[2] <= .8 end
    if free then return side end
  end
  return 'upright'
end

local function label_beside(pen, n, style)
  local side = Pen.side(n.beside == 'auto' and empty_side(n) or n.beside)
  local function sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end
  local k = side[1] ~= 0 and side[2] ~= 0 and .7 or 1
  local p = { n.x + k * sign(side[1]) * n.w / 2, n.y + k * sign(side[2]) * n.h / 2 }
  pen:text(p, side, n.text, { size = 'T', style = chain('text=label', style), off = M.text.label })
end

local function tensor(pen, n)
  local style = chain(fill_of(pen, n), pen.st.sty.tensor, n.sty.tensor)
  local depth, label = tensor_depth(pen, n), chain(pen.st.sty.label, n.sty.label)
  if n.def.text and n.tinted then label = chain('text=' .. Pen.colour(n.look.tint), label) end
  local x, y = (n.outline and union or n.points and polygon or shape)(pen, n, depth, style)
  if n.beside then label_beside(pen, n, label)
  elseif n.class == 'label' then
    pen:stroke(depth, 'tnlabel', label, x, y - n.rise, S.tex(n.text))
  end
end

local function tensors(pen)
  for _, n in ipairs(pen.net.nodes) do
    if n.dots then
      local drop = n.text == '\\vdots' and M.cell.vdrop or M.cell.drop
      pen:stroke(Pen.NODE, 'tnlabel', '', n.x, n.y - drop, n.text)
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

-- the colours of a theme, as TeX code; a theme may begin with another one
function D.palette(world, name)
  local out, value, order = {}, {}, {}
  local function read(theme)
    for _, o in ipairs(world.themes[theme]) do
      if o.key == 'theme' then read(o.value)
      elseif o.key == 'palette' then
        for _, c in ipairs(S.options(o.value)) do
          if not value[c.key] then order[#order + 1] = c.key end
          value[c.key] = c.value
        end
      end
    end
  end
  read(name)
  for i, k in ipairs(order) do out[i] = '\\definecolor{' .. k .. '}{HTML}{' .. value[k] .. '}' end
  return table.concat(out)
end

return D
