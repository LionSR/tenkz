-- tenkz2, paths: wires on paper.
--
-- A path is a list of pieces, one behind the other.  A piece is a line { p, q } or a cubic
-- { p, c, d, q }  with two control points.
local G = require_tenkz 'geometry'
local Path = {}
Path.__index = Path
local max, min, abs, sqrt = math.max, math.min, math.abs, math.sqrt
local pt, unit = G.pt, G.unit

function Path.new(pieces) return setmetatable(pieces, Path) end
local path = Path.new

-- ---------------------------------------------------------------- pieces
local function piece_at(c, t)
  local s = 1 - t
  if #c == 2 then return { s * c[1][1] + t * c[2][1], s * c[1][2] + t * c[2][2] } end
  local a, b, g, e = s ^ 3, 3 * s * s * t, 3 * s * t * t, t ^ 3
  return {
    a * c[1][1] + b * c[2][1] + g * c[3][1] + e * c[4][1],
    a * c[1][2] + b * c[2][2] + g * c[3][2] + e * c[4][2],
  }
end

local function turned(c)
  local out = {}
  for i = #c, 1, -1 do out[#out + 1] = c[i] end
  return out
end

local function mix(p, q, t) return { p[1] + t * (q[1] - p[1]), p[2] + t * (q[2] - p[2]) } end
-- the part from 0 to t
local function beginning(c, t)
  if #c == 2 then return { c[1], mix(c[1], c[2], t) } end
  local a, b, g = mix(c[1], c[2], t), mix(c[2], c[3], t), mix(c[3], c[4], t)
  local d, e = mix(a, b, t), mix(b, g, t)
  return { c[1], a, d, mix(d, e, t) }
end

-- the part from t to 1
local function ending(c, t) return turned(beginning(turned(c), 1 - t)) end

local function distance(p, q) return sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2) end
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

-- a smooth curve through some points, parallel at each to the line between its neighbours
function Path.smooth(points, closed)
  local n, out = #points, {}
  local function at(i) return closed and points[(i - 1) % n + 1] or points[max(1, min(n, i))] end
  local function slope(i)
    local p, q = at(i - 1), at(i + 1)
    return { (q[1] - p[1]) / 6, (q[2] - p[2]) / 6 }
  end
  for i = 1, closed and n or n - 1 do
    local p, q, d, e = at(i), at(i + 1), slope(i), slope(i + 1)
    out[i] = { p, { p[1] + d[1], p[2] + d[2] }, { q[1] - e[1], q[2] - e[2] }, q }
  end
  return path(out)
end

-- the line through some points with round corners
local ROUND, K = 1.3, .5523
function Path.rounded(points, closed)
  local n, out = #points, {}
  local function at(i) return points[(i - 1) % n + 1] end
  -- the point on the way from corner i to corner j where the arc at i ends
  local function foot(i, j)
    if not closed and (i == 1 or i == n) then return at(i) end
    local d = distance(at(i), at(j))
    return d > 0 and mix(at(i), at(j), min(ROUND, d / 2) / d) or at(i)
  end
  for i = 1, closed and n or n - 1 do
    local p, q = foot(i, i + 1), foot(i + 1, i)
    if distance(p, q) > 1e-3 then out[#out + 1] = { p, q } end
    if closed or i + 1 < n then
      local r, c = foot(i + 1, i + 2), at(i + 1)
      out[#out + 1] = { q, mix(q, c, K), mix(r, c, K), r }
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

-- The wire from p, leaving along d, to q, leaving along e.  Nothing for two equal points,
-- unless e.loop says that the wire is a loop.
function Path.connect(p, d, q, e, plain)
  local dist = distance(p, q)
  if dist < 1e-3 then
    if not e.loop then return nil end
    return path { { p, { p[1] + 4 * d[1], p[2] + 4 * d[2] }, { q[1] + 4 * e[1], q[2] + 4 * e[2] }, q } }
  end
  local u = unit { q[1] - p[1], q[2] - p[2] }
  local back = { -u[1], -u[2] }
  if plain or follows(d, u) and follows(e, back) then return path { { p, q } } end
  if d[1] == 0 and d[2] == 0 then d = u end
  if e[1] == 0 and e[2] == 0 then e = back end
  local h = pull(dist, u, d, e)
  return path { { p, { p[1] + h * d[1], p[2] + h * d[2] }, { q[1] + h * e[1], q[2] + h * e[2] }, q } }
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

function Path:at(t)
  local i, s = locate(self, t)
  return piece_at(self[i], s)
end

function Path:tangent(t)
  local i, s = locate(self, t)
  local a, b = piece_at(self[i], max(0, s - .01)), piece_at(self[i], min(1, s + .01))
  return unit { b[1] - a[1], b[2] - a[2] }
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

function Path:join(other)
  local out = { table.unpack(self) }
  return path(table.move(other, 1, #other, #out + 1, out))
end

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

-- ---------------------------------------------------------------- crossings
-- A place on a path is a number: the parameter t on piece i is  i - 1 + t .
local function split(self, x)
  local i = max(1, min(#self, math.floor(x) + 1))
  return i, x - i + 1
end

function Path:point(x)
  local i, t = split(self, x)
  return piece_at(self[i], t)
end

function Path:heading(x)
  local i, t = split(self, x)
  local a, b = piece_at(self[i], max(0, t - .01)), piece_at(self[i], min(1, t + .01))
  return unit { b[1] - a[1], b[2] - a[2] }
end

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
  if s >= 0 and s < 1 and t >= 0 and t < 1 then return s, t end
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
  for i, a in ipairs(first) do for k = itself and i + 2 or 1, #second do
    local b = second[k]
    local s, t = cross(a[1], a[2], b[1], b[2])
    if s then out[#out + 1] = { a.at + s * a.width, b.at + t * b.width } end
  end end
  return out
end

-- what is left of a path without the gaps around some places
function Path:without(places, gap)
  if #places == 0 then return { self } end
  local out, from = {}, 0
  local function keep(to)
    if to - from < 1e-6 then return end
    local i, s = split(self, from)
    out[#out + 1] = between(self, i, s, split(self, to))
  end
  table.sort(places)
  for _, x in ipairs(places) do
    keep(walk(self, x, -gap))
    from = max(from, walk(self, x, gap))
  end
  keep(#self)
  return out
end

-- ---------------------------------------------------------------- TikZ
function Path:tikz()
  local out = { pt(self:first()) }
  for _, c in ipairs(self) do
    if #c == 2 then out[#out + 1] = '--' .. pt(c[2])
    else out[#out + 1] = '..controls' .. pt(c[2]) .. 'and' .. pt(c[3]) .. '..' .. pt(c[4]) end
  end
  return table.concat(out)
end

return Path
