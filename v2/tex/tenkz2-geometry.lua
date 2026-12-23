-- tenkz2, plane geometry: outlines of shapes and unions of boxes, curves and where they
-- leave a shape.  Pure functions of numbers; a shape is a record with x, y, w, h.
local S = require_tenkz 'syntax'
local G = {}
local max, min, abs, sqrt, floor = math.max, math.min, math.abs, math.sqrt, math.floor

function G.num(x) local s = string.format('%.3f', x):gsub('0+$', ''):gsub('%.$', ''); return s == '-0' and '0' or s end
local num = G.num
function G.pt(p) return '(' .. num(p[1]) .. ',' .. num(p[2]) .. ')' end
local pt = G.pt
function G.unit(d) local n = sqrt(d[1] ^ 2 + d[2] ^ 2); if n < 1e-9 then return { 0, 0 } end; return { d[1] / n, d[2] / n } end
local unit = G.unit

-- ---------------------------------------------------------------- outlines
function G.polygon(def, w, h)
  local out = {}
  for i, p in ipairs(def.points) do out[i] = S.point(p, { w = w, h = h }) end
  return out
end
function G.inside_polygon(q, x, y)
  local ins, j = false, #q
  for i = 1, #q do
    if (q[i][2] > y) ~= (q[j][2] > y) and x < (q[j][1] - q[i][1]) * (y - q[i][2]) / (q[j][2] - q[i][2]) + q[i][1] then ins = not ins end
    j = i
  end
  return ins
end
function G.middle(q)                            -- the centre of mass of a polygon
  local a, x, y, j = 0, 0, 0, #q
  for i = 1, #q do
    local c = q[j][1] * q[i][2] - q[i][1] * q[j][2]
    a = a + c; x = x + c * (q[j][1] + q[i][1]); y = y + c * (q[j][2] + q[i][2]); j = i
  end
  return x / (3 * a), y / (3 * a)
end
-- is the point (x,y) of the paper inside the tensor?
function G.contains(n, x, y, corner)
  if n.loops then
    local ins = false
    for _, q in ipairs(n.loops) do if G.inside_polygon(q, x, y) then ins = not ins end end
    return ins
  end
  x, y = x - n.x, y - n.y
  if n.turn then local a, b, c, d = table.unpack(n.turn); local det = a * d - b * c; x, y = (d * x - c * y) / det, (a * y - b * x) / det end
  if n.points then return G.inside_polygon(n.points, x, y) end
  local a, b = n.w / 2, n.h / 2
  if n.def.outline == 'ellipse' then return (x / a) ^ 2 + (y / b) ^ 2 <= 1 end
  local r = n.def.outline == 'round' and min(a, b) or min(a, b, n.class == 'label' and corner or 0)
  x, y = max(0, abs(x) - a + r), max(0, abs(y) - b + r)
  return x * x + y * y <= r * r + 1e-9
end
-- a curve is a line {p, q} or a cubic {p, c, d, q}
function G.curve_at(c, t)
  local s = 1 - t
  if #c == 2 then return { s * c[1][1] + t * c[2][1], s * c[1][2] + t * c[2][2] } end
  local a, b, g, e = s ^ 3, 3 * s * s * t, 3 * s * t * t, t ^ 3
  return { a * c[1][1] + b * c[2][1] + g * c[3][1] + e * c[4][1], a * c[1][2] + b * c[2][2] + g * c[3][2] + e * c[4][2] }
end
local function mix(p, q, t) return { p[1] + t * (q[1] - p[1]), p[2] + t * (q[2] - p[2]) } end
local function head_of(c, t)                        -- the part of a curve from 0 to t
  if #c == 2 then return { c[1], mix(c[1], c[2], t) } end
  local a, b, g = mix(c[1], c[2], t), mix(c[2], c[3], t), mix(c[3], c[4], t)
  local d, e = mix(a, b, t), mix(b, g, t)
  return { c[1], a, d, mix(d, e, t) }
end
function G.reversed(c) local out = {}; for i = #c, 1, -1 do out[#out + 1] = c[i] end; return out end
-- the part of a curve outside the tensor in which it begins
function G.leave(c, n, corner)
  if not n or not n.def and not n.loops or n.bend or n.w == 0 then return c end
  local last
  for i = 0, 48 do local p = G.curve_at(c, i / 48); if G.contains(n, p[1], p[2], corner) then last = i / 48 end end
  if not last or last >= 1 then return c end
  local a, b = last, last + 1 / 48
  for _ = 1, 12 do local m = (a + b) / 2; local p = G.curve_at(c, m); if G.contains(n, p[1], p[2], corner) then a = m else b = m end end
  return G.reversed(head_of(G.reversed(c), 1 - a))
end

