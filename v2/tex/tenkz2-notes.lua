-- tenkz2, notes: what is said about a network.
--
-- A remark is a text, the thing it speaks about, and a side.  The pointer follows from the
-- thing: a region is filled, a range gets a brace, a tensor or a wire a thin line.  Texts
-- stand where nothing else stands.  Notes on one side of a picture share one line.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local L = require_tenkz 'layout'
local Pen = require_tenkz 'pen'
local Notes = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local num, pt, unit, chain = G.num, G.pt, G.unit, Pen.chain
local SIDE = Pen.SIDE

local function text_style(n)
  local tint = Pen.colour(n.look.tint)
  return chain(tint and 'text=' .. tint, n.sty.label)
end

local function line_style(pen, n)
  local tint = Pen.colour(n.look.tint)
  return chain(pen.st.sty.mark, tint and 'color=' .. tint, n.sty.tensor)
end

local function stroke(pen, style, path)
  pen:put(Pen.FRONT, '\\tnline[' .. style .. ']{' .. path .. '}')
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
  local how = { size = 'T', style = chain('text=label', n.sty.tensor, text_style(n)) }
  pen:text(pen.frame:point(Space.middle(n)), SIDE[n.look.label or 'inside'], n.text, how)
end

-- a wire that ends at no tensor
function write.path(pen, n)
  local q = {}
  for i, p in ipairs(n.corners) do q[i] = pen.frame:point(p) end
  pen:wire(Pen.WIRE, G.polyline(q), n.sty.tensor)
  local a, b = q[floor(#q / 2)], q[floor(#q / 2) + 1]
  local d = unit { b[1] - a[1], b[2] - a[2] }
  local side = abs(d[2]) < .05 and SIDE.above or abs(d[1]) < .05 and SIDE.right or { -abs(d[2]), abs(d[1]) }
  pen:text({ (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }, side, n.text, { style = n.sty.label })
end

function write.region(pen, n)
  local path, b = L.contour(pen.frame, n, tonumber(n.look.pad) or min(.28, .46 * pen.frame.gap))
  local cx, cy, w, h = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, b[3] - b[1], b[4] - b[2]
  if n.look.shape == 'ellipse' then
    path = pt { cx, cy } .. ' ellipse[x radius=' .. num(w * .62) .. ',y radius=' .. num(h * .62) .. ']'
  end
  local tint = Pen.colour(n.look.tint)
  local fill = tint and 'fill=' .. tint .. '!' .. num(min(pen.st.tint, 25)) .. '!paper,draw=' .. tint .. '!60!paper'
  local style = chain(pen.st.sty.mark, fill, n.sty.tensor)
  pen:put(Pen.BACK - w * h, '\\tnregion[' .. style .. ']{' .. path .. '}')     -- the larger, the further back
  if n.text == '' then return end
  local side = SIDE[n.look.label or 'below']
  local function edge(d, lo, hi) return d > 0 and hi or d < 0 and lo or (lo + hi) / 2 end
  local p = { edge(side[1], b[1], b[3]), edge(side[2], b[2], b[4]) }
  beside(pen, p, side, n.text, { style = chain('tnhalo', text_style(n)) })
end

-- a polygon; two corners give a half disc on the right, or toward the corners left out
function write.face(pen, n)
  local q, x, y = {}, 0, 0
  for i, p in ipairs(n.corners) do
    q[i] = pen.frame:point(p)
    x, y = x + q[i][1] / #n.corners, y + q[i][2] / #n.corners
  end
  local path
  if #q == 2 then
    local a, p = n.bulge and pen.frame:point(n.aim), q[1]
    if a and (q[2][1] - p[1]) * (a[2] - p[2]) - (q[2][2] - p[2]) * (a[1] - p[1]) > 0 then q = { q[2], q[1] } end
    local u = { q[2][1] - q[1][1], q[2][2] - q[1][2] }
    local out = unit { u[2], -u[1] }
    x, y = x + .21 * u[2], y - .21 * u[1]
    path = G.path_of(G.connect(q[1], out, q[2], out))
  else path = G.polyline(q) end
  local fill = 'fill=' .. (Pen.colour(n.look.tint) or 'gray') .. '!' .. num(min(100, 2 * pen.st.tint)) .. '!paper'
  pen:put(Pen.BACK, '\\tnface[' .. chain(pen.st.sty.mark, fill, n.sty.tensor) .. ']{' .. path .. '--cycle}')
  pen:text({ x, y }, SIDE[n.look.label or 'inside'], n.text, { style = n.sty.label })
end

-- ---------------------------------------------------------------- lines and braces
-- a cut across the wires, or an arrow from one site to another
function write.line(pen, n)
  local st, frame = pen.st, pen.frame
  local a, b = frame:point(n.from), frame:point(n.to)
  local wide = abs(b[1] - a[1]) >= abs(b[2] - a[2])
  local up = n.look.label == 'above' or n.look.label == 'left'
  local extend = n.look.arrow and 0 or tonumber(n.look.extend) or frame.size / 2 + st.leg
  local d = unit { b[1] - a[1], b[2] - a[2] }
  if d[1] == 0 and d[2] == 0 then d = { 0, 1 } end
  a = { a[1] - extend * d[1], a[2] - extend * d[2] }
  b = { b[1] + extend * d[1], b[2] + extend * d[2] }
  stroke(pen, line_style(pen, n), G.polyline { a, b })
  local p = (a[2] > b[2]) == up and a or b         -- the text stands at one end, or along the line
  if wide then p = { (a[1] + b[1]) / 2, a[2] } end
  pen:text(p, up and SIDE.above or SIDE.below, n.text, { style = text_style(n) })
end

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

-- a brace or a double arrow along one side of a range of sites, clear of what stands there
local function beside_range(pen, n)
  local kind = n.look.mark
  local _, b = L.contour(pen.frame, n, 0)
  local wide = b[3] - b[1] >= b[4] - b[2]
  local side = SIDE[n.look.label or wide and 'below' or 'right']
  if side[1] ~= 0 and side[2] ~= 0 or side == SIDE.inside then side = wide and SIDE.below or SIDE.right end
  wide = side[1] == 0
  local h, s = kind == 'brace' and .3 or .05, side[1] + side[2]
  local base = wide and (s > 0 and b[4] or b[2]) or (s > 0 and b[3] or b[1])
  local from, len = wide and b[1] or b[2], wide and b[3] - b[1] or b[4] - b[2]
  local off = pen:slide(function(t)
    local v1, v2 = base + s * t, base + s * (t + h)
    v1, v2 = min(v1, v2), max(v1, v2)
    return { wide and { from, v1, from + len, v2 } or { v1, from, v2, from + len } }
  end, .16, .08)
  local function P(t, v)
    v = base + s * (off + v)
    return wide and { from + t, v } or { v, from + t }
  end
  local path = kind == 'brace' and brace(P, len, h) or G.polyline { P(0, 0), P(len, 0) }
  stroke(pen, line_style(pen, n), path)
  beside(pen, P(len / 2, h), side, n.text, { style = text_style(n) })
end
write.brace, write.span = beside_range, beside_range

-- ---------------------------------------------------------------- badges
-- a small number on a wire or at the corner of a tensor
function write.badge(pen, n)
  for _, t in ipairs(n.on) do
    local aim = Notes.aim(pen, t)
    local b, tint = aim.box, Pen.colour(n.look.tint) or 'ink'
    local style = chain('fill=' .. tint, n.sty.label)
    pen:put(Pen.FRONT, '\\tnbadge[' .. style .. ']{' .. num(b[3]) .. '}{' .. num(b[4]) .. '}{' .. n.text .. '}')
  end
end

-- ---------------------------------------------------------------- notes with a line
-- the thing a note speaks about:  .box on paper, and the .node or the .leg
function Notes.aim(pen, target)
  local n = target.node
  if not target.word then return { box = Pen.box(n), node = n } end
  for _, l in ipairs(n.legs) do if l.word == target.word or l.port == target.word then
    local far = l.to and l.to.p or l.e or l.p
    local p = { (l.p[1] + far[1]) / 2, (l.p[2] + far[2]) / 2 }
    if type(l.curve) == 'table' then p = G.curve_at(l.curve, .5) end
    return { box = { p[1], p[2], p[1], p[2] }, leg = l }
  end end
  S.fail('the tensor  %s  has no leg  %s', S.key(n.label or {}), target.word)
end

-- positions as close as possible to the wishes with at least .6em between the texts
local function spread(wish, width)
  local blocks, before = {}, 0                     -- texts that touch move as one block
  for k = 1, #wish do
    if k > 1 then before = before + (width[k - 1] + width[k]) / 2 + .6 end
    local b = { sum = wish[k] - before, count = 1, first = k, shift = { [k] = before } }
    while #blocks > 0 and blocks[#blocks].sum / blocks[#blocks].count > b.sum / b.count do
      local a = table.remove(blocks)
      for i, x in pairs(b.shift) do a.shift[i] = x end
      a.sum, a.count = a.sum + b.sum, a.count + b.count
      b = a
    end
    blocks[#blocks + 1] = b
  end
  local at = {}
  for _, b in ipairs(blocks) do for k, x in pairs(b.shift) do at[k] = b.sum / b.count + x end end
  return at
end

-- the points beside which the texts of several notes stand, all on one line
local function line_up(pen, notes, side)
  local i = side[1] == 0 and 1 or 2                -- the axis along the line
  local s = side[3 - i]
  local wish, width, edge, tall = {}, {}, -math.huge, { h = 0, d = 0 }
  for k, note in ipairs(notes) do
    local m = pen:size(note.text)
    tall.h, tall.d = max(tall.h, m.h), max(tall.d, m.d)
    for _, aim in ipairs(note.aims) do
      wish[k] = (wish[k] or 0) + (aim.box[i] + aim.box[i + 2]) / 2 / #note.aims
      edge = max(edge, s * (s > 0 and aim.box[5 - i] or aim.box[3 - i]))
    end
    width[k] = i == 1 and m.w or m.h + m.d
  end
  local at = spread(wish, width)
  local function place(t)
    local points, boxes = {}, {}
    for k, note in ipairs(notes) do
      local p, m = {}, pen:size(note.text)
      p[i], p[3 - i] = at[k], s * (edge + t)
      points[k] = p
      boxes[k] = Pen.spot(p, side, i == 1 and { w = m.w, h = tall.h, d = tall.d } or m, 0)
    end
    return boxes, points
  end
  local off = pen:slide(place, 0, .1)
  local boxes, points = place(off)
  return boxes, points, tall
end

-- the lines from a text to its thing: from three points of its inner side to three points of
-- the thing, best where they cross little and lean little
local function leaders(box, side, aim)
  local b, out = aim.box, {}
  local cx, cy = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
  local function clamp(x, lo, hi) return max(min(lo, (lo + hi) / 2), min(max(hi, (lo + hi) / 2), x)) end
  for _, f in ipairs(aim.node and { 0, .3, -.3 } or { 0 }) do
    local q = { cx + (side[1] == 0 and f * (b[3] - b[1]) or 0), cy + (side[2] == 0 and f * (b[4] - b[2]) or 0) }
    for _, g in ipairs { 0, .6, -.6 } do
      local p = side[1] == 0 and { clamp(q[1] + g, box[1] + .15, box[3] - .15), side[2] > 0 and box[2] - .1 or box[4] + .1 }
        or { side[1] > 0 and box[1] - .1 or box[3] + .1, clamp(q[2] + g, box[2] + .1, box[4] - .1) }
      out[#out + 1] = { q, p }
    end
  end
  return out
end

local function cost(pen, c, aim)
  local sum = .35 * min(abs(c[1][1] - c[2][1]), abs(c[1][2] - c[2][2]))
  for _, n in ipairs(pen.net.nodes) do
    local b = Pen.box(n)
    if n ~= aim.node and n.w > 0 and G.segment_meets(c[1], c[2], b[1], b[2], b[3], b[4]) then sum = sum + 3 end
  end
  for _, w in ipairs(pen:lines()) do
    local own = aim.leg and (w.leg == aim.leg or w.leg == aim.leg.to)
    if not own and G.segments_cross(c[1], c[2], w[1], w[2]) then sum = sum + 1 end
  end
  for _, t in ipairs(pen.texts) do
    if G.segment_meets(c[1], c[2], t[1], t[2], t[3], t[4]) then sum = sum + 3 end
  end
  return sum
end

local function best_leader(pen, box, side, aim)
  local best, least = nil, math.huge
  for _, c in ipairs(leaders(box, side, aim)) do
    if aim.node then c = G.leave(c, aim.node, pen.st.corner) end
    local x = cost(pen, c, aim)
    if x < least then best, least = c, x end
  end
  return best, least
end

-- the side on which a note crosses least and stands nearest
local function choose_side(pen, note)
  local best, least = 'above', math.huge
  for k, side in ipairs { 'above', 'below', 'right', 'left' } do
    local boxes = line_up(pen, { note }, SIDE[side])
    local sum = .1 * k
    for _, aim in ipairs(note.aims) do
      local c, x = best_leader(pen, boxes[1], SIDE[side], aim)
      sum = sum + x + .4 * (abs(c[1][1] - c[2][1]) + abs(c[1][2] - c[2][2]))
    end
    if sum < least then best, least = side, sum end
  end
  return best
end

local function write_notes(pen, notes, side)
  local i = side[1] == 0 and 1 or 2
  local function key(n) return n.aims[1].box[i] + n.aims[1].box[i + 2] end
  table.sort(notes, function(a, b) return key(a) < key(b) end)
  local boxes, points, tall = line_up(pen, notes, side)
  for k, note in ipairs(notes) do
    for _, aim in ipairs(note.aims) do
      local c = best_leader(pen, boxes[k], side, aim)
      local long = abs(c[1][1] - c[2][1]) + abs(c[1][2] - c[2][2]) > .45
      if long or #note.aims > 1 then stroke(pen, chain(aim.leg and 'tnpoint' or 'tnleader', note.line), G.polyline(c)) end
    end
  end
  for k, note in ipairs(notes) do
    local room = i == 1 and { w = pen:size(note.text).w, h = tall.h, d = tall.d } or nil
    pen:text(points[k], side, note.text, { style = note.style, room = room, hang = i == 1 })
  end
end

local function notes_with_lines(pen, marks)
  local by_side = {}
  for _, n in ipairs(marks) do
    local tint = Pen.colour(n.look.tint)
    local note = { text = n.text, aims = {}, style = text_style(n), line = chain(tint and 'color=' .. tint, n.sty.tensor) }
    for k, t in ipairs(n.on) do note.aims[k] = Notes.aim(pen, t) end
    local side = SIDE[n.look.label] and n.look.label or choose_side(pen, note)
    by_side[side] = by_side[side] or {}
    table.insert(by_side[side], note)
  end
  for _, side in ipairs { 'above', 'below', 'left', 'right' } do
    if by_side[side] then write_notes(pen, by_side[side], SIDE[side]) end
  end
end

-- ---------------------------------------------------------------- names and cuts
-- the name of a string stands at its beginning, or outside a closed one
local function string_name(pen, s)
  if s.look.label == 'none' or not s.path[1] then return end
  local how, first = { style = 'text=' .. s.look.tint }, s.path[1].enter
  if first and first.outer == 'start' and first.e then
    return pen:text(first.e, Pen.straighten(first.d), s.text, how)
  end
  local a, b = s.path[1].leave, s.path[2] and s.path[2].enter
  if not (a and b and a.p and b.p) then return end
  local d = unit { a.d[1] + b.d[1], a.d[2] + b.d[2] }
  if d[1] == 0 and d[2] == 0 then d = { -a.d[2], a.d[1] } end
  local q = .2 * math.sqrt((a.p[1] - b.p[1]) ^ 2 + (a.p[2] - b.p[2]) ^ 2)
  local p = { (a.p[1] + b.p[1]) / 2 + d[1] * q, (a.p[2] + b.p[2]) / 2 + d[2] * q }
  pen:text(p, Pen.straighten(d), s.text, how)
end

-- cut=2.5:D, 3.5  a dashed line between two columns, its text below
local function cuts(pen)
  local net, st, frame = pen.net, pen.st, pen.frame
  local X, rows = frame.R[1], frame.R[frame.V]
  for _, c in ipairs(S.list(net.opt.cut or '')) do
    local kv = S.split(c, ':', 2)
    local at = S.value(kv[1], {})
    local x, i = X.at(at), floor(at)
    if X.room(i) and X.room(i + 1) then
      x = (X.at(i) + X.room(i) / 2 + X.at(i + 1) - X.room(i + 1) / 2) / 2
    end
    local reach = frame.size / 2 + st.leg
    local foot = { x, rows.at(rows.first) - reach }
    stroke(pen, 'red, dashes', G.polyline { { x, rows.at(rows.last) + reach }, foot })
    pen:text(foot, SIDE.below, S.trim(kv[2] or ''))
  end
end

-- title={...} above and caption={...} below the whole picture
local function headings(pen)
  local opt = pen.net.opt
  if not opt.title and not opt.caption then return end
  local b = pen:extent()
  local x = (b[1] + b[3]) / 2
  pen:text({ x, b[4] + .15 }, SIDE.above, opt.title, { hang = true })
  pen:text({ x, b[2] - .15 }, SIDE.below, opt.caption, { hang = true })
end

function Notes.write(pen)
  local net, pointing = pen.net, {}
  for _, n in ipairs(net.marks) do
    if n.look.label == 'none' then n.text = '' end
    if n.look.mark == 'note' then pointing[#pointing + 1] = n else write[n.look.mark](pen, n) end
  end
  for _, s in ipairs(net.strings) do string_name(pen, s) end
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and n.look.note then beside(pen, { n.x, n.y + n.h / 2 }, SIDE.above, n.look.note) end
  end
  cuts(pen)
  notes_with_lines(pen, pointing)
  headings(pen)
end

return Notes
