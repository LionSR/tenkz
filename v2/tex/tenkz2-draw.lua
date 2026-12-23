-- tenkz2, drawing: a network with its layout becomes strokes.  Places of tensors are decided
-- in layout, remarks are written by notes; here are wires and tensors only.
--
-- In a solid picture every wire and tensor has a depth of its own, far things first.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local L = require_tenkz 'layout'
local Pen = require_tenkz 'pen'
local Notes = require_tenkz 'notes'
local D = {}
local max, min, abs, sqrt, floor = math.max, math.min, math.abs, math.sqrt, math.floor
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

local function wire_depth(pen, l)
  if l.over then return Pen.OVER end
  if pen.rank then return min(pen.rank[l.node], pen.rank[l.to and l.to.node or l.node]) - .5 end
  return l.string and Pen.STRING or Pen.WIRE
end

local function tensor_depth(pen, n)
  return pen.rank and pen.rank[n] or n.string and Pen.NODE + .5 or Pen.NODE
end

-- ---------------------------------------------------------------- styles of wires
-- the leg on the other side of a wire cell, or of a gate that a wire passes
local function opposite(l)
  local n = l.node
  if n.kind == 'wire' then
    for _, p in ipairs(n.pairs) do
      if p[1] == l then return p[2] elseif p[2] == l then return p[1] end
    end
  elseif n.look.passes then
    for _, m in ipairs(n.legs) do if m.word == 'right' then return m end end
  end
end

-- what a tensor says about its leg holds along the whole wire
local function style_wire(l, style, seen)
  while l and not seen[l] do
    seen[l] = true; l.line = chain(l.line, style)
    l = l.to
    if not l then return end
    seen[l] = true; l.line = chain(l.line, style)
    l = opposite(l)
  end
end

local UPRIGHT = { up = true, down = true, inner = true }
local function style_wires(net, sty)
  local seen = {}                                  -- a style goes over a wire once
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.word and not l.string then
      local class = not n.string and (UPRIGHT[l.word] and 'site' or 'bond')
      local s = chain(class and sty[class], n.sty.wire, class and n.sty[class], n.sty[l.word], l.sty)
      seen[s] = seen[s] or {}
      if s ~= '' then style_wire(l, s, seen[s]) end
    end
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local s = l.string and net.strings[l.string]
    if s then l.line = chain(s.look.tint, sty.string, s.sty.string, s.sty.bond) end
  end end
end

-- paint: what is there gets another style
local function paint(pen)
  for _, mark in ipairs(pen.net.marks) do if mark.look.mark == 'paint' then
    local style = chain(Pen.colour(mark.look.tint), mark.sty.wire, mark.sty.tensor)
    for _, n in ipairs(pen.net.nodes) do
      for _, l in ipairs(n.legs) do if mark.wires[l] then style_wire(l, style, {}) end end
      if mark.tensors[n] then
        n.look.tint, n.tinted = mark.look.tint or n.look.tint, n.tinted or mark.look.tint ~= nil
        n.sty.tensor = chain(n.sty.tensor, mark.sty.tensor)
      end
    end
  end end
end

-- ---------------------------------------------------------------- traces
-- a rounded loop, above the first of several rows and below the others
local function trace(pen, l)
  local frame = pen.frame
  local X, rows = frame.R[1], frame.R[frame.V]
  local row = floor(Space.place(l)[frame.V] + .5)
  local s = row == rows.last and rows.last > rows.first and 1 or -1
  local outer = row == rows.last or row == rows.first
  local y = rows.at(row) + s * ((rows.room(row) or frame.size) / 2 + (outer and .55 or .38))
  local right = X.at(X.last) + (X.room(X.last) or 0) / 2 + .75
  local left = X.at(X.first) - (X.room(X.first) or 0) / 2 - .75
  local a, b = l.p, l.to.p
  local corners = { a, { right, a[2] }, { right, y }, { left, y }, { left, b[2] }, b }
  pen:wire(Pen.WIRE - .5, Path.line(corners), chain(l.line, 'tnround'))
end

local function traces(pen)
  local net = pen.net
  if not pen.frame.flat then return end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.wrap == 1 and l.dir[1] > 0 then
      l.loop, l.to.loop, net.looped = true, true, true
      trace(pen, l)
    end
  end end
end

-- ---------------------------------------------------------------- wires between tensors
-- the part of a curve between the outlines of its two tensors
local function clip(pen, c, l, m)
  if not c then return nil end
  local corner = pen.st.corner
  c = c:leave(l.node, corner)
  return m and c:reversed():leave(m.node, corner):reversed() or c
end

local function facing_away(l, m)
  local x, y = m.p[1] - l.p[1], m.p[2] - l.p[2]
  return l.d[1] * m.d[1] + l.d[2] * m.d[2] < -.99 and l.d[1] * x + l.d[2] * y < 0
    and abs(l.d[1] * y - l.d[2] * x) < .02
