-- tenkz2, ways: where a wire runs between the sites.
--
-- A wire that was drawn on purpose has a way, which its two legs share:
--   way    .line          the line of which it is a piece                          (see line)
--          .from .back    the leg from which it is counted; the line runs toward this leg
--          .via           the sites in between; of a loop the control points of its curve
--          .stretch[i]    the i-th stretch from one of these sites to the next: .pass is over,
--                         under or nil, .number its place in the line
--          .smooth .closed .bend   a curve; one that comes back to its beginning; an angle
--          .loop          it leaves a tensor and comes back to it
--          .round         its corners are arcs of this radius
--          .end_at .text  the site of an open end, and what is written there
-- Every other wire goes straight from leg to leg.  A piece of a wire on which tensors stand
-- has a  .track  at each of its legs:
--   track  .path .skip    the part of the way of the whole wire, and how many stretches are left
--                         out before it                                            (see onwire)
--
-- The plane of a picture has the coordinates of columns and rows, and the height above it.
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Way = {}

-- a site as a point of the paper with its depth behind it, and back; V is the axis of the rows
function Way.to_plane(V, p) return { p[1], p[V], p[5 - V] } end
function Way.to_site(V, q)
  local p = { q[1] }
  p[V], p[5 - V] = q[2], q[3]
  return p
end

-- The curve of a way from p, leaving along d, to q, leaving along e;  map  takes its sites to
-- where p and q are.
function Way.curve(way, p, d, q, e, map, plain)
  if way and way.loop then
    return Path.new { { p, map(way.via[1]), map(way.via[2]), q } }
  elseif way and #way.via > 0 then
    local points = { p }
    for i, v in ipairs(way.via) do points[i + 1] = map(v) end
    if way.smooth and way.closed then return Path.smooth(points, true) end
    points[#points + 1] = q
    return way.smooth and Path.smooth(points) or Path.line(points)
  end
  if way and (way.bend or 0) ~= 0 then
    d, e = Path.bent(p, q, way.bend)
    plain = false
  end
  return Path.connect(p, d, q, e, plain)
end

-- the site at the other end of the wire that begins with a leg, whatever stands on it
function Way.far(l)
  local m, way = l.to, l.way
  if l.on then
    m = l.on.to
    if l ~= l.on.from then m, way = l.on.from, l.on.from.way end
  end
  if m and not l.wrap then return Space.place(m) end
  return way and way.end_at or Space.ahead(l)
end

-- the next site on the way of the wire that begins with a leg
function Way.next(l)
  local way = l.way
  if not way or #way.via == 0 then return Way.far(l) end
  return way.from == l and way.via[1] or way.via[#way.via]
end

local function middle(V, l) return Way.to_plane(V, Space.place(l)) end
local function direction(V, l) return G.unit { l.dir[1], l.dir[V] } end

-- the two ends of a wire that closes a period are far apart
local function halves(V, l, m)
  local function half(k) return { middle(V, k), Way.to_plane(V, Space.add(Space.place(k), k.dir, .5)) } end
  local a, b = half(l), half(m)
  return Path.new { a, { b[2], b[1] } }
end

-- The way in the plane of the wire at the leg l, from there to its other end; nothing if it
-- goes nowhere.  Second, how many of its stretches are left out.
function Way.path(V, l)
  local m, way = l.to, l.way
  if l.wrap then return halves(V, l, m), 0 end
  if l.track then return l.track.path, l.track.skip end
  if way and way.from ~= l then
    local path = Way.path(V, way.from)
    return path and path:reversed(), 0
  end
  local function map(p) return Way.to_plane(V, p) end
  local d = direction(V, l)
  return Way.curve(way, middle(V, l), d, map(Way.far(l)), m and direction(V, m) or { -d[1], -d[2] }, map), 0
end

-- the leg at which a wire begins on which tensors stand, or l itself
local function whole_of(l) return l.on and l.on.from or l end

-- the line of which the wire at the leg l is a piece, if it was drawn on purpose
function Way.line(l)
  local way = whole_of(l).way
  return way and way.line
end

-- does the line run away from the leg l, or toward it?  Nothing if there is no line.
function Way.runs(l)
  local whole = whole_of(l)
  local way = whole.way
  if not way then return nil end
  local away = way.from == whole
  if way.back then away = not away end
  if l.on then return l.along == away end
  return away
end

-- the i-th stretch of the wire at the leg l, counted from there
function Way.stretch(l, i)
  local whole = whole_of(l)
  local way = whole.way
  if not way then return nil end
  if l.wrap then return way.stretch[1] end         -- both of its halves
  if l.track then
    i = i + l.track.skip
    if not l.along then i = #way.stretch + 1 - i end
  end
  return way.stretch[way.from == whole and i or #way.stretch + 1 - i]
end

-- the leg on the other side of a piece of wire; a matrix in a cup stands on such a piece
function Way.across(l)
  local n = l.node
  if n.dots then return end
  if n.bend and n.kind == 'tensor' then return n.legs[l == n.legs[1] and 2 or 1] end
  for _, p in ipairs(n.pairs or {}) do
    if p[1] == l then return p[2] elseif p[2] == l then return p[1] end
  end
end

return Way
