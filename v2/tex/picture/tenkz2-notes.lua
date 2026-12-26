-- tenkz2, notes: what is said about a network.
--
-- A remark is a text, the thing it speaks about, and a side.  How it points follows from its
-- type: a region is filled, a range gets a brace, a tensor or a wire a thin line (see leader).
-- Texts stand where nothing else stands.
--
--   remark  see there, and from the module  code
--           .bulge                 two corners make a half disc toward .aim
--           .corner_texts          a text for each corner
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local L = require_tenkz 'layout'
local Room = require_tenkz 'room'
local Pen = require_tenkz 'pen'
local Leader = require_tenkz 'leader'
local M = require_tenkz 'measure'
local Notes = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local num, pt, unit, chain = G.num, G.pt, G.unit, W.chain
local SIDE, text_style = Pen.SIDE, Leader.text_style

local function line_style(pen, n)
  local tint = n.look.tint
  return chain(pen.st.sty.remark, tint and 'color=' .. tint, n.sty.tensor)
end

-- a surface, or the ground of a region: a pale colour with a border that is hardly darker, any other
-- tone with one of ink or of the colour  outline
local function ground(pen, n, tint, outline)
  local look, percent = n.look, n.tinted and pen.st.asked or pen.st.colour
  local quiet = tint and (look.tone or 'pale') == 'pale'
  local fill = tint and Pen.fill(look, tint, min(percent, 25)) or look.tone == 'hollow' and 'fill=none'
  return chain(fill, Pen.outline(look, quiet and tint .. '!60!paper' or outline))
end

-- a text beside the point p, moved outward until it is free
local function beside(pen, p, side, body, how)
  how = how or {}
  how.off = pen:clearance(p, side, body, how.size)
  return pen:text(p, side, body, how)
end

-- ---------------------------------------------------------------- texts, regions, faces
local write = {}                                   -- by the kind of the remark

function write.text(pen, n)
  local how = { size = 'T', style = chain('text=note', n.sty.tensor, text_style(n)) }
  pen:text(pen.frame:point(Space.middle(n)), Pen.side(n.look.label or 'inside'), n.text, how)
end

-- the polygon through the corners of a region, moved outward by pad, and the rectangle around
local function around_corners(pen, n, pad)
  local q = {}
  for i, p in ipairs(n.corners) do q[i] = pen.frame:point(p) end
  q = G.grown(q, pad)
  return G.polyline(q) .. '--cycle', G.bounds(q)
end

function write.region(pen, n)
  local pad, path, b = n.look.pad, nil, nil
  if n.corners then path, b = around_corners(pen, n, pad or pen.frame.size / 2 + M.region.pad)
  else path, b = L.contour(pen.frame, n, pad or min(M.region.pad, M.region.tight * pen.frame.gap)) end
  local cx, cy, w, h = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, b[3] - b[1], b[4] - b[2]
  if n.look.shape == 'ellipse' then
    path = pt { cx, cy } .. ' ellipse[x radius=' .. num(w * M.region.ellipse)
      .. ',y radius=' .. num(h * M.region.ellipse) .. ']'
  end
  local tint = n.look.tint
  local outline = tint or n.look.tone == 'hollow' and 'note' or nil     -- a frame is a remark in ink
  local style = chain(pen.st.sty.remark, ground(pen, n, tint, outline), n.sty.tensor)
  -- the larger, the further back; but where two of them overlap the borders of both are seen
  pen:stroke(Pen.BACK - w * h, 'tnregion', chain(style, 'draw=none'), path)
  pen:stroke(Pen.BACK, 'tnregion', chain(style, 'fill=none'), path)
  pen:cover(b)
  if n.text == '' then return end
  local side = Pen.side(n.look.label or 'below')
  local function edge(d, lo, hi) return d > 0 and hi or d < 0 and lo or (lo + hi) / 2 end
  local p = { edge(side[1], b[1], b[3]), edge(side[2], b[2], b[4]) }
  beside(pen, p, side, n.text, { style = chain('tnhalo', text_style(n)) })
