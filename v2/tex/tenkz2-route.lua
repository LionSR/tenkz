-- tenkz2, routes: a way through the network, from one place to the next, and what it meets.
--
--   \along (.5,1.5), (3.5,1.5), A      by points between the tensors, to a tensor
--   \along A.up, B.up, cycle           across the wires at these legs
--   \along (.5,.5)..(3.5,2.5)          once around a rectangle
--   \around A..B                       around the tensors of a box, across all that leave it
--   \along A, over, (3,2), under, B    over or under everything up to the next stop
--
-- A way goes straight from each stop to the next one and crosses every wire in between, unless
-- it passes over or under them.
--
--   way    a list of stops; .cyclic if the last one is joined to the first; .round if it has
--          no corners
--   stop   .p                 its place
--          .leg .t            it crosses the wire at this leg                     (see onwire)
--          .dir               the direction of the way there, if it goes straight on
--          .node              it is at a tensor
--                             neither: a point where the way may turn
--          .pass              over or under, up to the next stop
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Refer = require_tenkz 'refer'
local Route = {}
local EPS, abs, max, min = Space.EPS, math.abs, math.max, math.min
local add, sub = Space.add, Space.sub
local function dot(u, v) return u[1] * v[1] + u[2] * v[2] + u[3] * v[3] end

-- ---------------------------------------------------------------- two lines in space
-- where the line from p along u meets the one from a along v, as fractions of u and v
local function meeting(p, u, a, v)
  local uu, vv, uv, r = dot(u, u), dot(v, v), dot(u, v), sub(a, p)
  local det = uu * vv - uv * uv
  if det < EPS then return nil end
  local s, t = (dot(r, u) * vv - dot(r, v) * uv) / det, (dot(r, u) * uv - dot(r, v) * uu) / det
  if Space.distance(add(p, u, s), add(a, v, t)) < 1e-4 then return s, t end
end

-- the part of the line from p along u that lies in a box, as two fractions; nothing if none does
local function within(p, u, box)
  local first, last = -math.huge, math.huge
  for a = 1, 3 do
    local lo, hi = box.lo[a] - 1e-4, box.hi[a] + 1e-4
    if abs(u[a]) < EPS then
      if p[a] < lo or p[a] > hi then return nil end
    else
      local s, t = (lo - p[a]) / u[a], (hi - p[a]) / u[a]
      first, last = max(first, min(s, t)), min(last, max(s, t))
    end
  end
  if first <= last then return first, last end
end

