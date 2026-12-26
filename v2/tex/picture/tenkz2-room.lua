-- tenkz2, room: how far apart the sites of a picture must be so that every text and every point
-- has its place.
--
-- With the step s a thing at the site p has its middle at  s p + off .  Two things are clear of
-- each other from some step on, and so is a name of the edges of its face; the least step for all
-- of them is a maximum of quotients.
--
--   thing   .x .y        its place with steps of one
--           .off         what lies between this place and its middle, in em
--           .w .h        its size
--           .beside      it is the name of a wire or of a tensor, beside it: it keeps clear of other
--                        texts, but tensors do not move for it
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local M = require_tenkz 'measure'
local Pen = require_tenkz 'pen'
local Room = {}
local max, min, abs, huge = math.max, math.min, math.abs, math.huge
local CLOSE = .2                                   -- things closer than this, in steps, are meant to touch

-- From the middle of a tensor to the letter beside it, in the corner of a face around  middle .
function Room.letter(corner, middle, tensor)
  local u, r = G.unit { middle[1] - corner[1], middle[2] - corner[2] }, tensor.w / 2 + M.text.letter
  return { r * u[1], r * u[2] }
end

-- ---------------------------------------------------------------- the step that a pair needs
-- in one direction, d steps apart
local function clear(d, off, size)
  if abs(d) < Space.EPS then return huge end
  return (size - (d > 0 and off or -off)) / abs(d)
end

local function step_between(a, b, air)
  local x, y = b.x - a.x, b.y - a.y
  if max(abs(x), abs(y)) < CLOSE then return 0 end
  return min(clear(x, b.off[1] - a.off[1], (a.w + b.w) / 2 + air),
             clear(y, b.off[2] - a.off[2], (a.h + b.h) / 2 + air))
end

-- The names that stand side by side above or below one row, those of open legs and those of tensors apart:
-- { x, off, w } is a name of the width w that is  off  beside the middle of the column x.
local function rows_of_names(nodes, V, sizes)
  local rows = {}
  local function add(kind, n, up, at, m)
    local row = ('%s %s %g'):format(kind, up and 'above' or 'below', up and n.hi[V] or n.lo[V])
    local x = n.lo[1] == n.hi[1] and n.lo[1] or at
    rows[row] = rows[row] or {}
    table.insert(rows[row], { x = x, off = (at - x) * n.w, w = m.w })
  end
  for _, n in ipairs(nodes) do
    for _, l in ipairs(n.legs) do
      local m = not l.to and abs(l.dir[V]) > Space.EPS and sizes['S' .. (l.label or '')]
      if m then add('leg', n, l.dir[V] > 0, Space.place(l)[1], m) end
    end
    local m = (n.beside == 'above' or n.beside == 'below') and sizes['T' .. n.text]
    if m then add('tensor', n, n.beside == 'above', Space.middle(n)[1], m) end
  end
  return rows
end

