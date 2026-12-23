-- tenkz2, courses: the way of a wire on paper between the outlines of its two tensors, or from
-- a tensor to its open end.  Where the legs begin and end is said by  ends .
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Course = {}
local max, abs = math.max, math.abs

-- the part of a path outside the tensors at which it begins and ends
function Course.clip(frame, path, l, m)
  if not path then return nil end
  local corner = frame.net.st.rounding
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
  local a, b, out = l.node, m.node, M.detour
  local upright = abs(l.d[2]) > .5
  local s = upright and { 1, 0 } or { 0, -1 }
  local off = (upright and max(a.w, b.w) or max(a.h, b.h)) / 2 + M.beside
  local function at(x, along, beside)
    return { x.p[1] + x.d[1] * along + s[1] * beside, x.p[2] + x.d[2] * along + s[2] * beside }
  end
  local points = { l.p, at(l, out, 0), at(l, out, off), at(m, out, off), at(m, out, 0), m.p }
  return Path.line(points):rounded(M.detour)
end

local function curve(frame, way, p, d, q, e, plain)
  local path = Way.curve(way, p, d, q, e, function(site) return frame:point(site) end, plain)
  return path and way and way.round and path:rounded(way.round) or path
end

local function direct(frame, l, m)
  local way = l.way
  if way and way.from ~= l then return direct(frame, m, l):reversed() end
  local e = l.node == m.node and { m.d[1], m.d[2], loop = true } or m.d
  local plain = l.fan or m.fan or l.link or frame.solid and not l.routed
  return curve(frame, way, l.p, l.d, m.p, e, plain and not e.loop)
end

-- from the leg l to the leg m
function Course.between(frame, l, m)
  local path = l.course
  local drawn = l.link or l.way and #l.way.via > 0
  if not path and not drawn and facing_away(l, m) then path = around(l, m) end
  return Course.clip(frame, path or direct(frame, l, m), l, m)
end

-- from the open leg l to its end
function Course.open(frame, l)
  local back = { -l.d[1], -l.d[2] }
  local path = l.course or curve(frame, l.way, l.p, l.d, l.e, back, l.fan or l.free)
  return Course.clip(frame, path, l)
end

return Course
