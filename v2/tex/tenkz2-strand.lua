-- tenkz2, strands: wires on paper.
--
-- A strand runs from one tensor to another, or to an open end, through all wire cells in
-- between.  It is made of pieces, one behind the other; neighbours that look the same are
-- drawn in one stroke, so that a line has one arrow head and dashes run on.
--
-- A strand runs as one reads, from the tensor that was written first, or from an open end on
-- the left or above, unless a \wire says otherwise.
--
--   leg     .line               its style
--           .curve              the path of its wire
--   piece   .path .style .depth .over
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Pen = require_tenkz 'pen'
local Strand = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local pt, unit, chain = G.pt, G.unit, Pen.chain

-- the leg on the other side of a piece of wire; a matrix in a cup stands on such a piece
local function across(l)
  local n = l.node
  if n.dots then return end
  if n.bend and n.kind == 'tensor' then return n.legs[l == n.legs[1] and 2 or 1] end
  for _, p in ipairs(n.pairs or {}) do
    if p[1] == l then return p[2] elseif p[2] == l then return p[1] end
  end
end

-- ---------------------------------------------------------------- styles
-- what a tensor says about its leg holds along the whole wire, also through gates it passes
function Strand.style(l, style, seen)
  local function passed()
    if not l.node.look.passes then return across(l) end
    for _, m in ipairs(l.node.legs) do if m.word == 'right' then return m end end
  end
  while l and not seen[l] do
    seen[l] = true
    l.line = chain(l.line, style)
    l = l.to
    if not l then return end
    seen[l] = true
    l.line = chain(l.line, style)
    l = passed()
  end
end

local UPRIGHT = { up = true, down = true, inner = true }
function Strand.style_all(net)
  local sty, seen = net.st.sty, {}                 -- a style goes over a wire once
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.word and not l.string then
      local class = not n.string and (UPRIGHT[l.word] and 'site' or 'bond')
      local s = chain(class and sty[class], n.sty.wire, class and n.sty[class], n.sty[l.word], l.sty)
      if s then
        seen[s] = seen[s] or {}
        Strand.style(l, s, seen[s])
      end
    end
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local s = l.string and net.strings[l.string]
    if s then l.line = chain(s.look.tint, sty.string, s.sty.string, s.sty.bond) end
  end end
end

-- ---------------------------------------------------------------- depth
local function depth_of(pen, l)
  if l.over then return Pen.OVER end
  if pen.rank then return min(pen.rank[l.node], pen.rank[l.to and l.to.node or l.node]) - .5 end
  return l.string and Pen.STRING or Pen.WIRE
end

-- does the wire cross the loops of a trace?
local function crosses_loops(pen, l)
  if abs(l.d[2]) > .9 then return pen.looped[1] end
  return abs(l.d[1]) > .9 and pen.looped[pen.frame.V]
end

local function several_rows(pen)
  local rows = pen.frame.R[pen.frame.V]
  return rows.last > rows.first
end

-- ---------------------------------------------------------------- curves between two legs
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
  local function at(x, along, beside)
    return { x.p[1] + x.d[1] * along + s[1] * beside, x.p[2] + x.d[2] * along + s[2] * beside }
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
  if l.via then return routed(pen, l, m.p) end
  if m.via then return routed(pen, m, l.p):reversed() end
  local d, e = l.d, m.d
  local plain = l.fan or m.fan or l.link or (pen.frame.solid and not l.string and not l.routed)
  local bend = l.bend or m.bend and -m.bend
  if bend and bend ~= 0 then
    d, e = bent(l, m, bend)
    plain = false
  end
  if l.node == m.node then plain, e = false, { e[1], e[2], loop = true } end
  return Path.connect(l.p, d, m.p, e, plain)
end

-- ---------------------------------------------------------------- texts on a wire
-- the label and the mark  > < /  in the middle of the wire from l to m
local function write_on(pen, l, m, path, style)
  local label, mark = l.label or m.label, l.arrow or m.arrow
  if not (label or mark) then return end
  local mid = { (l.p[1] + m.p[1]) / 2, (l.p[2] + m.p[2]) / 2 }
  local d = unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
  if path then mid, d = path:at(.5), path:tangent(.5) end
  if mark and path then pen:arrow(depth_of(pen, l), mid, l.arrow and d or { -d[1], -d[2] }, mark, style) end
  local side = l.label_side or m.label_side
  pen:text(mid, side and Pen.side(side) or Pen.beside(d), label,
    { off = mark and .06 or 0, style = l.label_style or m.label_style })
end

