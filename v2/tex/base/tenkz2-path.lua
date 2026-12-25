-- tenkz2, paths: the way of a wire, on paper or in the plane of a picture.
--
-- A path is a list of pieces, one behind the other.  A piece is a line { p, q } or a cubic
-- { p, c, d, q }  with two control points.  A point may have a third coordinate, which is
-- carried along: a height above the plane.
--
-- A place on a path is a number: the parameter t on piece i is  i - 1 + t .
local G = require_tenkz 'geometry'
local Path = {}
Path.__index = Path
local max, min, abs, sqrt = math.max, math.min, math.abs, math.sqrt
local pt, unit = G.pt, G.unit

-- a path from pieces, each a list of points: two for a line, four for a cubic
function Path.new(pieces) return setmetatable(pieces, Path) end
local path = Path.new

-- ---------------------------------------------------------------- pieces
-- the sum of the points of a list with some weights
local function sum_of(points, weights)
  local out = {}
  for k = 1, #points[1] do
    local x = 0
    for i, p in ipairs(points) do x = x + weights[i] * p[k] end
    out[k] = x
  end
  return out
end

local function piece_at(c, t)
  local s = 1 - t
  return sum_of(c, #c == 2 and { s, t } or { s ^ 3, 3 * s * s * t, 3 * s * t * t, t ^ 3 })
end

local function turned(c)
  local out = {}
  for i = #c, 1, -1 do out[#out + 1] = c[i] end
  return out
end

local function mix(p, q, t) return sum_of({ p, q }, { 1 - t, t }) end
-- the part from 0 to t
local function beginning(c, t)
  if #c == 2 then return { c[1], mix(c[1], c[2], t) } end
  local a, b, g = mix(c[1], c[2], t), mix(c[2], c[3], t), mix(c[3], c[4], t)
  local d, e = mix(a, b, t), mix(b, g, t)
  return { c[1], a, d, mix(d, e, t) }
end

-- the part from t to 1
local function ending(c, t) return turned(beginning(turned(c), 1 - t)) end

-- the point at the distance t from p along d, at the same height
local function ahead(p, d, t) return { p[1] + t * d[1], p[2] + t * d[2], p[3] } end

local function distance(p, q)
  return sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + ((p[3] or 0) - (q[3] or 0)) ^ 2)
end
local function length(c)
  local sum = 0
  for i = 1, #c - 1 do sum = sum + distance(c[i], c[i + 1]) end
  return sum
end

-- ---------------------------------------------------------------- making paths
-- the line through some points
function Path.line(points)
  local out = {}
  for i = 1, #points - 1 do out[i] = { points[i], points[i + 1] } end
  return path(out)
end

-- A smooth curve through some points, parallel at each to the line between its neighbours.  The curve
-- through points of a circle is this circle.
function Path.smooth(points, closed)
  local n, out = #points, {}
  local function at(i) return closed and points[(i - 1) % n + 1] or points[max(1, min(n, i))] end
  -- the control point beside point i, toward its neighbour behind (1) or before it (-1): for an arc whose
  -- tangent has the angle f with its chord, at the distance  chord / (3 cos^2(f/2))
  local function beside(i, side)
    local p, q, along = at(i), at(i + side), sum_of({ at(i + 1), at(i - 1) }, { side, -side })
    local chord, long = distance(p, q), distance(at(i + 1), at(i - 1))
    if chord * long < 1e-9 then return p end
    local cos = 0
    for k = 1, #p do cos = cos + along[k] * (q[k] - p[k]) / (chord * long) end
    return sum_of({ p, along }, { 1, 2 * chord / (3 * long * (1 + max(0, cos))) })
  end
  for i = 1, closed and n or n - 1 do out[i] = { at(i), beside(i, 1), beside(i + 1, -1), at(i + 1) } end
  return path(out)
end

