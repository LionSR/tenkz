-- tenkz2, strands: wires on paper.
--
-- A strand runs from one tensor to another, or to an open end, through all wire cells in
-- between.  It is made of pieces, one behind the other; neighbours that look the same are
-- drawn in one stroke, so that a line has one arrow head and dashes run on.
--
-- A strand runs as one reads, from the tensor that was written first, or from an open end on
-- the left or above, unless a \wire says otherwise.
--
--   leg     .style              its style
--           .curve              the path of its wire
--   piece   .path .style .depth
--           .starts .ends       does it start, or end, at a tensor?
--           .of .loop .cuts     see  weave
--   stroke  the same, for neighbours that look the same
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Course = require_tenkz 'course'
local Way = require_tenkz 'way'
local Weave = require_tenkz 'weave'
local Pen = require_tenkz 'pen'
local Tube = require_tenkz 'tube'
local M = require_tenkz 'measure'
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
    if l.beyond then return l.beyond end           -- a tensor stands on the wire
    if not l.node.look.passes then return across(l) end
    for _, m in ipairs(l.node.legs) do if m.word == 'right' then return m end end
  end
  while l and not seen[l] do
    seen[l] = true
    l.style = chain(l.style, style)
    l = l.to
    if not l then return end
    seen[l] = true
    l.style = chain(l.style, style)
    l = passed()
  end
end

-- A string looks as it was told, every other wire as its tensors say.
local UPRIGHT = { up = true, down = true, inner = true }
function Strand.style_all(net)
  local sty, seen = net.st.sty, {}                 -- a style goes over a wire once
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local line = Way.line(l)
    if l.word and not (line and line.acts) then
      local word = l.on and l.on.from.word or l.word
      local class = not n.line and (UPRIGHT[word] and 'physical' or 'bond')
      local s = chain(class and sty[class], n.sty.wire, class and n.sty[class], n.sty[l.word], l.sty)
      if s then
        seen[s] = seen[s] or {}
        Strand.style(l, s, seen[s])
      end
    end
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local line = Way.line(l)
    if line and line.acts then l.style = line.style end
  end end
end

-- ---------------------------------------------------------------- depth
-- a line that passes over everything or under it does so also at tensors
local function depth_of(pen, l)
  local line = Way.line(l)
  if line and line.look.over then return Pen.OVER end
  if line and line.look.under then return Pen.WIRE - .5 end
  if line and line.acts then return Pen.STRING end
  if pen.rank then return min(pen.rank[l.node], pen.rank[l.to and l.to.node or l.node]) - .5 end
  return Pen.WIRE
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
  pen:text(mid, Pen.beside(d, l.label_side or m.label_side), label,
    { off = M.text.mark[mark] or 0, style = l.label_style or m.label_style })
end

-- the text at the end of a wire that is at the leg l of a tensor; the curve begins there
local function write_at_end(pen, l, path)
  local b = l.beside
  if not b then return end
  local t = min(M.end_text / path:length(), .5)
  pen:text(path:at(t), Pen.beside(path:tangent(t), b.side), b.text, { style = b.style })
end

-- ---------------------------------------------------------------- pieces
-- the far neighbour of a periodic lattice: a stub at either end instead of a piece
local function stubs(pen, l, m, style)
  for _, x in ipairs { l, m } do
    local len = pen.frame.size / 2 + pen.st.leg
    local e = { x.p[1] + x.d[1] * len, x.p[2] + x.d[2] * len }
    local depth, angle = depth_of(pen, x), math.deg(math.atan(x.d[2], x.d[1]))
    pen:wire(depth, Path.line { x.p, e }, chain(pen.st.sty.wire, style))
    pen:stroke(depth, 'tnstub', style, pt(e), angle)
  end
  write_on(pen, l, m, nil, style)
end

local function between(pen, l, m)
  local style = chain(l.style, m.style ~= l.style and m.style or nil)
  if l.wrap and not pen.frame.map then return stubs(pen, l, m, style) end
  local path = Course.between(pen.frame, l, m)
  l.curve, m.curve = path, path
  write_on(pen, l, m, path, style)
  write_at_end(pen, l, path)
  write_at_end(pen, m, path:reversed())
  return { path = path, style = style, depth = depth_of(pen, l), of = l.piece,
           starts = l.node.kind == 'tensor', ends = m.node.kind == 'tensor' }
