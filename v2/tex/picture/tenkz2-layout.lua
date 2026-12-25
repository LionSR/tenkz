-- tenkz2, layout: the place of every tensor on paper, and the outlines of sets of sites.  A picture adds to
-- the tensors of its own copy of the network:
--
--   node   .x .y .w .h       the middle and the room of a tensor
--          .points .tx .ty   the corners of a polygon around (0,0) and the place of its label
--          .turn             the matrix of a rotated or a lying tensor
--          .arc .lw          of a cup: the radius of its turn, and the width of the matrix there
--          .label_at         the site at which its label stands, if that is not its middle
--          .outline          it is drawn along  .contour ; .loops are the same as polygons
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Outline = require_tenkz 'outline'
local Size = require_tenkz 'size'
local Frame = require_tenkz 'frame'
local Ends = require_tenkz 'ends'
local M = require_tenkz 'measure'
local L = {}
local EPS = Space.EPS
local max, min, abs, floor, huge = math.max, math.min, math.abs, math.floor, math.huge

-- ---------------------------------------------------------------- tensors
-- does it need an outline of its own, because it is not a rectangle of the table?
local function needs_outline(frame, n)
  if n.class ~= 'label' or n.look.fan or n.bend or n.single then return false end
  if n.boxes and #n.boxes > 1 then return true end
  return not frame:is_table() and (n.lo[1] ~= n.hi[1] or n.lo[frame.V] ~= n.hi[frame.V])
end

local function place(frame, n)
  local V, columns = frame.V, frame.R[1]
  local a, b = frame:point(n.lo), frame:point(n.hi)
  local wide, tall = n.hi[1] > n.lo[1], n.hi[V] > n.lo[V]
  n.outline = needs_outline(frame, n)
  n.x, n.y = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
  if frame.flat and not frame.free[1] then         -- from the edge of the first to that of the last column
    local left = columns.at(n.lo[1]) - (columns.room(n.lo[1]) or 0) / 2
    local right = columns.at(n.hi[1]) + (columns.room(n.hi[1]) or 0) / 2
    n.x = (left + right) / 2 + a[1] - columns.at(n.lo[1])
    if wide and not (n.look.fan or n.class == 'dot' or n.single) then n.w = right - left end
  end
  local own = n.centred or n.look.fan or n.single or n.bend and n.kind == 'tensor'
  if frame.flat and tall and not own then
    n.h = b[2] - a[2] + frame.size
  end
end

local function shape(frame, n)
  if n.def.points then
    n.points = G.polygon(n.def, n.w, n.h)
    n.tx, n.ty = G.place(n.points, n.ink or {})
  end
  local r = math.rad(n.look.rotate or 0)
  if r ~= 0 then n.turn = { math.cos(r), math.sin(r), -math.sin(r), math.cos(r) } end
  if n.look.lying or n.def and n.def.lying then
    local up = frame.E[frame.V]
    n.turn = { 1, 0, up[1], up[2] }
  end
end

-- The middle of the rows, which is the origin; if they are slanted, of the tensors, whatever closes their
-- legs.
local function middle(frame)
  if frame.flat or frame.map then return 0 end
  local lo, hi = huge, -huge
  for _, n in ipairs(frame.nodes) do if not n.cap then lo, hi = min(lo, n.y), max(hi, n.y) end end
  return lo <= hi and (lo + hi) / 2 or 0
end

-- The height at which a picture sits on the axis of its formula.  Two sides of an equation
-- have the same open legs, so a picture sits there with the open legs of its tensors to the left
-- and right; without any, with the middle of its rows.  axis=A chooses the tensor A, axis=2 the
-- row 2 of the plane, axis=middle the middle.
local function axis(net, frame)
  local want, lo, hi = net.opt.axis, huge, -huge
  if want == 'middle' then return middle(frame) end
  if tonumber(want or '') then
    local p = { 0, 0, 0 }
    p[net.V] = tonumber(want)
    return frame:point(p)[2]
  end
  if net.leveled then return net.leveled.y end
  for _, l in ipairs(net.open) do if (l.side == 'left' or l.side == 'right') and not l.outer then
    lo, hi = min(lo, l.e[2]), max(hi, l.e[2])
  end end
  return lo <= hi and (lo + hi) / 2 or middle(frame)