end

-- the wire goes once around the tensors in between
local function around(l, m)
  local a, b, out = l.node, m.node, .32
  local upright = abs(l.d[2]) > .5
  local s = upright and { 1, 0 } or { 0, -1 }
  local off = upright and max(a.w, b.w) / 2 + .42 or max(a.h, b.h) / 2 + .42
  local function at(x, along, across)
    return { x.p[1] + x.d[1] * along + s[1] * across, x.p[2] + x.d[2] * along + s[2] * across }
  end
  return Path.line { l.p, at(l, out, 0), at(l, out, off), at(m, out, off), at(m, out, 0), m.p }
end

-- both ends turn away from the straight line by an angle
local function bent(l, m, angle)
  local u = unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
  local c, s = math.cos(math.rad(angle)), math.sin(math.rad(angle))
  return { c * u[1] - s * u[2], s * u[1] + c * u[2] }, { -c * u[1] - s * u[2], s * u[1] - c * u[2] }
end

-- a wire through the corners that were given
local function routed(pen, l, last)
  local points = { l.p }
  for _, p in ipairs(l.via) do points[#points + 1] = pen.frame:point(p) end
  points[#points + 1] = last
  return l.smooth and Path.smooth(points) or Path.line(points)
end

local function curve(pen, l, m)
  if l.via then return clip(pen, routed(pen, l, m.p), l, m) end
  local d, e = l.d, m.d
  local plain = l.fan or m.fan or l.link or (pen.frame.solid and not l.string and not l.routed)
  local bend = l.bend or m.bend and -m.bend
  if bend and bend ~= 0 then d, e = bent(l, m, bend); plain = false end
  if l.node == m.node then plain = false; e = { e[1], e[2], loop = true } end
  return clip(pen, Path.connect(l.p, d, m.p, e, plain), l, m)
end

-- the far neighbour of a periodic lattice: a stub at either end
local function stubs(pen, l, m, style)
  for _, x in ipairs { l, m } do
    local len = pen.frame.size / 2 + pen.st.leg
    local e = { x.p[1] + x.d[1] * len, x.p[2] + x.d[2] * len }
    local depth, angle = wire_depth(pen, x), math.deg(math.atan(x.d[2], x.d[1]))
    pen:wire(depth, Path.line { x.p, e }, style)
    pen:stroke(depth, 'tnstub', style, pt(e), angle)
  end
end

local function wire_texts(pen, l, m, path, style)
  local label, mark = l.label or m.label, l.arrow or m.arrow
  if not (label or mark) then return end
  local mid = { (l.p[1] + m.p[1]) / 2, (l.p[2] + m.p[2]) / 2 }
  local d = unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
  if path then mid, d = path:at(.5), path:tangent(.5) end
  if mark and path then pen:arrow(wire_depth(pen, l), mid, l.arrow and d or { -d[1], -d[2] }, mark, style) end
  local side = l.label_side and Pen.side(l.label_side) or Pen.beside(d)
  pen:text(mid, side, label, { off = mark and .06 or 0, style = l.label_style or m.label_style })
end

local function joined(pen, l, m)
  local frame = pen.frame
  local style = chain(l.line, m.line ~= l.line and m.line or nil)
  if l.wrap and not frame.map then
    stubs(pen, l, m, style)
    return wire_texts(pen, l, m, nil, style)
  end
  local detour = not l.link and not l.via and facing_away(l, m)
  local path = detour and around(l, m) or curve(pen, l, m)
  local rows = frame.R[frame.V]
  local over = l.over or frame.solid or pen.net.looped and abs(l.d[2]) > .9 and rows.last - rows.first > 1
  pen:wire(wire_depth(pen, l), path, chain(style, detour and 'rounded corners=.32em'), over)
  l.curve, m.curve = path, path
  wire_texts(pen, l, m, path, style)
end

-- the side of the label at the end of an open leg
local function side_of_end(l)
  local d = l.d
  if l.fan then d = abs(d[2]) > .5 and { 0, d[2] > 0 and 1 or -1 } or d
  elseif l.port == 'wire' then d = unit { l.e[1] - l.p[1], l.e[2] - l.p[2] } end
  return Pen.straighten(d)
end

local function open_leg(pen, l)
  local net, rows = pen.net, pen.frame.R[pen.frame.V]
  local e, upright = l.e, abs(l.d[2]) > .9
  local longer = net.looped and upright and (l.d[2] < 0 or rows.last > rows.first)
  if longer then e = { e[1], e[2] + l.d[2] * .35 } end
  local path = l.via and routed(pen, l, e)
    or Path.connect(l.p, l.d, e, { -l.d[1], -l.d[2] }, l.fan or l.port == 'wire')
  path = clip(pen, path, l)
  if path then
    local depth = wire_depth(pen, l)
    if l.begins == false then path = path:reversed() end
    pen:wire(depth, path, l.line, l.over or pen.frame.solid or net.looped and upright)
    if l.arrow then pen:arrow(depth, path:at(.5), path:tangent(.5), l.arrow, l.line) end
  end
  l.curve = path
  pen:text(e, side_of_end(l), l.label, { style = l.label_style })
end

local function wires(pen)
  local done = {}
  for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
    local m = l.to
    if m and not done[l] and not l.loop then
      done[m] = true
      if m.begins then l, m = m, l end
      joined(pen, l, m)
    elseif not m and not l.hidden and not l.tie and not n.dots and l.e then
      open_leg(pen, l)
    end
  end end
end

-- ---------------------------------------------------------------- wire cells
local function cell_wire(pen, n, i, a, b)
  local function inward(l) return { -l.d[1], -l.d[2] } end
  local apart = abs(a.p[1] - b.p[1]) + abs(a.p[2] - b.p[2]) > .01
  if n.perm then pen:wire(Pen.WIRE + .1, Path.connect(a.p, inward(a), b.p, inward(b)), a.line, true)
  elseif n.bend or n.curved then pen:wire(Pen.WIRE, Path.connect(a.p, inward(a), b.p, inward(b)), a.line)
  elseif apart then pen:wire(Pen.WIRE + (i - 1) * .1, Path.line { a.p, b.p }, a.line, i > 1)
  elseif n.crossing_wires and i == 2 then
    pen:wire(Pen.WIRE + .1, Path.line { { n.x, n.y + .32 }, { n.x, n.y - .32 } }, a.line, true)
  end
end

-- a wire bent from one row to a lower one: two quarter circles and a straight piece
local function half_turn(pen, n)
  local a, b, r = n.legs[1].p, n.legs[2].p, n.arc
  local s = n.bend == 'left' and -1 or 1
  local x, k = a[1] + s * r, r * .5523
  local upper = { a, { a[1] + s * k, a[2] }, { x, a[2] - r + k }, { x, a[2] - r } }
  local lower = { { x, b[2] + r }, { x, b[2] + r - k }, { b[1] + s * k, b[2] }, b }
  pen:wire(Pen.WIRE, Path.new { upper, { upper[4], lower[1] }, lower }, n.legs[1].line)
  n.x, n.w = x, n.lw                               -- a matrix on the wire stands at the turn
end

local function wire_cells(pen)
  for _, n in ipairs(pen.net.nodes) do
    if n.bend == 'left' or n.bend == 'right' then half_turn(pen, n)
    elseif n.kind == 'wire' and not n.dots then
      for i, p in ipairs(n.pairs) do cell_wire(pen, n, i, p[1], p[2]) end
    end
  end
end

-- ---------------------------------------------------------------- tensors
local function fill_of(pen, n)
  local dot, tint = n.class == 'dot', Pen.colour(n.look.tint) or n.bend and 'orange' or 'gray'
  if n.string then
    tint = pen.net.strings[n.string].look.tint
    return dot and 'fill=' .. tint or 'draw=' .. tint .. ',fill=paper'
  elseif dot then                                  -- black, or the full colour that was asked for
    return n.tinted and tint ~= 'none' and 'fill=' .. tint .. ',draw=' .. tint or ''
  end
  return tint == 'none' and 'fill=none' or 'fill=' .. tint .. '!' .. num(pen.st.tint) .. '!paper'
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
  local lean = n.look.lying and pen.frame.E[pen.frame.V]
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
  pen:text(p, side, n.text, { size = 'T', style = chain('text=label', style), off = -.06 })
end

local function tensor(pen, n)
  local style = chain(fill_of(pen, n), pen.st.sty.tensor, n.sty.tensor)
  local depth, label = tensor_depth(pen, n), chain(pen.st.sty.label, n.sty.label)
  local x, y = (n.outline and union or n.points and polygon or shape)(pen, n, depth, style)
  if n.beside then label_beside(pen, n, label)
  elseif n.class == 'label' then
    pen:stroke(depth, 'tnlabel', label, x, y - n.rise, S.tex(n.text))
  end
end

local function tensors(pen)
  for _, n in ipairs(pen.net.nodes) do
    if n.dots then
      pen:stroke(Pen.NODE, 'tnlabel', '', n.x, n.y - (n.text == '\\vdots' and .45 or .25), n.text)
    elseif n.kind ~= 'wire' then tensor(pen, n) end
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
    local name = n.look.name or not n.string and num(n.lo[1]) .. '-' .. num(n.hi[pen.net.V])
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
  style_wires(net, net.st.sty)
  paint(pen)
  traces(pen); wires(pen); wire_cells(pen); tensors(pen)
  Notes.write(pen)
  own_code(pen)
  local st, colours = net.st, net.opt.theme and D.palette(net.world, net.opt.theme) or ''
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.corner) .. '}{' .. num(net.axis)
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