end

-- The direction in which a wire goes at its open end.  A piece without a length goes on from
-- the wire behind it.
local function outward(pen, l, path)
  if l.fan then return abs(l.d[2]) > .5 and { 0, l.d[2] > 0 and 1 or -1 } or l.d end
  local behind = not path and across(l)
  if behind then path = Course.open(pen.frame, behind):reversed() end
  return l.free and path and path:tangent(1) or l.d
end

local function open_end(pen, l)
  if l.hidden or l.tie or l.node.dots or not l.e then return end
  local path, depth = Course.open(pen.frame, l), depth_of(pen, l)
  l.curve = path
  if path and l.arrow then
    local way = Way.runs(l) == false and path:reversed() or path
    pen:arrow(depth, way:at(.5), way:tangent(.5), l.arrow, l.style)
  end
  write_at_end(pen, l, path)
  if l.label then
    pen:text(l.e, Pen.straighten(outward(pen, l, path)), l.label, { style = l.label_style })
  end
  return { path = path, style = l.style, depth = depth, of = l.piece, starts = l.node.kind == 'tensor' }
end

local function inward(l) return { -l.d[1], -l.d[2] } end

-- a wire bent from one row to another: two quarter circles and a straight piece
local function half_turn(n, a, b)
  local down = a.p[2] > b.p[2] and 1 or -1
  local x = a.p[1] + (n.bend == 'left' and -n.arc or n.arc)
  return Path.line({ a.p, { x, a.p[2] }, { x, b.p[2] }, b.p }):rounded(n.arc)
end

-- a wire back to the side from which it came; arches inside each other stay apart
local function arch(n, a, b)
  local far = abs(a.p[1] - b.p[1]) / n.w
  return Path.arch(a.p, inward(a), b.p, M.arch * n.h / n.arches * far)
end

-- the piece inside a wire cell, from its leg a to its leg b
local function inside(pen, n, a, b)
  local piece = { style = a.style, depth = depth_of(pen, a) }
  for _, p in ipairs(n.pairs or {}) do if p[1] == a or p[2] == a then piece.of = p.piece end end
  if n.bend == 'left' or n.bend == 'right' then piece.path = half_turn(n, a, b)
  elseif n.arches then piece.path = arch(n, a, b)
  elseif n.perm or n.curved then piece.path = Path.connect(a.p, inward(a), b.p, inward(b)) end
  piece.path = piece.path or Path.line { a.p, b.p }
  return piece
end

-- ---------------------------------------------------------------- strands
-- does a wire begin at this open end?
local function comes_in(l)
  local runs = Way.runs(l)
  if runs ~= nil then return not runs end
  l = l.on and l.on.from or l
  return l.d[1] < -.01 or l.d[1] < .01 and l.d[2] > 0
end

-- does the strand run toward the leg l on a wire with tensors, not away from it?
local function runs_toward(l)
  local runs = Way.runs(l)
  if runs ~= nil then return not runs end
  local first = l.on and l.on.from
  return first and l.along ~= (l.on.to ~= nil or not comes_in(first))
end