end

-- The place and the size of everything: returns the frame, and tensors and legs get their places.
-- frame.axis  is the height that comes to the axis of the formula.
function L.of(net, sizes)
  Size.tensors(net, sizes)
  local frame = Frame.new(net, sizes)
  for _, n in ipairs(frame.nodes) do
    place(frame, n)
    if n.def and not n.outline then shape(frame, n) end
  end
  Ends.find(net, frame)
  for _, n in ipairs(net.nodes) do                 -- a matrix in a cup stands at the turn
    if n.bend == 'left' or n.bend == 'right' then
      n.x, n.w = n.legs[1].p[1] + (n.bend == 'left' and -n.arc or n.arc), n.lw
    end
  end
  frame.axis = axis(net, frame)
  for _, n in ipairs(net.nodes) do if n.outline then
    local path, _, loops = L.contour(frame, n, 0)
    n.contour, n.loops = path, loops
  end end
  return frame
end

-- ---------------------------------------------------------------- outlines on paper
-- half the room of line v of the axis a
local function half(frame, a, v)
  if not Space.is_integer(v) and not frame.free[a] then return M.region.site * frame.size end
  local taken = frame.R[a].room(v) or 0
  if frame.free[a] or a == 1 and taken > 0 then return taken / 2 end
  return max(taken, M.region.least * frame.size) / 2
end

-- the two sides of a line of sites, the map from there to paper, and the air around
local function edges(frame, n, pad)
  if frame.flat then
    local function sides(a) return function(v, s) return frame.R[a].at(v) + s * half(frame, a, v) end end
    return sides(1), sides(frame.V), function(p) return p end, pad
  end
  local e = n.look.pad and 0 or M.region.slanted
  local function side(v, s) return v + s * e end
  return side, side, function(p)
    local q = Space.copy(n.lo)
    q[1], q[frame.V] = p[1], p[2]
    return frame:point(q)
  end, 0
end

-- the lines of the axis a that some boxes touch, and all whole ones in between
local function lines_of(boxes, a)
  local lines, seen = {}, {}
  local function add(x)
    local key = floor(x * 1e3 + .5)
    if not seen[key] then seen[key], lines[#lines + 1] = true, x end
  end
  local all = Space.hull(boxes)
  for _, b in ipairs(boxes) do add(b.lo[a]); add(b.hi[a]) end
  for x = math.ceil(all.lo[a]), floor(all.hi[a]) do add(x) end
  table.sort(lines)
  return lines
end

local function loops_of(frame, n, pad)
  local V, boxes = frame.V, n.boxes or { n }
  local ex, ey, on_paper, air = edges(frame, n, pad)
  local function covers(x, y)
    local q = Space.copy(n.lo)
    q[1], q[V] = x, y
    return Space.covers(n, q)
  end
  return Outline.of(covers, lines_of(boxes, 1), lines_of(boxes, V), ex, ey, air), on_paper
end

-- The outline of the sites of n: its path, the rectangle around it, its closed polygons.
function L.contour(frame, n, pad)
  local loops, on_paper = loops_of(frame, n, pad)
  local code, box = {}, { huge, huge, -huge, -huge }
  for k, loop in ipairs(loops) do
    for i, p in ipairs(loop) do
      local q = on_paper(p)
      loop[i] = q
      box = { min(box[1], q[1]), min(box[2], q[2]), max(box[3], q[1]), max(box[4], q[2]) }
    end
    code[k] = G.polyline(loop) .. '--cycle'
  end
  return table.concat(code, ' '), box, loops
end

return L
