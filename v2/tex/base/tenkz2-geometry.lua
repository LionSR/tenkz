-- tenkz2, plane geometry: numbers and points for TikZ, polygons, and what lies inside what.
-- A shape is a record with the middle x, y and the size w, h of a tensor (see layout).
local Number = require_tenkz 'number'
local G = {}
local max, min, abs, sqrt = math.max, math.min, math.abs, math.sqrt

-- ---------------------------------------------------------------- numbers and points
function G.num(x)
  local s = string.format('%.3f', x):gsub('0+$', ''):gsub('%.$', '')
  return s == '-0' and '0' or s
end
local num = G.num
-- a point as TikZ writes it
function G.pt(p) return '(' .. num(p[1]) .. ',' .. num(p[2]) .. ')' end
local pt = G.pt
-- and a line through some points
function G.polyline(points)
  local out = {}
  for i, p in ipairs(points) do out[i] = pt(p) end
  return table.concat(out, '--')
end

-- the direction of a vector; the vector 0 has none and stays
function G.unit(d)
  local n = sqrt(d[1] ^ 2 + d[2] ^ 2)
  return n < 1e-9 and { 0, 0 } or { d[1] / n, d[2] / n }
end

-- ---------------------------------------------------------------- polygons
-- the corners of a declared shape for a tensor of w by h
function G.polygon(def, w, h)
  local out = {}
  for i, p in ipairs(def.points) do out[i] = Number.point(p, { w = w, h = h }) end
  return out
end

