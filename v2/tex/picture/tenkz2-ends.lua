-- tenkz2, ends: where legs begin and end on paper.
--
--   leg    .p .d             its foot and its direction on paper
--          .e                its end, if it is open
--          .inside           the foot is the middle of the tensor; the wire is cut at the outline
--          .fan .at_line     it leaves the middle of a small tensor for its own column
--          .course           the way of its piece of a wire with tensors on it
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Course = require_tenkz 'course'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Ends = {}
local EPS = Space.EPS
local max, min, abs, sqrt = math.max, math.min, math.abs, math.sqrt
local unit = G.unit

local function moved(p, d, t) return { p[1] + t * d[1], p[2] + t * d[2] } end

-- where the ray from p along d leaves the tensor, and how far that is from its middle
local function exit(frame, n, p, d)
  if n.w == 0 and n.h == 0 or d[1] == 0 and d[2] == 0 then return p end
  return Path.line({ p, moved(p, d, n.w + n.h) }):leave(n, frame.net.st.rounding):first()
end
-- a wire that runs through a whole site ends beside the tensors of its line
local function reach(frame, n, d)
  if n.wire and n.wide == 1 and n.tall == 1 and frame.flat then
    return (abs(d[1]) > abs(d[2]) and frame.R[1].room(n.lo[1]) or frame.R[frame.V].room(n.lo[frame.V])) / 2
  elseif not n.def then return 0 end
  local q = exit(frame, n, { n.x, n.y }, d)
  return sqrt((q[1] - n.x) ^ 2 + (q[2] - n.y) ^ 2)
end

-- ---------------------------------------------------------------- sliding
local function slack(l) return l.across and l.hi[l.across] - l.lo[l.across] or 0 end

-- Of two legs that may slide along their sides, the one with more freedom goes to the other, if that is
-- in front of its side.
local function slide(l)
  local m, a = l.to, l.across
  if not m or not a or slack(l) == 0 or l.node.centred then return end
  local more, there = slack(l) - slack(m), Space.place(m)[a]
  if there < l.lo[a] - EPS or there > l.hi[a] + EPS then return end
  local n, k = l.node, m.node
  local longer = n.hi[a] - n.lo[a] > k.hi[a] - k.lo[a] + EPS
  if more > EPS or more > -EPS and longer then l.at = there end
end

-- ---------------------------------------------------------------- the foot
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

-- The width or height on which the legs of a side are spread: of two tensors on one line, joined
-- by several wires, that of the smaller one, so that the wires are straight.  A tensor on a wire has
-- no place yet.
local function spread(l, x, w)
  local n, m = l.node, l.to and l.to.node
  local straight = m and m ~= n and m.x and l.to.across == l.across and abs(n[x] - m[x]) < EPS
  return straight and min(n[w], m[w]) or n[w]
end

-- On the side of a rectangle.  Along the side a leg stands in its own line, or, on a tensor
-- of one line, at the fraction of the side that its place says.
local function foot_on_side(frame, l, site)
  local n, V, q = l.node, frame.V, frame:point(site)
  local across = l.across and l.at and l.at - n.middle[l.across] or 0
  local p, from
  if abs(l.dir[1]) > EPS then
    local y = n.hi[V] > n.lo[V] and q[2] or n.y + across * spread(l, 'y', 'h')
    p = { n.x + l.d[1] * n.w / 2, n.centred and n.y or y }
    from = { n.x, p[2] }
  else
    p = { n.hi[1] > n.lo[1] and q[1] or n.x + across * spread(l, 'x', 'w'), n.y + l.d[2] * n.h / 2 }
    from = { p[1], n.y }
  end
  if n.def and n.class ~= 'dot' and not n.bend then return exit(frame, n, from, l.d) end
  return p
end

local function has_side(frame, l)
  local x, v = abs(l.dir[1]) > EPS, abs(l.dir[frame.V]) > EPS
  return frame.flat and not frame.free[1] and l.dir[frame.O] == 0 and x ~= v and not l.link
end

-- several legs of one site stand side by side
local function side_by_side(frame, l, p)
  local n, axis = l.node, { 0, 0, 0 }
  axis[l.across] = 1
  return moved(p, frame:toward(n.middle, axis), (l.at - n.middle[l.across]) * (l.across == 1 and n.w or n.h))
end

