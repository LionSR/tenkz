-- tenkz2, ends: where legs begin and end on paper.
--
--   leg    .p .d             its foot and its direction on paper
--          .e                its end, if it is open
--          .inside           the foot is the middle of the tensor; the wire is cut at the outline
--          .fan .at_line     it leaves the middle of a small tensor for its own column
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Ends = {}
local EPS = Space.EPS
local max, abs, sqrt = math.max, math.abs, math.sqrt
local unit = G.unit

local function moved(p, d, t) return { p[1] + t * d[1], p[2] + t * d[2] } end

-- where the ray from p along d leaves the tensor, and how far that is from its middle
local function exit(frame, n, p, d)
  if n.w == 0 and n.h == 0 or d[1] == 0 and d[2] == 0 then return p end
  return Path.line({ p, moved(p, d, n.w + n.h) }):leave(n, frame.net.st.corner):first()
end
local function reach(frame, n, d)
  if not n.def then return 0 end
  local q = exit(frame, n, { n.x, n.y }, d)
  return sqrt((q[1] - n.x) ^ 2 + (q[2] - n.y) ^ 2)
end

-- ---------------------------------------------------------------- sliding
local function slack(l) return l.across and l.hi[l.across] - l.lo[l.across] or 0 end

-- of two legs that may slide along their sides, the one with more freedom goes to the other
local function slide(l)
  local m, a = l.to, l.across
  if not m or not a or slack(l) == 0 or l.node.centred then return end
  local more = slack(l) - slack(m)
  local n, k = l.node, m.node
  local longer = n.hi[a] - n.lo[a] > k.hi[a] - k.lo[a] + EPS
  if more > EPS or more > -EPS and longer then l.at = Space.place(m)[a] end
end

-- ---------------------------------------------------------------- the foot
local function is_nothing(d) return d[1] == 0 and d[2] == 0 and d[3] == 0 end

local function foot_of_fan(frame, l, site)
  local n = l.node
  l.fan, l.at_line = true, frame:point(site)
  if abs(l.lo[1] - n.lo[1]) < EPS and abs(l.hi[1] - n.hi[1]) < EPS then l.at_line[1] = n.x end
  return { n.x, n.y }
end

local function foot_on_outline(frame, l, site)
  local q, V, R = frame:point(site), frame.V, frame.R
  if abs(l.dir[1]) > EPS then
    return { R[1].at(site[1]) + l.d[1] * (R[1].room(site[1]) or frame.size) / 2, q[2] }
  end
  return { q[1], R[V].at(site[V]) + l.d[2] * (R[V].room(site[V]) or frame.size) / 2 }
end

-- On the side of a rectangle.  Along the side a leg stands in its own line, or, on a tensor
-- of one line, at the fraction of the side that its place says.
local function foot_on_side(frame, l, site)
  local n, V, q = l.node, frame.V, frame:point(site)
  local across = l.across and l.at and l.at - n.middle[l.across] or 0
  local p, from
  if abs(l.dir[1]) > EPS then
    local y = n.hi[V] > n.lo[V] and q[2] or n.y + across * n.h
    p = { n.x + l.d[1] * n.w / 2, n.centred and n.y or y }
    from = { n.x, p[2] }
  else
    p = { n.hi[1] > n.lo[1] and q[1] or n.x + across * n.w, n.y + l.d[2] * n.h / 2 }
    from = { p[1], n.y }
  end
  if n.def and n.class ~= 'dot' and not n.bend then return exit(frame, n, from, l.d) end
  return p
end

local function has_side(frame, l)
  local x, v = abs(l.dir[1]) > EPS, abs(l.dir[frame.V]) > EPS
  return frame.flat and not frame.free[1] and l.dir[frame.O] == 0 and x ~= v and not l.string and not l.link
end

