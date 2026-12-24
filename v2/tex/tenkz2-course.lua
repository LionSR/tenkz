-- tenkz2, courses: the way of a wire on paper between the outlines of its two tensors, or from
-- a tensor to its open end.  Where the legs begin and end is said by  ends .
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Space = require_tenkz 'space'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Course = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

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
local function around(frame, l, m)
  local a, b, out = l.node, m.node, M.detour
  local upright = abs(l.d[2]) > .5
  local side = frame:free_side({ a, b }, upright and frame.V or 1)
  local s = upright and { side, 0 } or { 0, side }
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

-- ---------------------------------------------------------------- the loop of a trace
-- is the wire at the leg l closed by a loop?
function Course.is_loop(frame, l) return frame.flat and l.wrap and frame.net.traced[l.wrap] or false end

-- how far the tensor of a leg reaches, if it stands beyond the table or is joined to itself
local function beyond(l, axis)
  local n = l.node
  if not l.on and not n.trace then return 0 end
  local size = axis == 1 and abs(n.x) + n.w / 2 or abs(n.y) + n.h / 2
  return size + (n.trace and l.dir[axis] > 0 and M.detour + M.beside or 0)
end

-- a rounded loop around one row, or around one column if the axis is that of the rows
local function loop(frame, l, m)
  local axis = l.wrap
  if l.dir[axis] < 0 then return loop(frame, m, l):reversed() end
  local level = axis == 1
  local along, lines = frame.R[axis], frame.R[level and frame.V or 1]
  local i = floor(Space.place(l)[level and frame.V or 1] + .5)
  local several = lines.last > lines.first
  -- a column is closed on its right, the first of several rows above, the others below
  local side = not level and 1 or not several and frame.loop_side or i == lines.last and 1 or -1
  local outer = i == lines.last or i == lines.first
  local off = outer and M.trace.outer or M.trace.inner
  local u = lines.at(i) + side * ((lines.room(i) or frame.size) / 2 + off)
  local function edge(k, s) return along.at(k) + s * (along.room(k) or 0) / 2 end
  local stop = max(edge(along.last, 1), beyond(l, axis)) + M.trace.ahead
  local start = min(edge(along.first, -1), -beyond(m, axis)) - M.trace.ahead
  local a, b = l.p, m.p
  local corners
  if level then corners = { a, { stop, a[2] }, { stop, u }, { start, u }, { start, b[2] }, b }
  else corners = { a, { a[1], stop }, { u, stop }, { u, start }, { b[1], start }, b } end
  return Path.line(corners):rounded(M.loop)
end

-- ---------------------------------------------------------------- the whole way
-- from the leg l to the leg m
function Course.between(frame, l, m)
  local path = l.course
  local drawn = l.link or l.way and #l.way.via > 0
  if not path and Course.is_loop(frame, l) then path = loop(frame, l, m) end
  if not path and not drawn and facing_away(l, m) then path = around(frame, l, m) end
  return Course.clip(frame, path or direct(frame, l, m), l, m)
end

-- from the open leg l to its end
function Course.open(frame, l)
  local back = { -l.d[1], -l.d[2] }
  local path = l.course or curve(frame, l.way, l.p, l.d, l.e, back, l.fan or l.free)
  return Course.clip(frame, path, l)
end

return Course