-- ---------------------------------------------------------------- curves
-- the curve from p (leaving along d) to q (leaving along e); near an arc of a circle
function G.connect(p, d, q, e, plain)
  local dx, dy = q[1] - p[1], q[2] - p[2]
  local dist = sqrt(dx * dx + dy * dy)
  if dist < 1e-3 then
    if not e.loop then return end                   -- a loop at one tensor
    return { p, { p[1] + 4 * d[1], p[2] + 4 * d[2] }, { q[1] + 4 * e[1], q[2] + 4 * e[2] }, q }
  end
  local u = { dx / dist, dy / dist }
  local function along(v, s) return v[1] == 0 and v[2] == 0 or abs(v[1] * u[2] - v[2] * u[1]) < .02 and s * (v[1] * u[1] + v[2] * u[2]) > -.5 end
  if plain or along(d, 1) and along(e, -1) then return { p, q } end
  if d[1] == 0 and d[2] == 0 then d = { u[1], u[2] } end
  if e[1] == 0 and e[2] == 0 then e = { -u[1], -u[2] } end
  local h
  if d[1] * e[1] + d[2] * e[2] < -.999 and d[1] * u[1] + d[2] * u[2] > .05 then h = max(dist * .5 * (d[1] * u[1] + d[2] * u[2]), .25 * dist)
  else
    local c = -(d[1] * e[1] + d[2] * e[2])
    local th = math.acos(max(-1, min(1, c)))        -- the angle through which the wire turns
    h = dist / (3 * math.cos(th / 4) ^ 2)
    if e.loop then h = max(h, 2.4) end
  end
  return { p, { p[1] + h * d[1], p[2] + h * d[2] }, { q[1] + h * e[1], q[2] + h * e[2] }, q }
end
function G.path_of(c)
  if not c then return nil elseif type(c) == 'string' then return c
  elseif #c == 2 then return pt(c[1]) .. '--' .. pt(c[2]) end
  return pt(c[1]) .. '..controls' .. pt(c[2]) .. 'and' .. pt(c[3]) .. '..' .. pt(c[4])
end
function G.polyline(points)
  local out = {}
  for i, p in ipairs(points) do out[i] = pt(p) end
  return table.concat(out, '--')
end
function G.tangent(c) local a, b = G.curve_at(c, .49), G.curve_at(c, .51); return unit { b[1] - a[1], b[2] - a[2] } end

-- do the segments ab and cd cross?
function G.segments_cross(a, b, c, d)
  local function turn(p, q, r) return (q[1] - p[1]) * (r[2] - p[2]) - (q[2] - p[2]) * (r[1] - p[1]) end
  return turn(a, b, c) * turn(a, b, d) < -1e-9 and turn(c, d, a) * turn(c, d, b) < -1e-9
end

-- does the segment from a to b meet the rectangle?
function G.segment_meets(a, b, x1, y1, x2, y2)
  local s, t = 0, 1
  for i, r in ipairs { { x1, x2 }, { y1, y2 } } do
    local d = b[i] - a[i]
    if abs(d) < 1e-9 then if a[i] < r[1] or a[i] > r[2] then return false end
    else
      local p, q = (r[1] - a[i]) / d, (r[2] - a[i]) / d
      s, t = max(s, min(p, q)), min(t, max(p, q))
    end
  end
  return s < t
end

-- ---------------------------------------------------------------- unions of boxes
-- the outline of a union of boxes: rectangles of cells and of the gaps between them, traced
-- with the inside on the left; edge(k, side) is the coordinate of a side of line k
function G.outlines(covers, box, ex, ey, pad)
  local x1, x2, y1, y2 = box.lo[1], box.hi[1], box.lo[2], box.hi[2]
  local w, h = x2 - x1, y2 - y1
  local function full(i, j)                        -- even: a line, odd: the gap behind it
    if i < 0 or j < 0 or i > 2 * w or j > 2 * h then return false end
    for a = floor(i / 2), floor((i + 1) / 2) do for b = floor(j / 2), floor((j + 1) / 2) do
      if not covers(x1 + a, y1 + b) then return false end
    end end
    return true
  end
  local nextof = {}
  local function edge(a, b, c, d) nextof[a .. ',' .. b] = nextof[a .. ',' .. b] or {}; table.insert(nextof[a .. ',' .. b], { c, d }) end
  for i = 0, 2 * w do for j = 0, 2 * h do if full(i, j) then
    if not full(i, j - 1) then edge(i, j, i + 1, j) end
    if not full(i + 1, j) then edge(i + 1, j, i + 1, j + 1) end
    if not full(i, j + 1) then edge(i + 1, j + 1, i, j + 1) end
    if not full(i - 1, j) then edge(i, j + 1, i, j) end
  end end end
  local function X(i) return ex(x1 + floor(i / 2), i % 2 == 0 and -1 or 1) end
  local function Y(j) return ey(y1 + floor(j / 2), j % 2 == 0 and -1 or 1) end
  local loops = {}
  for i = 0, 2 * w + 1 do for j = 0, 2 * h + 1 do
    local start = nextof[i .. ',' .. j]
    while start and #start > 0 do
      local pts, p = {}, { i, j }
      repeat
        pts[#pts + 1] = p
        p = table.remove(nextof[p[1] .. ',' .. p[2]])
      until p[1] == i and p[2] == j
      local loop, n = {}, #pts
      for k = 1, n do
        local a, b, c = pts[(k - 2) % n + 1], pts[k], pts[k % n + 1]
        local ux, uy, vx, vy = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
        if ux ~= vx or uy ~= vy then loop[#loop + 1] = { X(b[1]) + pad * (uy + vy), Y(b[2]) - pad * (ux + vx) } end
      end
      loops[#loops + 1] = loop
    end
  end end
  return loops
end

return G