local K = .5523                                    -- of a cubic that is nearly a quarter of a circle
-- Straight pieces that meet at an angle are joined by arcs that begin at the distance r from
-- the corner, or halfway to the next corner if that is nearer.
function Path:rounded(r)
  local n, out = #self, {}
  local closed = n > 1 and distance(self:first(), self:last()) < 1e-3
  local function behind(i) return i < n and i + 1 or closed and 1 or nil end
  local corner = {}
  for i, c in ipairs(self) do
    local d = self[behind(i)]
    corner[i] = d and #c == 2 and #d == 2 and distance(c[1], c[2]) > 1e-3 and distance(d[1], d[2]) > 1e-3
  end
  local function before(i) return i > 1 and i - 1 or closed and n or nil end
  local function foot(i)                           -- as a fraction of piece i
    local len = distance(self[i][1], self[i][2])
    return min(r, corner[i] and corner[before(i)] and len / 2 or len) / len
  end
  for i, c in ipairs(self) do
    local from = corner[before(i)] and foot(i) or 0
    local to = corner[i] and 1 - foot(i) or 1
    if to - from > 1e-6 then
      out[#out + 1] = #c == 2 and { mix(c[1], c[2], from), mix(c[1], c[2], to) } or c
    end
    if corner[i] then
      local p, q = mix(c[1], c[2], to), mix(c[2], self[behind(i)][2], foot(behind(i)))
      out[#out + 1] = { p, mix(p, c[2], K), mix(q, c[2], K), q }
    end
  end
  return path(out)
end

-- how far the control points stand from the ends of a wire of this length with these directions
local function pull(dist, u, d, e)
  local ahead, along = d[1] * u[1] + d[2] * u[2], d[1] * e[1] + d[2] * e[2]
  if along < -.999 and ahead > .05 then return max(dist * .5 * ahead, .25 * dist) end
  local angle = math.acos(max(-1, min(1, -along)))         -- through which the wire turns
  local h = dist / (3 * math.cos(angle / 4) ^ 2)           -- so that it is near an arc of a circle
  return e.loop and max(h, 2.4) or h
end

-- does the direction v point along the unit vector u, or nowhere?
local function follows(v, u)
  local nowhere = v[1] == 0 and v[2] == 0
  return nowhere or abs(v[1] * u[2] - v[2] * u[1]) < .02 and v[1] * u[1] + v[2] * u[2] > -.5
end

-- from p in the direction d and back to q: half a circle, or flatter to be no deeper than told
function Path.arch(p, d, q, depth)
  local h = min(distance(p, q) / 2, depth) * 4 / 3
  return path { { p, ahead(p, d, h), ahead(q, d, h), q } }
end

-- the directions in which a wire leaves p and arrives at q if it is bent by this angle
function Path.bent(p, q, angle)
  local u = unit { q[1] - p[1], q[2] - p[2] }
  local c, s = math.cos(math.rad(angle)), math.sin(math.rad(angle))
  return { c * u[1] - s * u[2], s * u[1] + c * u[2] }, { -c * u[1] - s * u[2], s * u[1] - c * u[2] }
end

-- The wire from p, leaving along d, to q, leaving along e.  Nothing for two equal points,
-- unless e.loop says that the wire is a loop.
function Path.connect(p, d, q, e, plain)
  local dist = distance(p, q)
  if dist < 1e-3 then
    if not e.loop then return nil end
    return path { { p, ahead(p, d, 4), ahead(q, e, 4), q } }
  end
  local u = unit { q[1] - p[1], q[2] - p[2] }
  local back = { -u[1], -u[2] }
  if plain or follows(d, u) and follows(e, back) then return path { { p, q } } end
  if d[1] == 0 and d[2] == 0 then d = u end
  if e[1] == 0 and e[2] == 0 then e = back end
  local h = pull(dist, u, d, e)
  return path { { p, ahead(p, d, h), ahead(q, e, h), q } }
end

-- ---------------------------------------------------------------- parts of a path
function Path:reversed()
  local out = {}
  for i = #self, 1, -1 do out[#out + 1] = turned(self[i]) end
  return path(out)
end

-- the last parameter at which the piece is inside the tensor
local STEPS = 48
local function last_inside(c, n, corner)
  local function inside(t) return G.contains(n, piece_at(c, t), corner) end
  local last
  for i = 0, STEPS do if inside(i / STEPS) then last = i / STEPS end end
  if not last or last >= 1 then return last end
  local a, b = last, last + 1 / STEPS
  for _ = 1, 12 do
    local m = (a + b) / 2
    if inside(m) then a = m else b = m end
  end
  return a
end

-- the part outside the tensor in which the path begins
function Path:leave(n, corner)
  if not n or not n.def and not n.loops or n.bend or n.w == 0 then return self end
  for i, c in ipairs(self) do
    local t = last_inside(c, n, corner)
    if not t then return i == 1 and self or path { table.unpack(self, i) } end
    if t < 1 then return path { ending(c, t), table.unpack(self, i + 1) } end
  end
  return self
end

-- ---------------------------------------------------------------- places on a path
function Path:length()
  local total = 0
  for _, c in ipairs(self) do total = total + length(c) end
  return total
end

-- the number of the piece at the fraction t of the length, and the parameter there
local function locate(self, t)
  if #self == 1 then return 1, t end
  local left = t * self:length()
  for i, c in ipairs(self) do
    local l = length(c)
    if left <= l and l > 0 then return i, left / l end
    left = left - l
  end
  return #self, 1
end

-- the point at the share t of the length, and the direction there
function Path:at(t)
  local i, s = locate(self, t)
  return piece_at(self[i], s)
end

-- the place at the fraction t of the length
function Path:place(t)
  local i, s = locate(self, t)
  return i - 1 + s
end

-- from the parameter s of piece i to the parameter t of piece j
local function between(self, i, s, j, t)
  if i == j then return path { ending(beginning(self[i], t), t > 0 and s / t or 0) } end
  local out = { ending(self[i], s), table.unpack(self, i + 1, j - 1) }
  out[#out + 1] = beginning(self[j], t)
  return path(out)
end

-- the part between two fractions of the length
function Path:part(from, to)
  local i, s = locate(self, from)
  return between(self, i, s, locate(self, to))
end

local function split(self, x)
  local i = max(1, min(#self, math.floor(x) + 1))
  return i, x - i + 1
end

-- the same at the place  x = i + t , with  0 <= t <= 1  on the piece i
function Path:point(x)
  local i, t = split(self, x)
  return piece_at(self[i], t)
end

local function heading_at(c, t)
  local a, b = piece_at(c, max(0, t - .01)), piece_at(c, min(1, t + .01))
  return unit { b[1] - a[1], b[2] - a[2] }
end
-- the direction at a place
function Path:heading(x)
  local i, t = split(self, x)
  return heading_at(self[i], t)
end

-- the direction at the share t of the length
function Path:tangent(t)
  local i, s = locate(self, t)
  return heading_at(self[i], s)
end

-- the part between two places
function Path:slice(x, y)
  local i, s = split(self, x)
  local j, t = split(self, y)
  if j > i and t < 1e-9 then j, t = j - 1, 1 end   -- a place between two pieces ends the first one
  if j > i and s > 1 - 1e-9 then i, s = i + 1, 0 end
  return between(self, i, s, j, t)
end

-- the fraction of the length at which a place is
function Path:fraction(x)
  local whole = self:length()
  return x > 0 and whole > 0 and self:slice(0, x):length() / whole or 0
end

-- this path and then the other one, which begins where it ends
function Path:join(other)
  local out = { table.unpack(self) }
  return path(table.move(other, 1, #other, #out + 1, out))
end

-- its two ends
function Path:first() return self[1][1] end
function Path:last() local c = self[#self]; return c[#c] end

-- the path as straight segments { p, q }
function Path:segments()
  local out = {}
  for _, c in ipairs(self) do
    local steps, p = #c == 2 and 1 or 8, c[1]
    for i = 1, steps do
      local q = piece_at(c, i / steps)
      out[#out + 1] = { p, q }
      p = q
    end
  end
  return out
end

-- a rectangle { x1, y1, x2, y2 } around the path
function Path:bounds()
  local points = {}
  for _, c in ipairs(self) do table.move(c, 1, #c, #points + 1, points) end
  return G.bounds(points)
end

-- ---------------------------------------------------------------- crossings
-- the place at the distance d along the path behind x, or before it if d is negative
local STEP = 1 / 64
local function walk(self, x, d)
  local step, left, p = d < 0 and -STEP or STEP, abs(d), self:point(x)
  while left > 0 do
    local y = max(0, min(#self, x + step))
    if y == x then return x end
    local q = self:point(y)
    local moved = distance(p, q)
    if moved >= left then return x + (y - x) * left / moved end
    x, p, left = y, q, left - moved
  end
  return x
end

-- is the place farther than d from both ends?
function Path:is_inner(x, d)
  return walk(self, x, -d) > 0 and walk(self, x, d) < #self
end

-- the places where two straight pieces p-q and a-b cross, as parameters
local function cross(p, q, a, b)
  local u, v, w = { q[1] - p[1], q[2] - p[2] }, { b[1] - a[1], b[2] - a[2] }, { a[1] - p[1], a[2] - p[2] }
  local det = u[1] * v[2] - u[2] * v[1]
  if abs(det) < 1e-9 then return nil end
  local s, t = (w[1] * v[2] - w[2] * v[1]) / det, (w[1] * u[2] - w[2] * u[1]) / det
  local e = 1e-9
  if s > -e and s < 1 + e and t > -e and t < 1 + e then return s, t end
end

local FINE = 16
local function fine(self)
  local out = {}
  for i, c in ipairs(self) do
    local steps, p = #c == 2 and 1 or FINE, c[1]
    for k = 1, steps do
      local q = piece_at(c, k / steps)
      out[#out + 1] = { p, q, at = i - 1 + (k - 1) / steps, width = 1 / steps }
      p = q
    end
  end
  return out
end

-- where two paths cross, as pairs of places; with itself, each crossing once
function Path:crossings(other, itself)
  local out, first, second = {}, fine(self), fine(other)
  local function add(x, y)                         -- a corner is on two pieces
    for _, c in ipairs(out) do if abs(c[1] - x) < 1e-6 and abs(c[2] - y) < 1e-6 then return end end
    out[#out + 1] = { x, y }
  end
  for i, a in ipairs(first) do for k = itself and i + 2 or 1, #second do
    local b = second[k]
    local s, t = cross(a[1], a[2], b[1], b[2])
    if s then add(a.at + s * a.width, b.at + t * b.width) end
  end end
  return out
end

-- the place at which the path runs through a point, if it does
function Path:through(p)
  local reach = 1 / FINE
  local best, least = nil, 1e-4
  for _, s in ipairs(fine(self)) do
    local u, v = sum_of({ s[2], s[1] }, { 1, -1 }), sum_of({ p, s[1] }, { 1, -1 })
    local len = distance(s[1], s[2])
    local t = len > 0 and (u[1] * v[1] + u[2] * v[2]) / len ^ 2 or 0
    if t > -reach and t < 1 + reach then
      t = max(0, min(1, t))
      local d = distance(mix(s[1], s[2], t), p)
      if d < least then best, least = s.at + t * s.width, d end
    end
  end
  return best
end

-- what is left of a path without the gaps  { place, how far it reaches to either side }
function Path:without(gaps)
  if #gaps == 0 then return { self } end
  local out, from = {}, 0
  table.sort(gaps, function(a, b) return a[1] < b[1] end)
  local function keep(to) if to - from > 1e-6 then out[#out + 1] = self:slice(from, to) end end
  for _, g in ipairs(gaps) do
    keep(walk(self, g[1], -g[2]))
    from = max(from, walk(self, g[1], g[2]))
  end
  keep(#self)
  return out
end

-- ---------------------------------------------------------------- TikZ
function Path:tikz()
  local out = { pt(self:first()) }
  for _, c in ipairs(self) do
    if #c == 2 then out[#out + 1] = distance(c[1], c[2]) > 1e-3 and '--' .. pt(c[2]) or nil
    else out[#out + 1] = '..controls' .. pt(c[2]) .. 'and' .. pt(c[3]) .. '..' .. pt(c[4]) end
  end
  return table.concat(out)
end

return Path