-- ---------------------------------------------------------------- the wires of a network
-- Every wire as  { leg =, points }, a line through sites; an open one is a step long.
local function wires_of(net)
  local list, seen = {}, {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local m = l.to
    if not seen[l] and not l.string and l.outer ~= true and not Space.same(l.dir, { 0, 0, 0 }) then
      seen[l] = true
      if m then seen[m] = true end
      local w = { leg = l, Space.place(l) }
      if m and (l.via or m.via) then
        for _, p in ipairs(l.via or Space.backwards(m.via)) do w[#w + 1] = p end
      end
      w[#w + 1] = m and not l.wrap and Space.place(m) or add(w[1], l.dir)
      list[#list + 1] = w
    end
  end end
  return list
end

local function length(v) return math.sqrt(dot(v, v)) end

-- where the way from p along u crosses a wire, as pairs of fractions of the way and the wire
local function crossings(p, u, wire)
  local out, before, whole = {}, 0, 0
  for i = 1, #wire - 1 do whole = whole + length(sub(wire[i + 1], wire[i])) end
  for i = 1, #wire - 1 do
    local v = sub(wire[i + 1], wire[i])
    local s, t = meeting(p, u, wire[i], v)
    if s and t > -EPS and t < 1 + EPS then out[#out + 1] = { s, (before + t * length(v)) / whole } end
    before = before + length(v)
  end
  return out
end

-- ---------------------------------------------------------------- one straight piece
-- a tensor that stands in the way from the stop a to the stop b
local function in_the_way(net, a, b)
  local u = sub(b.p, a.p)
  for _, n in ipairs(net.nodes) do if n.type and not Space.covers(n, a.p) and not Space.covers(n, b.p) then
    local first, last = within(a.p, u, n)
    if first and last > 0 and first < 1 then return n end
  end end
end

-- the wires crossed between two stops, in order
local function crossed(wires, a, b)
  local found, u = {}, sub(b.p, a.p)
  for _, w in ipairs(wires) do if w.leg ~= a.leg and w.leg ~= b.leg then
    for _, c in ipairs(crossings(a.p, u, w)) do if c[1] > EPS and c[1] < 1 - EPS then
      local t = min(.98, max(.02, c[2]))
      found[#found + 1] = { leg = w.leg, t = t, dir = u, p = add(a.p, u, c[1]), at = c[1] }
    end end
  end end
  table.sort(found, function(c, d) return c.at < d.at end)
  local out = {}
  for _, c in ipairs(found) do                     -- a wire cell begins where a wire ends
    local last = out[#out]
    if not last or c.at - last.at > EPS then out[#out + 1] = c end
  end
  return out
end

-- Add what is crossed on the way from one stop to the next.  Between two legs the way may go
-- around a tensor; otherwise there must be room for it.
local function fill(net, stops, name)
  local wires, way = wires_of(net), { cyclic = stops.cyclic }
  for i, a in ipairs(stops) do
    way[#way + 1] = a
    local b = not a.pass and (stops[i + 1] or stops.cyclic and stops[1])
    local n = b and in_the_way(net, a, b)
    if n and not (a.leg and b.leg) then
      S.fail('%s runs into the tensor at (%g,%g); let it pass between tensors, or end there',
        name, n.middle[1], n.middle[net.V])
    end
    if b and not n then for _, c in ipairs(crossed(wires, a, b)) do way[#way + 1] = c end end
  end
  return way
end

-- ---------------------------------------------------------------- what was written
-- a point that lies on a wire crosses it
local function on_wire(wires, p)
  for _, w in ipairs(wires) do for i = 1, #w - 1 do
    local v = sub(w[i + 1], w[i])
    local t = dot(sub(p, w[i]), v) / dot(v, v)
    if t > EPS and t < 1 - EPS and Space.distance(add(w[i], v, t), p) < 1e-4 then return w.leg end
  end end
end

local function middle_of(l)
  local a = Space.place(l)
  return Space.add(a, sub(l.to and not l.wrap and Space.place(l.to) or Space.ahead(l), a), .5)
end

local function stops_at(net, wires, t)
  local list = {}
  if t.word or t.leg then
    for i, l in ipairs(Refer.legs(t)) do list[i] = { leg = l, p = middle_of(l) } end
  elseif t.node then list[1] = { node = t.node, p = t.is_point and t.site or t.middle }
  else
    local l = on_wire(wires, t.site)
    list[1] = l and { leg = l, p = middle_of(l) } or { p = t.site }
  end
  return list
end

-- a way that passes over a wire on both sides of it does not stop there
local function lift(stops)
  for i, c in ipairs(stops) do
    local before = stops[i - 1] or stops.cyclic and stops[#stops]
    local after = (i < #stops or stops.cyclic) and c
    local passes = before and before.pass or after and after.pass
    if passes and (not before or before.pass) and (not after or after.pass) then c.leg = nil end
  end
end

-- pass is what holds where nothing else is said
local PASS = { over = 'over', under = 'under' }
function Route.along(net, list, name, pass)
  local stops, wires = { cyclic = #list == 1 and list[1][2] ~= nil }, wires_of(net)
  for _, part in ipairs(list) do
    local word = not part[2] and part[1]
    if word == 'cycle' then stops.cyclic = true
    elseif PASS[word] then
      local last = stops[#stops] or S.fail('%s  stands between two stops of %s', word, name)
      last.pass = word
    else
      for _, t in ipairs(Refer.stops(net, { part })) do
        for _, c in ipairs(stops_at(net, wires, t)) do
          c.pass = pass
          stops[#stops + 1] = c
        end
      end
    end
  end
  lift(stops)
  return fill(net, stops, name)
end

-- clockwise from below left, across every leg that leaves the box
function Route.around(net, box, pass)
  local V, way = net.V, { cyclic = true, round = true }
  local function inside(n)
    for a = 1, 3 do if n.lo[a] < box.lo[a] - EPS or n.hi[a] > box.hi[a] + EPS then return false end end
    return true
  end
  local middle = Space.middle(box)
  for _, n in ipairs(net.nodes) do if inside(n) then for _, l in ipairs(n.legs) do
    local flat = abs(l.dir[1]) > EPS or abs(l.dir[V]) > EPS
    if flat and not (l.to and inside(l.to.node)) then
      local p = add(Space.place(l), l.dir, .5)
      local d = sub(p, middle)
      local angle = (224.9 - math.deg(math.atan(d[V], d[1]))) % 360
      way[#way + 1] = { leg = not pass and l or nil, pass = pass, p = p, angle = angle }
    end
  end end end
  table.sort(way, function(a, b) return a.angle < b.angle end)
  return way
end

return Route
