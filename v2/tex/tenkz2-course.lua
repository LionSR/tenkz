-- tenkz2, courses: the way of a wire on paper between the outlines of its two tensors, or from
-- a tensor to its open end.  Where the legs begin and end is said by  ends .
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Course = {}
local max, abs, unit = math.max, math.abs, G.unit

-- the part of a path outside the tensors at which it begins and ends
function Course.clip(frame, path, l, m)
  if not path then return nil end
  local corner = frame.net.st.corner
  path = path:leave(l.node, corner)
  return m and path:reversed():leave(m.node, corner):reversed() or path
end

local function facing_away(l, m)
  local x, y = m.p[1] - l.p[1], m.p[2] - l.p[2]
  return l.d[1] * m.d[1] + l.d[2] * m.d[2] < -.99 and l.d[1] * x + l.d[2] * y < 0
    and abs(l.d[1] * y - l.d[2] * x) < .02
end

-- the wire goes once around the tensors in between
local function around(l, m)
  local a, b, out = l.node, m.node, .32
  local upright = abs(l.d[2]) > .5
  local s = upright and { 1, 0 } or { 0, -1 }
  local off = upright and max(a.w, b.w) / 2 + .42 or max(a.h, b.h) / 2 + .42
  local function at(x, along, beside)
    return { x.p[1] + x.d[1] * along + s[1] * beside, x.p[2] + x.d[2] * along + s[2] * beside }
  end
  return Path.line { l.p, at(l, out, 0), at(l, out, off), at(m, out, off), at(m, out, 0), m.p }
end

-- both ends turn away from the straight line by an angle
local function bent(l, m, angle)
  local u = unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
  local c, s = math.cos(math.rad(angle)), math.sin(math.rad(angle))
  return { c * u[1] - s * u[2], s * u[1] + c * u[2] }, { -c * u[1] - s * u[2], s * u[1] - c * u[2] }
end

-- a wire through the corners that were given
local function routed(frame, l, last)
  local points = { l.p }
  for _, p in ipairs(l.via) do points[#points + 1] = frame:point(p) end
  points[#points + 1] = last
  return l.string and Path.rounded(points) or l.smooth and Path.smooth(points) or Path.line(points)
end

local function direct(frame, l, m)
  if l.via then return routed(frame, l, m.p) end
  if m.via then return routed(frame, m, l.p):reversed() end
  local d, e = l.d, m.d
  local plain = l.fan or m.fan or l.link or frame.solid and not l.string and not l.routed
  local bend = l.bend or m.bend and -m.bend
  if bend and bend ~= 0 then
    d, e = bent(l, m, bend)
    plain = false
  end
  if l.node == m.node then plain, e = false, { e[1], e[2], loop = true } end
  return Path.connect(l.p, d, m.p, e, plain)
end

-- from the leg l to the leg m, and whether the wire makes a detour around their tensors
function Course.between(frame, l, m)
  if l.course then return Course.clip(frame, l.course, l, m), false end
  local detour = not l.link and not l.via and not m.via and facing_away(l, m)
  return Course.clip(frame, detour and around(l, m) or direct(frame, l, m), l, m), detour
end

-- from the open leg l to its end
function Course.open(frame, l)
  local path = l.course or l.via and routed(frame, l, l.e)
    or Path.connect(l.p, l.d, l.e, { -l.d[1], -l.d[2] }, l.fan or l.port == 'wire')
  return Course.clip(frame, path, l)
end

return Course