-- the pieces from the leg l on, in order; against: the strand runs the other way round
local function follow(pen, l, done)
  local pieces, against = {}, runs_toward(l)
  local function add(p) if p and p.path then pieces[#pieces + 1] = p end end
  repeat
    local m = l.to
    done[l] = true
    if not m then
      against = against or not l.on and comes_in(l)
      add(open_end(pen, l))
      break
    end
    if Way.runs(l) == false then against = true end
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
  for _, p in ipairs(out) do p.path, p.starts, p.ends = p.path:reversed(), p.ends, p.starts end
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
  return p.style == q.style and p.depth == q.depth
    and abs(a[1] - b[1]) + abs(a[2] - b[2]) < 1e-3
end

-- draws the pieces of one strand
local function draw(pen, pieces)
  local strokes = {}
  for _, p in ipairs(pieces) do
    local last = strokes[#strokes]
    if last and continues(last, p) then
      for _, c in ipairs(p.cuts) do last.cuts[#last.cuts + 1] = { #last.path + c[1], c[2] } end
      last.path, last.ends = last.path:join(p.path), p.ends
    else strokes[#strokes + 1] = p end
  end
  for i, s in ipairs(strokes) do
    local parts = s.path:without(s.cuts)
    for k, path in ipairs(parts) do
      local style = without_tips(s.style, i == 1 and k == 1, i == #strokes and k == #parts)
      Tube.draw(pen, s.depth, path, style, s.starts and k == 1, s.ends and k == #parts)
    end
  end
end

-- ---------------------------------------------------------------- traces
-- how far the tensor of a leg reaches, if it stands beyond the table or is joined to itself
local function beyond(l, axis)
  local n = l.node
  if not l.on and not n.trace then return 0 end
  local size = axis == 1 and abs(n.x) + n.w / 2 or abs(n.y) + n.h / 2
  return size + (n.trace and l.dir[axis] > 0 and M.detour + M.beside or 0)
end

-- a rounded loop around one row, or around one column if the axis is that of the rows
local function trace(pen, l, axis)
  local frame, level = pen.frame, axis == 1
  local along, lines = frame.R[axis], frame.R[level and frame.V or 1]
  local i = floor(Space.place(l)[level and frame.V or 1] + .5)
  local several = lines.last > lines.first
  -- a column is closed on its right, a row below, the first of several rows above
  local side = (not level or several and i == lines.last) and 1 or -1
  local outer = i == lines.last or i == lines.first
  local off = outer and M.trace.outer or M.trace.inner
  local u = lines.at(i) + side * ((lines.room(i) or frame.size) / 2 + off)
  local function edge(k, s) return along.at(k) + s * (along.room(k) or 0) / 2 end
  local stop = max(edge(along.last, 1), beyond(l, axis)) + M.trace.ahead
  local start = min(edge(along.first, -1), -beyond(l.to, axis)) - M.trace.ahead
  local a, b = l.p, l.to.p
  local corners
  if level then corners = { a, { stop, a[2] }, { stop, u }, { start, u }, { start, b[2] }, b }
  else corners = { a, { a[1], stop }, { u, stop }, { u, start }, { b[1], start }, b } end
  return { path = Path.line(corners):rounded(M.loop), style = l.style, depth = Pen.WIRE - .5, loop = true }
end

-- adds the loops to the strands
local function traces(pen, strands)
  if not pen.frame.flat then return end
  for axis in pairs(pen.net.traced) do
    for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
      if l.wrap == axis and l.dir[axis] > 0 then
        l.loop, l.to.loop = true, true
        strands[#strands + 1] = { trace(pen, l, axis) }
      end
    end end
  end
end

-- ---------------------------------------------------------------- all wires
-- every strand as a list of pieces
local function strands_of(pen)
  local done, strands = {}, {}
  traces(pen, strands)
  local function add(pieces, against)
    strands[#strands + 1] = against and backwards(pieces) or pieces
  end
  local function begin_at(fits)
    for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
      if not done[l] and fits(l) then add(follow(pen, l, done)) end
    end end
  end
  begin_at(function(l) return not across(l) end)   -- at tensors,
  -- at open ends that lead into a wire cell,
  for _, n in ipairs(pen.net.nodes) do for _, l in ipairs(n.legs) do
    if not l.to and not done[l] then
      local first, next = open_end(pen, l), across(l)
      done[l] = true
      local pieces = first and first.path and backwards { first } or {}
      pieces[#pieces + 1] = inside(pen, n, l, next)
      local rest, against = follow(pen, next, done)
      table.move(rest, 1, #rest, #pieces + 1, pieces)
      add(pieces, against and not comes_in(l))
    end
  end end
  begin_at(function() return true end)             -- and anywhere on closed ones
  return strands
end

function Strand.draw(pen)
  local strands, pieces = strands_of(pen), {}
  for _, strand in ipairs(strands) do for _, p in ipairs(strand) do
    p.style = chain(pen.st.sty.wire, p.style)
    pieces[#pieces + 1] = p
  end end
  Weave.cut(pen.net, pieces)
  for _, strand in ipairs(strands) do draw(pen, strand) end
end

return Strand