local function foot(frame, l)
  local n, site, V = l.node, Space.place(l), frame.V
  l.p, l.d = { n.x, n.y }, { 0, 0 }
  if l.free then
    l.inside = true
    return
  end
  l.d = frame:toward(site, l.dir)
  if n.floating then return end
  if n.look.fan then l.p = foot_of_fan(frame, l, site)
  elseif n.outline and frame:is_table() then l.p = foot_on_outline(frame, l, site)
  elseif has_side(frame, l) then l.p = foot_on_side(frame, l, site)
  elseif n.kind == 'wire' and n.curved then l.p = moved(l.p, l.d, frame.size / 2)
  else
    l.inside = true
    local large = not n.single and (n.hi[1] > n.lo[1] or n.hi[V] > n.lo[V])
    if n.kind == 'wire' or l.link then return end
    if large then l.p = frame:point(site) elseif l.across then l.p = side_by_side(frame, l, l.p) end
  end
end

-- ---------------------------------------------------------------- the end
local function end_of_fan(frame, l, len)
  local n, q = l.node, l.at_line
  local d, e = frame:toward(n.middle, l.dir), n.h / 2 + M.layer.fan * frame.size + len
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

local MARK = S.set '> < /'
-- the mark  > < /  that a style puts in the middle of its strand, and the style without it
function Ends.marked(style)
  if not (style and style:find '[></]') then return nil, style end
  local mark, rest = nil, {}
  for _, part in ipairs(S.list(style)) do
    if MARK[part] then mark = part else rest[#rest + 1] = part end
  end
  return mark, table.concat(rest, ',')
end

local function open_end(frame, l)
  local n, len = l.node, frame.net.st.leg
  if l.arrow or Ends.marked(l.style) then len = len + M.arrow end
  if l.on then len = max(len, frame:room_on(l.on)) end
  if l.fan then end_of_fan(frame, l, len)
  elseif l.inside or n.floating or not frame.flat then
    l.e = moved(l.p, l.d, reach(frame, n, l.d) + len)
  else end_beside(frame, l, len) end
end

-- behind the last line that passes over the leg l, or under it
local function go_past_lines(frame, l)
  local function far(p) return (p[1] - l.p[1]) * l.d[1] + (p[2] - l.p[2]) * l.d[2] end
  local len = far(l.e)
  for _, m in ipairs(l.piece and l.piece.met or {}) do
    len = max(len, far(frame:point(Way.to_site(frame.V, m.crossing.p))) + M.past_line)
  end
  l.e = moved(l.p, l.d, len)
end

-- Where an open leg ends; beyond the loops of a trace, if it crosses them.
local function find_end(frame, l)
  if type(l.outer) == 'string' then
    local site = l.way and l.way.end_at
    l.e = site and frame:point(site) or moved(l.p, l.d, M.past)
  else
    open_end(frame, l)
    if l.piece and l.piece.met and not l.fan then go_past_lines(frame, l) end
  end
  if frame:crosses_loops(l) then l.e = moved(l.e, l.d, M.past_loop) end
end

-- ---------------------------------------------------------------- tensors on wires
-- They stand on the way of the wire with equal gaps in between and divide it into pieces.
local function divide(frame, wire)
  local l, m = wire.from, wire.to
  if not m then find_end(frame, l) end
  local path = m and Course.between(frame, l, m) or Course.open(frame, l)
  local first, last, length = path:first(), path:last(), path:length()
  local level = abs(first[1] - last[1]) > abs(first[2] - last[2]) and 'w' or 'h'
  local gap = length
  for _, c in ipairs(wire) do gap = gap - c.tensor[level] end
  gap = gap / (#wire + 1)
  local done, place, before = 0, 0, l
  for _, c in ipairs(wire) do
    local n = c.tensor
    place = place + gap + n[level] / 2
    local t = place / length
    local u = path:tangent(t)
    n.x, n.y = table.unpack(path:at(t))
    for _, k in ipairs(n.legs) do foot(frame, k) end
    c.near.d, c.far.d = { -u[1], -u[2] }, u
    before.course = path:part(done, t)
    c.near.course = before.course:reversed()
    place, done, before = place + n[level] / 2, t, c.far
  end
  before.course = path:part(done, 1)
  if m then m.course = before.course:reversed() else before.e = l.e end
end

local function each_leg(net, visit)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do visit(l, n) end end
end

-- where the legs begin,  .p , and leave,  .d ; and the places of tensors that stand on wires
function Ends.find(net, frame)
  for _, line in ipairs(net.drawn) do
    local n = line.joint
    if n then n.x, n.y = table.unpack(frame:point(n.middle)) end
  end
  each_leg(net, slide)
  each_leg(net, function(l, n) if n.x then foot(frame, l) end end)
  for _, wire in ipairs(net.divided) do divide(frame, wire) end
  each_leg(net, function(l) if not (l.to or l.e) then find_end(frame, l) end end)
end

return Ends