-- ---------------------------------------------------------------- pieces
-- the far neighbour of a periodic lattice: a stub at either end instead of a piece
local function stubs(pen, l, m, style)
  for _, x in ipairs { l, m } do
    local len = pen.frame.size / 2 + pen.st.leg
    local e = { x.p[1] + x.d[1] * len, x.p[2] + x.d[2] * len }
    local depth, angle = depth_of(pen, x), math.deg(math.atan(x.d[2], x.d[1]))
    pen:wire(depth, Path.line { x.p, e }, style)
    pen:stroke(depth, 'tnstub', style, pt(e), angle)
  end
  write_on(pen, l, m, nil, style)
end

local function between(pen, l, m)
  local frame = pen.frame
  local style = chain(l.line, m.line ~= l.line and m.line or nil)
  if l.wrap and not frame.map then return stubs(pen, l, m, style) end
  local detour = not l.link and not l.via and not m.via and facing_away(l, m)
  local path = clip(pen, detour and around(l, m) or curve(pen, l, m), l, m)
  l.curve, m.curve = path, path
  write_on(pen, l, m, path, style)
  local over = crosses_loops(pen, l) and (abs(l.d[2]) < .9 or several_rows(pen))
  return {
    path = path, style = chain(style, detour and 'rounded corners=.32em'),
    depth = depth_of(pen, l), over = l.over or frame.solid or over,
  }
end

-- the side of the label at the end of an open leg
local function side_of_end(l)
  local d = l.d
  if l.fan then d = abs(d[2]) > .5 and { 0, d[2] > 0 and 1 or -1 } or d
  elseif l.port == 'wire' then d = unit { l.e[1] - l.p[1], l.e[2] - l.p[2] } end
  return Pen.straighten(d)
end

local function open_end(pen, l)
  if l.hidden or l.tie or l.node.dots or not l.e then return end
  local e, loops = l.e, crosses_loops(pen, l)
  if loops and (l.d[2] <= .9 or several_rows(pen)) then
    e = { e[1] + l.d[1] * .35, e[2] + l.d[2] * .35 }
  end
  local plain = l.fan or l.port == 'wire'
  local path = l.via and routed(pen, l, e) or Path.connect(l.p, l.d, e, { -l.d[1], -l.d[2] }, plain)
  path = clip(pen, path, l)
  l.curve = path
  local depth = depth_of(pen, l)
  if path and l.arrow then
    local way = l.begins == false and path:reversed() or path
    pen:arrow(depth, way:at(.5), way:tangent(.5), l.arrow, l.line)
  end
  pen:text(e, side_of_end(l), l.label, { style = l.label_style })
  return { path = path, style = l.line, depth = depth, over = l.over or pen.frame.solid or loops }
end

-- a wire bent from one row to another: two quarter circles and a straight piece
local function half_turn(n, a, b)
  local down = a.p[2] > b.p[2] and 1 or -1
  local s, r = n.bend == 'left' and -1 or 1, n.arc
  local x, k = a.p[1] + s * r, r * .5523
  local function quarter(p, v)                     -- from the leg into the vertical piece
    return { p, { p[1] + s * k, p[2] }, { x, p[2] - v * (r - k) }, { x, p[2] - v * r } }
  end
  local first, last = quarter(a.p, down), quarter(b.p, -down)
  return Path.new { first, { first[4], last[4] }, { last[4], last[3], last[2], last[1] } }
end

-- the piece inside a wire cell, from its leg a to its leg b
local function inside(pen, n, a, b)
  local function inward(l) return { -l.d[1], -l.d[2] } end
  local piece = { style = a.line, depth = Pen.WIRE }
  local second = n.pairs and n.pairs[2] and (n.pairs[2][1] == a or n.pairs[2][2] == a)
  if n.bend == 'left' or n.bend == 'right' then piece.path = half_turn(n, a, b)
  elseif n.perm or n.bend or n.curved then
    piece.path = Path.connect(a.p, inward(a), b.p, inward(b))
    if n.perm then piece.depth, piece.over = Pen.WIRE + .1, true end
  else
    if abs(a.p[1] - b.p[1]) + abs(a.p[2] - b.p[2]) > .01 then piece.path = Path.line { a.p, b.p }
    elseif n.crossing_wires and second then
      piece.path = Path.line { { n.x, n.y + .32 }, { n.x, n.y - .32 } }
    end
    if second then piece.depth, piece.over = Pen.WIRE + .1, true end
  end
  return piece
end

-- ---------------------------------------------------------------- strands
-- does a wire begin at this open end?
local function comes_in(l)
  if l.begins ~= nil then return not l.begins end
  return l.d[1] < -.01 or l.d[1] < .01 and l.d[2] > 0