end

-- the half disc on the right of the way from p to q, or on the side of the point aim
local function half_disc(p, q, aim)
  local u = { q[1] - p[1], q[2] - p[2] }
  if aim and u[1] * (aim[2] - p[2]) - u[2] * (aim[1] - p[1]) > 0 then
    p, q, u = q, p, { -u[1], -u[2] }
  end
  local out = unit { u[2], -u[1] }
  local x, y = (p[1] + q[1]) / 2, (p[2] + q[2]) / 2
  local c = 2 / (3 * math.pi)                      -- where the middle of a half disc is
  return Path.connect(p, out, q, out), x + c * u[2], y - c * u[1]
end

-- A surface.  Two corners give a half disc on the right, or
-- toward the corners left out.
function write.face(pen, n)
  local q, x, y = {}, 0, 0
  for i, p in ipairs(n.corners) do
    q[i] = pen.frame:point(p)
    x, y = x + q[i][1] / #n.corners, y + q[i][2] / #n.corners
  end
  local path = n.round and Path.smooth(q, true):tikz() or G.polyline(q)
  if #q == 2 then
    path, x, y = half_disc(q[1], q[2], n.bulge and pen.frame:point(n.aim))
    pen:take(path)                                 -- it stands out from the picture, notes keep clear of it
    path = path:tikz()
  end
  local tint = n.look.tint or 'gray'
  local style = chain(pen.st.sty.remark, ground(pen, n, tint), n.sty.tensor)
  pen:cover(G.bounds(q))
  pen:stroke(Pen.BACK, 'tnface', style, path .. '--cycle')
  for i, t in ipairs(n.at) do                      -- on a torus the tensor may stand elsewhere
    if t and not Space.same(t.middle, n.corners[i]) then
      pen:stroke(Pen.NODE - .5, 'tnshapeat', 'draw=ink!50!paper', 'ring', q[i][1], q[i][2], t.w, t.h, '')
    end
  end
  for i, text in ipairs(n.corner_texts or {}) do   -- inside the corners
    local off = Room.letter(q[i], { x, y }, n.at[i])
    pen:text({ q[i][1] + off[1], q[i][2] + off[2] }, SIDE.inside, text, { style = n.sty.letters })
  end
  pen:text({ x, y }, Pen.side(n.look.label or 'inside'), n.text, { style = n.sty.label })
end

-- ---------------------------------------------------------------- lines and braces
-- a site on paper; between two columns, or rows, of a table the middle of what they leave free
local function in_gap(frame, p)
  local q = frame:point(p)
  for k, a in ipairs(frame:is_table() and { 1, frame.V } or {}) do
    local R, i = frame.R[a], floor(p[a])
    local before, behind = R.room(i), R.room(i + 1)
    if p[a] > i and before and behind then
      q[k] = (R.at(i) + before / 2 + R.at(i + 1) - behind / 2) / 2
    end
  end
  return q
end

-- a cut across the wires, which spares the names of tensors, or an arrow from one site to another
local function line(pen, n)
  local st, frame = pen.st, pen.frame
  local arrow = n.look.remark == 'arrow'
  local place = arrow and frame.point or in_gap
  local a, b = place(frame, n.from), place(frame, n.to)
  local wide = abs(b[1] - a[1]) >= abs(b[2] - a[2])
  local up = n.look.label == 'above' or n.look.label == 'left'
  local extend = arrow and 0 or n.look.extend or frame.size / 2 + st.leg
  local d = unit { b[1] - a[1], b[2] - a[2] }
  if d[1] == 0 and d[2] == 0 then d = { 0, 1 } end
  a = { a[1] - extend * d[1], a[2] - extend * d[2] }
  b = { b[1] + extend * d[1], b[2] + extend * d[2] }
  for _, s in ipairs(arrow and { { a, b } } or G.segment_outside(a, b, pen.names, M.text.air / 2)) do
    pen:line(line_style(pen, n), G.polyline(s))
  end
  local side = Pen.side(n.look.label or 'below')
  if arrow and not wide and side[1] ~= 0 and side[2] == 0 then
    local middle = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }
    return beside(pen, middle, side, n.text, { style = text_style(n) })
  end
  local p = (a[2] > b[2]) == up and a or b         -- the text stands at an end, or along the line
  if wide then p = { (a[1] + b[1]) / 2, a[2] } end
  pen:text(p, up and SIDE.above or SIDE.below, n.text, { style = text_style(n) })
