-- tenkz2, routes: what a line meets on its way through the network.
--
--   \along (.5,1.5), (3.5,1.5), A      by points between the tensors, to a tensor
--   \along A.up, B.up, cycle           across the wires at these legs
--   \along (.5,.5)..(3.5,2.5)          once around a rectangle
--   \around A..B                       around the tensors of a box, across all that leave it
--   \along A, over, (3,2), under, B    over or under everything up to the next stop
--
-- A line goes straight from each stop to the next one and crosses every wire in between.  It
-- stops there, unless it passes over or under the wire.
--
--   stop   as in  line , and
--          .leg .t            it crosses the wire at this leg                     (see onwire)
--          .dir               the direction of the line there, if it goes straight on
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Path = require_tenkz 'path'
local Refer = require_tenkz 'refer'
local Way = require_tenkz 'way'
local Line = require_tenkz 'line'
local M = require_tenkz 'measure'
local Route = {}
local EPS, abs, max, min = Space.EPS, math.abs, math.max, math.min
local add, sub = Space.add, Space.sub

-- the part of the line from p along u that lies in a box, as two fractions; nothing if none does
local function within(p, u, box)
  local first, last = -math.huge, math.huge
  for a = 1, 3 do
    local lo, hi = box.lo[a] - EPS, box.hi[a] + EPS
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
-- every wire once, as { leg =, path = }
local function wires_of(net)
  local list, seen = {}, {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if not seen[l] and l.outer ~= true then
      seen[l] = true
      if l.to then seen[l.to] = true end
      local path = Way.path(net.V, l)
      if path then list[#list + 1] = { leg = l, path = path } end
    end
  end end
  return list
end

-- does the wire stop a line at the place x, because it does not pass over or under it?
local function is_met(w, x)
  local stretch = Way.stretch(w.leg, math.floor(x) + 1)
  return not (stretch and stretch.pass)
end

-- the wires crossed on the way from the stop a to the stop b, in order
local function crossed(net, wires, a, b)
  local V, found, u = net.V, {}, sub(b.p, a.p)
  local way = Path.line { Way.to_plane(V, a.p), Way.to_plane(V, b.p) }
  for _, w in ipairs(wires) do if w.leg ~= a.leg and w.leg ~= b.leg then
    for _, c in ipairs(way:crossings(w.path)) do
      local p = way:point(c[1])
      local level = abs(p[3] - w.path:point(c[2])[3]) < EPS
      if c[1] > EPS and c[1] < 1 - EPS and level and is_met(w, c[2]) then
        local t = min(1 - M.margin, max(M.margin, w.path:fraction(c[2])))
        found[#found + 1] = { leg = w.leg, t = t, dir = u, p = Way.to_site(V, p), at = c[1] }
      end
    end
  end end
  table.sort(found, function(c, d) return c.at < d.at end)
  local out = {}
  for _, c in ipairs(found) do                     -- a wire cell begins where a wire ends
    local last = out[#out]
    if not last or c.at - last.at > EPS then out[#out + 1] = c end
  end
  return out
end

-- a tensor that stands in the way from the stop a to the stop b
local function in_the_way(net, a, b)
  local u = sub(b.p, a.p)
  for _, n in ipairs(net.nodes) do if n.type and not Space.covers(n, a.p) and not Space.covers(n, b.p) then
    local first, last = within(a.p, u, n)
    if first and last > 0 and first < 1 then return n end
  end end
end

-- Add what is crossed on the way from one stop to the next.  Between two legs the line may go
-- around a tensor; otherwise there must be room for it.
local function fill(net, stops, name)
  local wires, way = wires_of(net), { cyclic = stops.cyclic }
  for i, a in ipairs(stops) do
    way[#way + 1] = a
    local _, after = Line.beside(stops, i)
    local b = not a.pass and after
    local n = b and in_the_way(net, a, b)
    if n and not (a.leg and b.leg) then
      S.fail('%s runs into the tensor at (%g,%g); let it pass between tensors, or end there',
        name, n.middle[1], n.middle[net.V])
    end
    if b and not n then
      local found = crossed(net, wires, a, b)
      table.move(found, 1, #found, #way + 1, way)
    end
  end
  return way
end

-- ---------------------------------------------------------------- what was written
-- the wire that runs through a site
local function wire_at(net, wires, p)
  local q = Way.to_plane(net.V, p)
  for _, w in ipairs(wires) do
    local x = w.path:through(q)
    if x and x > EPS and x < #w.path - EPS and is_met(w, x) then return w.leg end
  end
end

local function middle_of(net, l) return Way.to_site(net.V, Way.path(net.V, l):at(.5)) end

-- the stops that one reference stands for
local function stops_at(net, wires, t)
  if t.word or t.leg then
    local list = {}
    for i, l in ipairs(Refer.legs(t)) do list[i] = { leg = l, p = middle_of(net, l), pass = t.pass } end
    return list
  elseif not t.node then
    local l = wire_at(net, wires, t.p)
    if l then t.leg, t.p = l, middle_of(net, l) end
  end
  return { t }
end

-- a line that passes over a wire on both sides of it does not stop there
local function lift(stops)
  for i, c in ipairs(stops) do
    local before, after = Line.beside(stops, i)
    local free = (not before or before.pass) and (not after or c.pass)
    if free and (before or after) then c.leg = nil end
  end
end

-- The stops of a line that goes along a list of references; pass is what holds where nothing
-- else is said.
function Route.along(net, list, name, pass)
  local wires, stops = wires_of(net), {}
  local written = Line.stops(net, list, pass)
  stops.cyclic = written.cyclic
  for _, t in ipairs(written) do
    for _, c in ipairs(stops_at(net, wires, t)) do stops[#stops + 1] = c end
  end
  lift(stops)
  return fill(net, stops, name)
end

-- clockwise from below left, across every leg that leaves the box
function Route.around(net, box, pass)
  local V, way = net.V, { cyclic = true }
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