end

-- the pieces from the leg l on, in order; against: the strand runs the other way round
local function follow(pen, l, done)
  local pieces, against = {}, false
  local function add(p) if p and p.path then pieces[#pieces + 1] = p end end
  repeat
    local m = l.to
    done[l] = true
    if not m then
      against = against or comes_in(l)
      add(open_end(pen, l))
      break
    end
    if l.begins == false or m.begins then against = true end
    done[m] = true
    if not l.loop then add(between(pen, l, m)) end
    local next = across(m)
    if next then add(inside(pen, m.node, m, next)) end
    l = next
  until not l or done[l]
  return pieces, against
end

local function backwards(pieces)
  local out = Space.backwards(pieces)
  for _, p in ipairs(out) do p.path = p.path:reversed() end
  return out
end

-- ->  is an arrow at the last stroke of a strand and  <-  at the first
local function without_tips(style, first, last)
  if first and last or not (style and style:find('-', 1, true)) then return style end
  local out = {}
  for i, o in ipairs(S.options(style)) do
    local a, b = o.key:match '^([^%-]*)%-([^%-]*)$'
    if a and not o.value then o.key = (first and a or '') .. '-' .. (last and b or '') end
    out[i] = o.key .. (o.value and '={' .. o.value .. '}' or '')
  end
  return table.concat(out, ',')
end

-- do two pieces make one stroke?
local function continues(p, q)
  local a, b = p.path:last(), q.path:first()
  return p.style == q.style and p.depth == q.depth and not p.over == not q.over
    and abs(a[1] - b[1]) + abs(a[2] - b[2]) < 1e-3
end

local function draw(pen, pieces)
  local strokes = {}
  for _, p in ipairs(pieces) do
    local last = strokes[#strokes]
    if last and continues(last, p) then last.path = last.path:join(p.path) else strokes[#strokes + 1] = p end
  end
  for i, s in ipairs(strokes) do
    pen:wire(s.depth, s.path, without_tips(s.style, i == 1, i == #strokes), s.over)
  end
end

-- ---------------------------------------------------------------- traces
-- a rounded loop around one row, or around one column if the axis is that of the rows
local function trace(pen, l, axis)
  local frame, level = pen.frame, axis == 1
  local along, lines = frame.R[axis], frame.R[level and frame.V or 1]
  local i = floor(Space.place(l)[level and frame.V or 1] + .5)
  local several = lines.last > lines.first
  -- a column is closed on its right, a row below, the first of several rows above
  local side = (not level or several and i == lines.last) and 1 or -1
  local outer = i == lines.last or i == lines.first
  local u = lines.at(i) + side * ((lines.room(i) or frame.size) / 2 + (outer and .55 or .38))
  local stop = along.at(along.last) + (along.room(along.last) or 0) / 2 + .75
  local start = along.at(along.first) - (along.room(along.first) or 0) / 2 - .75
  local a, b = l.p, l.to.p
  local corners
  if level then corners = { a, { stop, a[2] }, { stop, u }, { start, u }, { start, b[2] }, b }
  else corners = { a, { a[1], stop }, { u, stop }, { u, start }, { b[1], start }, b } end
  pen:wire(Pen.WIRE - .5, Path.line(corners), chain(l.line, 'tnround'))
end

local function traces(pen)
  if not pen.frame.flat then return end
  for axis in pairs(pen.net.traced) do
    for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
      if l.wrap == axis and l.dir[axis] > 0 then
        l.loop, l.to.loop = true, true
        pen.looped[axis] = true
        trace(pen, l, axis)
      end
    end end
  end
end

-- ---------------------------------------------------------------- all wires
function Strand.draw(pen)
  traces(pen)
  local done = {}
  local function begin_at(fits)
    for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
      if not done[l] and fits(l) then
        local pieces, against = follow(pen, l, done)
        draw(pen, against and backwards(pieces) or pieces)
      end
    end end
  end
  begin_at(function(l) return not across(l) end)   -- at tensors,
  -- at open ends that lead into a wire cell,
  for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
    if not l.to and not done[l] then
      local first = open_end(pen, l)
      done[l] = true
      local next = across(l)
      local pieces = first and first.path and backwards { first } or {}
      local inner = inside(pen, n, l, next)
      if inner.path then pieces[#pieces + 1] = inner end
      local rest, against = follow(pen, next, done)
      table.move(rest, 1, #rest, #pieces + 1, pieces)
      draw(pen, against and not comes_in(l) and backwards(pieces) or pieces)
    end
  end end
  begin_at(function() return true end)             -- and anywhere on closed ones
end

return Strand