end
write.cut, write.arrow = line, line

-- a brace of length len along one axis, its tip at height h; P maps (along, across) to paper
local function brace(P, len, h)
  local q, m = min(.45, len / 4), len / 2
  local function to(t, v) return pt(P(t, v)) end
  local function bow(t1, v1, t2, v2, t3, v3)
    return '..controls' .. to(t1, v1) .. 'and' .. to(t2, v2) .. '..' .. to(t3, v3)
  end
  return to(0, 0) .. bow(.05, h, .1, h / 2, q, h / 2) .. '--' .. to(m - q, h / 2)
    .. bow(m - .1, h / 2, m - .03, h / 2, m, h) .. bow(m + .03, h / 2, m + .1, h / 2, m + q, h / 2)
    .. '--' .. to(len - q, h / 2) .. bow(len - .1, h / 2, len - .05, h, len, 0)
end

-- The rectangle around a range on paper.  Where rows and columns are slanted it is that of its tensors.
local function around_range(pen, n)
  local q = {}
  for t in pairs(pen.frame.flat and {} or n.tensors) do
    q[#q + 1], q[#q + 2] = { t.x - t.w / 2, t.y - t.h / 2 }, { t.x + t.w / 2, t.y + t.h / 2 }
  end
  return #q > 0 and G.bounds(q) or select(2, L.contour(pen.frame, n, 0))
end

-- a brace or a double arrow along one side of a range of sites, clear of what stands there
local function beside_range(pen, n)
  local kind = n.look.remark
  local b = around_range(pen, n)
  local wide = b[3] - b[1] >= b[4] - b[2]
  local side = Pen.side(n.look.label or wide and 'below' or 'right')
  if side[1] ~= 0 and side[2] ~= 0 or side == SIDE.inside then side = wide and SIDE.below or SIDE.right end
  wide = side[1] == 0
  local h, s = kind == 'brace' and M.brace.high or M.brace.span, side[1] + side[2]
  local base = wide and (s > 0 and b[4] or b[2]) or (s > 0 and b[3] or b[1])
  local from, len = wide and b[1] or b[2], wide and b[3] - b[1] or b[4] - b[2]
  local off = pen:slide(function(t)
    local v1, v2 = base + s * t, base + s * (t + h)
    v1, v2 = min(v1, v2), max(v1, v2)
    return { wide and { from, v1, from + len, v2 } or { v1, from, v2, from + len } }
  end, M.brace.off, M.brace.air)
  local function P(t, v)
    v = base + s * (off + v)
    return wide and { from + t, v } or { v, from + t }
  end
  local path = kind == 'brace' and brace(P, len, h) or G.polyline { P(0, 0), P(len, 0) }
  pen:line(line_style(pen, n), path)
  beside(pen, P(len / 2, h), side, n.text, { style = text_style(n) })
end
write.brace, write.span = beside_range, beside_range

-- ---------------------------------------------------------------- bands
-- the way of a wire from the middle of its tensor to the middle of the other one
local function through(l)
  local c, a, b = l.curve, { l.node.x, l.node.y }, l.to and { l.to.node.x, l.to.node.y }
  if not c then return Path.line { a, b or l.e } end
  local function far(p) return abs(p[1] - a[1]) + abs(p[2] - a[2]) end
  if far(c:first()) > far(c:last()) then c = c:reversed() end
  local pieces = { { a, c:first() }, table.unpack(c) }
  if b then pieces[#pieces + 1] = { c:last(), b } end
  return Path.new(pieces)
end

-- where the band behind one thing runs: along its wire, or from corner to corner of its box
local function along(pen, t, box)
  if t.leg then return through(t.leg) end
  local p, q = box.lo, box.hi
  if t.ends then p, q = t.ends[1].middle, t.ends[2].middle end
  return Path.line { pen.frame:point(p), pen.frame:point(q) }
end

-- The text of a band stands at the end that is furthest on its side, which is above without a word.
local function text_of_band(pen, n, paths)
  local side, best = Pen.side(n.look.label or 'above'), nil
  local function far(p) return p[1] * side[1] + p[2] * side[2] end
  for _, path in ipairs(paths) do for _, p in ipairs { path:last(), path:first() } do
    if not best or far(p) > far(best) + 1e-6 then best = p end
  end end
  local r = M.text.band
  beside(pen, { best[1] + r * side[1], best[2] + r * side[2] }, side, n.text, { style = text_style(n) })
end

-- a wide pale line behind wires, ways and rows of tensors
function write.band(pen, n)
  local tint = n.look.tint
  local colour = tint and Pen.fill(n.look, tint, M.band):gsub('^fill', 'color') or 'color=ground'
  local style = chain('band', colour, n.sty.tensor)
  local paths = {}
  for i, t in ipairs(n.on) do
    local path = along(pen, t, n.boxes[i])
    if t.goes_on then table.move(path, 1, #path, #paths[#paths] + 1, paths[#paths])
    else paths[#paths + 1] = path end
  end
  for _, path in ipairs(paths) do pen:stroke(Pen.WIRE - .8, 'tnwire', style, path:tikz()) end
  if n.text ~= '' then text_of_band(pen, n, paths) end
end
function write.paint() end                         -- done before anything is drawn, see tensor

-- ---------------------------------------------------------------- badges
-- a small number on a wire or at the corner of a tensor
local function badge(pen, box, text, style)
  pen:stroke(Pen.FRONT, 'tnbadge', style, box[3], box[4], S.tex(text))
end
function write.badge(pen, n)
  local tint = n.look.tint
  local style = chain(tint and 'fill=' .. tint, n.sty.label)
  for _, t in ipairs(n.on) do badge(pen, Leader.aim(pen, t).box(), n.text, style) end
end

-- ---------------------------------------------------------------- names and cuts
-- the direction from the middle of the stops of a line to the point p
local function outward(frame, line, p)
  local points = {}
  for i, c in ipairs(line.stops) do points[i] = frame:point(c.p) end
  local x, y = G.middle(points)
  return unit { p[1] - x, p[2] - y }
end

-- the longest piece of a line, the first one of those that are about equal
local function longest(line)
  local best, most = nil, 0
  for _, l in ipairs(line.pieces) do
    local length = l.curve and l.curve:length() or 0
    if length > most + M.equal then best, most = l.curve, length end
  end
  return best
end

-- The name of a string stands at an open end where no other text is, outside a closed one, or beside a
-- long piece.
local function string_name(pen, s)
  if s.look.label == 'none' or s.written and #s.beads > 0 then return end
  local function write(p, d) pen:text(p, Pen.straighten(d), s.text, { style = 'text=' .. s.look.tint }) end
  local first = not s.look.start and s.first and s.first.curve
  local last = not s.look['end'] and s.last and s.last.curve
  local out = first or last and (s.joint and last:reversed() or last)          -- to an open end
  if out then return write(out:last(), out:tangent(1)) end
  local piece = longest(s)
  if not piece then return end
  local p = piece:at(s.joint and M.name or .5)
  write(p, s.stops.cyclic and outward(pen.frame, s, p) or Pen.beside(piece:tangent(.5)))
end

-- the pieces of a line, a longer one first, and of equal ones that closer to the middle of the line
local function by_length(line)
  local out, middle = {}, (#line.pieces + 1) / 2
  for i, l in ipairs(line.pieces) do
    if l.curve then out[#out + 1] = { curve = l.curve, length = l.curve:length(), off = abs(i - middle) } end
  end
  table.sort(out, function(a, b)
    if abs(a.length - b.length) > M.equal then return a.length > b.length end
    return a.off < b.off
  end)
  if #out == 0 and line.last and line.last.curve then out[1] = line.last end
  return out
end

-- The places for the name of a line, { point, side } , the best first: beside the middle of its longest
-- piece, on its other side unless a side was asked for, then along the piece, then at the next one.
local ALONG = { .5, .35, .65, .2, .8 }
local function places_beside(line)
  local out = {}
  for _, l in ipairs(by_length(line)) do for _, t in ipairs(ALONG) do
    local p, side = l.curve:at(t), Pen.beside(l.curve:tangent(t), line.side)
    out[#out + 1] = { p, side }
    if not line.side then out[#out + 1] = { p, { -side[1], -side[2] } } end
  end end
  return out
end

-- The first place where the name meets nothing, and if possible nothing runs between it and its wire.
local function wire_name(pen, line)
  if not (line.joint or line.how) or line.text == '' then return end
  local how, size = line.how or { off = 0, style = line.label_style }, pen:size(line.text)
  local places, tight, loose = places_beside(line), nil, nil
  for _, c in ipairs(places) do
    c.off = how.off + Pen.slope(c[2], size)
    local box = Pen.spot(c[1], c[2], size, c.off)
    tight = tight or pen:is_free(G.around(box, c[1]), 0, line) and c
    loose = loose or pen:is_free(box, 0, line) and c
    if tight then break end
  end
  local c = tight or loose or places[1]
  if c then pen:text(c[1], c[2], line.text, { off = c.off, style = how.style }) end
end

-- the text at the end of a wire that is at a point: beyond it, where it meets nothing
local function end_names(pen, n)
  for _, l in ipairs(n.legs) do
    local b = l.beside
    if b and b.beyond then
      local side = b.line.side and Pen.side(b.line.side) or Pen.straighten(b.beyond)
      local p = Pen.edge(n, side)
      pen:text(p, side, b.text, { style = b.line.label_style, off = pen:clearance(p, side, b.text, 'S', n) })
    end
  end
end

-- title={...} above and caption={...} below the whole picture
local function headings(pen)
  local opt = pen.net.opt
  if not opt.title and not opt.caption then return end
  local b = pen:extent()
  local x = (b[1] + b[3]) / 2
  pen:text({ x, b[4] + M.text.heading }, SIDE.above, opt.title, { hang = true })
  pen:text({ x, b[2] - M.text.heading }, SIDE.below, opt.caption, { hang = true })
end

-- Does the tensor above say the same?  Then once is enough for a column.
local function is_said_above(net, n)
  for _, m in ipairs(net.nodes) do
    if m.lo[1] == n.lo[1] and m.lo[net.V] == n.hi[net.V] + 1 then return m.look.note == n.look.note end
  end
  return false
end

-- everything written beside the tensors: remarks, and the names of legs, wires and strings
function Notes.write(pen)
  local net, pointing = pen.net, {}
  for _, n in ipairs(net.remarks) do
    if n.look.label == 'none' then n.text = '' end
    if n.look.remark == 'note' then pointing[#pointing + 1] = n
    elseif not n.look.hidden then
      local how = write[n.look.remark] or S.unknown('remark', n.look.remark, write)
      how(pen, n)
    end
  end
  for _, line in ipairs(net.drawn) do (line.acts and string_name or wire_name)(pen, line) end
  for _, n in ipairs(net.nodes) do
    end_names(pen, n)
    local note = n.kind == 'tensor' and n.look.note
    if note and not is_said_above(net, n) then beside(pen, { n.x, n.y + n.h / 2 }, SIDE.above, note) end
    if n.look.badge then badge(pen, Pen.box(n), n.look.badge, '') end
  end
  Leader.write(pen, pointing)
  headings(pen)
end

return Notes