-- Returns a list of { x, y, far }: the columns x and y must be at least this far apart for their names.
function Room.beside_names(nodes, V, sizes)
  local needs = {}
  for _, row in pairs(rows_of_names(nodes, V, sizes)) do
    table.sort(row, function(a, b) return a.x < b.x or a.x == b.x and a.off < b.off end)
    for i = 2, #row do
      local a, b = row[i - 1], row[i]
      if b.x > a.x then needs[#needs + 1] = { a.x, b.x, a.off - b.off + (a.w + b.w) / 2 + M.text.air } end
    end
  end
  return needs
end

-- the closest two points are at least this far apart
local function step_of_points(points)
  local closest = huge
  for i, a in ipairs(points) do for j = i + 1, #points do
    local far = (a.x - points[j].x) ^ 2 + (a.y - points[j].y) ^ 2
    if far > CLOSE ^ 2 then closest = min(closest, far) end
  end end
  return M.point / math.sqrt(closest)
end

-- An edge of a solid is as long as two points are apart; on paper the axis from front to back is
-- shorter than the others.  A wire with more stops may be a curve, whose parts are short.
local function step_of_edges(net, on_paper)
  local shortest = huge
  local function edge(p, q)
    local a, b = on_paper(p), on_paper(q)
    local far = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
    if far > Space.EPS then shortest = min(shortest, far) end
  end
  for _, m in ipairs(net.remarks) do
    for i = 2, #(m.corners or {}) do edge(m.corners[i - 1], m.corners[i]) end
  end
  for _, line in ipairs(net.drawn) do
    if #line.stops == 2 then edge(line.stops[1].p, line.stops[2].p) end
  end
  return M.point / shortest
end

-- a text stands inside a polygon, around its middle
local function step_inside(corners, middle, text)
  local least = 0
  for i, p in ipairs(corners) do
    local q = corners[i % #corners + 1]
    local u = G.unit { q[2] - p[2], p[1] - q[1] }
    local far = abs(u[1] * (p[1] - middle[1]) + u[2] * (p[2] - middle[2]))
    if far > Space.EPS then
      least = max(least, (abs(u[1]) * text.w / 2 + abs(u[2]) * text.h / 2 + M.text.air) / far)
    end
  end
  return least
end

-- ---------------------------------------------------------------- the texts of a picture
-- A letter in every corner of a face, and its name.  The letters of one face are farther apart
-- than those around one point.
local function of_face(mark, on_paper, measured, texts)
  local corners, middle = {}, { 0, 0 }
  for i, p in ipairs(mark.corners) do
    local q = on_paper(p)
    corners[i], middle = q, { middle[1] + q[1] / #mark.corners, middle[2] + q[2] / #mark.corners }
  end
  for i, letter in ipairs(mark.corner_texts or {}) do
    local t = measured('S', letter, corners[i], Room.letter(corners[i], middle, mark.at[i]))
    if t then
      t.w = t.w + M.text.letter
      texts[#texts + 1] = t
    end
  end
  local name = measured('S', mark.text, middle)
  if not name or #corners < 3 or mark.look.label then return 0 end
  texts[#texts + 1] = name
  return step_inside(corners, middle, name)
end

-- the name of a straight wire stands beside its middle, between the tensors at its ends
local function of_wire(line, on_paper, measured, texts)
  if #line.stops ~= 2 then return 0 end
  local a, b = line.stops[1], line.stops[2]
  local p, q = on_paper(a.p), on_paper(b.p)
  local name = measured('S', line.text, { (p[1] + q[1]) / 2, (p[2] + q[2]) / 2 })
  if not name then return 0 end
  texts[#texts + 1], name.beside = name, true
  local x, y = abs(p[1] - q[1]), abs(p[2] - q[2])
  local far = math.sqrt(x ^ 2 + y ^ 2)
  if far < Space.EPS or not (a.node and b.node) then return 0 end
  return ((a.node.w + b.node.w) / 2 + (x * name.w + y * name.h) / far) / far
end

-- the name of a tensor that stands on a given side of it
local function of_tensor(n, p, measured, texts)
  local name = n.beside and n.beside ~= 'auto' and measured('T', n.text, p)
  if not name then return end
  local side = Pen.side(n.beside)
  name.off = { side[1] * ((n.w + name.w) / 2 + M.text.label), side[2] * ((n.h + name.h) / 2 + M.text.label) }
  texts[#texts + 1], name.beside = name, true
end

-- The least step for a network whose texts are measured;  on_paper  is where a site is with steps
-- of one.
function Room.least_step(net, sizes, on_paper, solid)
  local texts, points, tensors, least = {}, {}, {}, solid and step_of_edges(net, on_paper) or 0
  local function measured(style, text, p, off)
    local m = sizes[style .. (text or '')]
    return m and { x = p[1], y = p[2], off = off or { 0, 0 }, w = m.w, h = m.h + m.d }
  end
  for _, m in ipairs(net.remarks) do
    if m.look.remark == 'text' and not m.look.label then
      texts[#texts + 1] = measured('T', m.text, on_paper(Space.middle(m)))
    elseif m.look.remark == 'face' and m.corners then
      least = max(least, of_face(m, on_paper, measured, texts))
    end
  end
  for _, line in ipairs(net.drawn) do least = max(least, of_wire(line, on_paper, measured, texts)) end
  for _, n in ipairs(net.nodes) do if n.w > 0 then
    local p = on_paper(n.middle)
    local thing = { x = p[1], y = p[2], off = { 0, 0 }, w = n.w, h = n.h }
    points[#points + 1] = thing
    of_tensor(n, p, measured, texts)
    local one_site = n.kind == 'tensor' and Space.same(n.lo, n.hi)
    if one_site and n.class == 'label' then tensors[#tensors + 1] = thing end
  end end
  for i, a in ipairs(texts) do
    for j = i + 1, #texts do least = max(least, step_between(a, texts[j], M.text.air)) end
    for _, b in ipairs(a.beside and {} or points) do least = max(least, step_between(a, b, M.text.air)) end
  end
  for i, a in ipairs(tensors) do
    for j = i + 1, #tensors do least = max(least, step_between(a, tensors[j], M.text.apart)) end
  end
  return max(least, step_of_points(points))
end

return Room