-- is a point inside of a polygon; inside the outline of a tensor
function G.inside_polygon(q, x, y)
  local inside, a = false, q[#q]
  for _, b in ipairs(q) do
    local spans = (b[2] > y) ~= (a[2] > y)
    if spans and x < (a[1] - b[1]) * (y - b[2]) / (a[2] - b[2]) + b[1] then inside = not inside end
    a = b
  end
  return inside
end

-- the centre of mass
function G.middle(q)
  local area, x, y, a = 0, 0, 0, q[#q]
  for _, b in ipairs(q) do
    local c = a[1] * b[2] - b[1] * a[2]
    area, x, y = area + c, x + c * (a[1] + b[1]), y + c * (a[2] + b[2])
    a = b
  end
  return x / (3 * area), y / (3 * area)
end

-- Where some points, seen from their middle, stand in a polygon: in its middle, but moved to the left or to
-- the right if one of them would be outside.  Returns x, y and whether all are inside.
function G.place(q, points)
  local x, y = G.middle(q)
  local least, most = -math.huge, math.huge
  for _, p in ipairs(points) do
    local left, right, a = -math.huge, math.huge, q[#q]
    for _, b in ipairs(q) do                       -- the sides that this height crosses
      if (a[2] > y + p[2]) ~= (b[2] > y + p[2]) then
        local side = a[1] + (b[1] - a[1]) * (y + p[2] - a[2]) / (b[2] - a[2])
        if side < x then left = math.max(left, side) else right = math.min(right, side) end
      end
      a = b
    end
    if left == -math.huge or right == math.huge then return x, y, false end
    least, most = math.max(least, left - p[1]), math.min(most, right - p[1])
  end
  if least > most then return (least + most) / 2, y, false end
  return math.min(math.max(x, least), most), y, true
end

-- twice the area, positive if the corners run against the clock
local function turning(q)
  local area, a = 0, q[#q]
  for _, b in ipairs(q) do area, a = area + a[1] * b[2] - b[1] * a[2], b end
  return area
end

-- the polygon with every side moved outward by some distance; sharp corners are cut
function G.grown(q, by)
  local out, n = {}, #q
  if turning(q) < 0 then by = -by end
  for i, p in ipairs(q) do
    local a, b = q[(i - 2) % n + 1], q[i % n + 1]
    local u, v = G.unit { p[1] - a[1], p[2] - a[2] }, G.unit { b[1] - p[1], b[2] - p[2] }
    local straight = 1 + u[1] * v[1] + u[2] * v[2]
    if straight > .5 then
      local k = by / straight
      out[#out + 1] = { p[1] + k * (u[2] + v[2]), p[2] - k * (u[1] + v[1]) }
    else
      local k = abs(by)
      out[#out + 1] = { p[1] + by * u[2] + k * u[1], p[2] - by * u[1] + k * u[2] }
      out[#out + 1] = { p[1] + by * v[2] - k * v[1], p[2] - by * v[1] - k * v[2] }
    end
  end
  return out
end

-- the rectangle around some points:  { left, bottom, right, top }
function G.bounds(q)
  local b = { math.huge, math.huge, -math.huge, -math.huge }
  for _, p in ipairs(q) do
    b = { min(b[1], p[1]), min(b[2], p[2]), max(b[3], p[1]), max(b[4], p[2]) }
  end
  return b
end

-- ---------------------------------------------------------------- inside a tensor
-- a rectangle with corners of radius r; two half circles if r is half its height
local function in_box(n, x, y, corner)
  local a, b = n.w / 2, n.h / 2
  if n.def.outline == 'ellipse' then return (x / a) ^ 2 + (y / b) ^ 2 <= 1 end
  local r = min(a, b)
  if n.def.outline ~= 'round' then r = min(r, n.class == 'label' and corner or 0) end
  x, y = max(0, abs(x) - a + r), max(0, abs(y) - b + r)
  return x * x + y * y <= r * r + 1e-9
end

-- is a point inside of the outline of a tensor, whose corners are rounded so much
function G.contains(n, p, corner)
  if n.loops then
    local inside = false
    for _, q in ipairs(n.loops) do
      if G.inside_polygon(q, p[1], p[2]) then inside = not inside end
    end
    return inside
  end
  local x, y = p[1] - n.x, p[2] - n.y
  if n.turn then
    local a, b, c, d = table.unpack(n.turn)
    local det = a * d - b * c
    x, y = (d * x - c * y) / det, (a * y - b * x) / det
  end
  if n.points then return G.inside_polygon(n.points, x, y) end
  return in_box(n, x, y, corner)
end

-- do two rectangles, with some air between them, overlap?
function G.overlap(a, b, air)
  return a[1] < b[3] + air and b[1] < a[3] + air and a[2] < b[4] + air and b[2] < a[4] + air
end

-- the rectangle that holds a rectangle and a point
function G.around(a, p)
  return { min(a[1], p[1]), min(a[2], p[2]), max(a[3], p[1]), max(a[4], p[2]) }
end

-- ---------------------------------------------------------------- segments
function G.segments_cross(a, b, c, d)
  local function turn(p, q, r)
    return (q[1] - p[1]) * (r[2] - p[2]) - (q[2] - p[2]) * (r[1] - p[1])
  end
  return turn(a, b, c) * turn(a, b, d) < -1e-9 and turn(c, d, a) * turn(c, d, b) < -1e-9
end

-- the part of the segment from a to b that lies in the rectangle, as two numbers between 0 and 1
local function within(a, b, x1, y1, x2, y2)
  local s, t = 0, 1
  for i, r in ipairs { { x1, x2 }, { y1, y2 } } do
    local d = b[i] - a[i]
    if abs(d) < 1e-9 then
      if a[i] < r[1] or a[i] > r[2] then return end
    else
      local p, q = (r[1] - a[i]) / d, (r[2] - a[i]) / d
      s, t = max(s, min(p, q)), min(t, max(p, q))
    end
  end
  if s < t then return s, t end
end

-- does the segment from a to b meet the rectangle?
function G.segment_meets(a, b, x1, y1, x2, y2)
  return within(a, b, x1, y1, x2, y2) ~= nil
end

-- What is left of the segment from a to b outside of some rectangles and the air around them, as a list
-- of segments.
function G.segment_outside(a, b, boxes, air)
  local function at(t) return { a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]) } end
  local holes, out, from = {}, {}, 0
  for _, r in ipairs(boxes) do
    local s, t = within(a, b, r[1] - air, r[2] - air, r[3] + air, r[4] + air)
    if s then holes[#holes + 1] = { s, t } end
  end
  table.sort(holes, function(p, q) return p[1] < q[1] end)
  for _, hole in ipairs(holes) do
    if hole[1] > from then out[#out + 1] = { at(from), at(hole[1]) } end
    from = max(from, hole[2])
  end
  if from < 1 then out[#out + 1] = { at(from), at(1) } end
  return out
end

return G