local function foot(frame, l)
  local n, site, V = l.node, Space.place(l), frame.V
  l.p, l.d = { n.x, n.y }, { 0, 0 }
  if l.port == 'wire' then
    l.inside = true
    return
  end
  if not (l.string and is_nothing(l.dir)) then l.d = frame:toward(site, l.dir) end
  if n.crossing then return end
  if n.look.fan then l.p = foot_of_fan(frame, l, site)
  elseif n.outline and frame:is_table() then l.p = foot_on_outline(frame, l, site)
  elseif has_side(frame, l) then l.p = foot_on_side(frame, l, site)
  else
    l.inside = true
    local large = n.hi[1] > n.lo[1] or n.hi[V] > n.lo[V]
    if large and n.kind ~= 'wire' and not l.link and not l.string then l.p = frame:point(site) end
  end
end

-- ---------------------------------------------------------------- the end
local function end_of_fan(frame, l, len)
  local n, q = l.node, l.at_line
  local d, e = frame:toward(n.middle, l.dir), n.h / 2 + .6 * frame.size + len
  l.e = abs(d[2]) > abs(d[1]) and { q[1], n.y + d[2] * e } or { n.x + d[1] * e, q[2] }
  l.d = unit { l.e[1] - l.p[1], l.e[2] - l.p[2] }
end

-- the open legs of a row or column end side by side, behind its widest tensor
local function end_beside(frame, l, len)
  local n, V, p, d = l.node, frame.V, l.p, l.d
  local axis, k = 1, 1
  if abs(l.dir[1]) <= EPS then axis, k = V, 2 end
  local from = p[k] * d[k]
  if axis == 1 or not n.centred then
    local line = l.dir[axis] > 0 and n.hi[axis] or n.lo[axis]
    from = max(from, frame.R[axis].at(line) * d[k] + (frame.R[axis].room(line) or 0) / 2)
  end
  l.e = { p[1], p[2] }
  l.e[k] = (from + len) * d[k]
end

local function open_end(frame, l)
  local n, len = l.node, frame.net.st.leg
  if l.crossed then len = max(len, frame:room_on(l.crossed)) end
  if l.fan then end_of_fan(frame, l, len)
  elseif l.inside or n.crossing or frame.map then
    l.e = moved(l.p, l.d, (n.string and 0 or reach(frame, n, l.d)) + len)
  else end_beside(frame, l, len) end
end

-- ---------------------------------------------------------------- beads on wires
-- the part of the visible wire at which a tensor stands, with equal gaps between all on it
local function part(crossing, length)
  local w, i = crossing.wire, crossing.count
  if crossing.leg ~= w.from then i = #w + 1 - i end
  local taken, before = 0, 0
  for k, c in ipairs(w) do
    taken = taken + c.tensor.w
    if k < i then before = before + c.tensor.w end
  end
  local gap = (length - taken) / (#w + 1)
  local t = (before + i * gap + w[i].tensor.w / 2) / length
  return crossing.leg == w.from and t or 1 - t
end

local function bead(frame, n)
  local l, m = n.crossing.leg, n.crossing.far
  if not m then open_end(frame, l) end
  local function visible(k) return k.inside and moved(k.p, k.d, reach(frame, k.node, k.d)) or k.p end
  local a = visible(l)
  local b = m and (l.inside and visible(m) or m.p) or l.e
  local t = part(n.crossing, math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2))
  n.x, n.y = a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2])
  for _, k in ipairs(n.legs) do
    foot(frame, k)
    if k.word == l.word and not k.to then k.e = l.e end
  end
end

local function each_leg(net, visit)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do visit(l, n) end end
end

function Ends.find(net, frame)
  each_leg(net, slide)
  for _, n in ipairs(net.nodes) do if n.crossing then
    n.crossing.leg.crossed = n.crossing.wire
    if n.crossing.far then n.crossing.far.crossed = n.crossing.wire end
  end end
  each_leg(net, function(l, n) if not n.crossing then foot(frame, l) end end)
  for _, n in ipairs(net.nodes) do if n.crossing then bead(frame, n) end end
  each_leg(net, function(l)
    if l.to or l.e then return
    elseif type(l.outer) == 'string' then
      l.e = l.end_at and frame:point(l.end_at) or moved(l.p, l.d, .8)
    else open_end(frame, l) end
  end)
end

return Ends
