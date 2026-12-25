-- tenkz2, weaving: where two wires cross on paper and one of them is above, the other one has
-- a gap.  There are three reasons for a wire to be above:
--
--   the crossing is a braid, a part of the network                                (see cross)
--   the picture is solid and the wire is nearer
--   the other one is the loop of a trace, which lies below everything
--
--   piece   .path          a piece of wire on paper                               (see strand)
--           .of            the piece of the network it shows                       (see cross)
--           .loop          it is the loop of a trace
--           .style         it may be a tube, which needs a wider gap                (see tube)
--           .cuts          gets the gaps: { place, how far it reaches to either side }
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Tube = require_tenkz 'tube'
local Weave = {}
local abs = math.abs

local function is_cut(piece, x)
  for _, c in ipairs(piece.cuts) do if abs(x - c[1]) < 1e-6 then return true end end
  return false
end

-- how far the gap in the piece b at its place y reaches, where a passes over it at x
local function reach(a, x, b, y)
  local wide, own = Tube.of(a.style), Tube.of(b.style)
  if wide + own == 0 then return M.gap end
  local d, e = a.path:heading(x), b.path:heading(y)
  local along, across = abs(d[1] * e[1] + d[2] * e[2]), abs(d[1] * e[2] - d[2] * e[1])
  return M.gap + (wide + own * along) / 2 / math.max(across, .2)
end

local function cut(a, x, b, y)
  if not is_cut(b, y) then b.cuts[#b.cuts + 1] = { y, reach(a, x, b, y) } end
end

-- ---------------------------------------------------------------- braids

-- The places on paper of the pieces a and b where the crossing c is: of all where a passes b
-- those nearest to the site of the crossing.  In a cell without a size it is a point.
local function place_of(frame, c, a, b)
  if a.path:length() == 0 and b.path:length() == 0 then return { .5, .5 } end
  local p, best, least = frame:point(Way.to_site(frame.V, c.p)), nil, math.huge
  for _, x in ipairs(a.path:crossings(b.path, a == b)) do
    local q = b.path:point(x[2])
    local d = abs(p[1] - q[1]) + abs(p[2] - q[2])
    if d < least and not is_cut(b, x[2]) then best, least = x, d end
  end
  return best
end

local function braids(frame, pieces)
  local drawn = {}
  for _, p in ipairs(pieces) do if p.of then drawn[p.of] = p end end
  for _, c in ipairs(frame.net.crossings) do
    local a, b = drawn[c.over], drawn[c.under]
    local x = a and b and place_of(frame, c, a, b)
    if x then cut(a, x[1], b, x[2]) end
  end
end

-- ---------------------------------------------------------------- near and far
-- how far behind the paper the piece is at its place x: the axis y points away from us
local function depth_at(frame, piece, x)
  return Way.to_site(frame.V, piece.of.path:at(piece.path:fraction(x)))[2]
end

-- of two pieces that cross, the one that is below, if there is one
local function lower(frame, a, x, b, y)
  if a.loop or b.loop then return a.loop ~= b.loop and (a.loop and a or b) or nil end
  local p, q = depth_at(frame, a, x), depth_at(frame, b, y)
  if abs(p - q) < 1e-6 then return nil end
  return p > q and a or b
end

local function apart(a, b)
  return a[1] > b[3] or b[1] > a[3] or a[2] > b[4] or b[2] > a[4]
end

local function view(frame, pieces)
  local box, any = {}, frame.solid
  for i, p in ipairs(pieces) do box[i], any = p.path:bounds(), any or p.loop end
  if not any then return end
  for i, a in ipairs(pieces) do for k = i + 1, #pieces do
    local b = pieces[k]
    if (frame.solid or a.loop or b.loop) and not apart(box[i], box[k]) then
      for _, c in ipairs(a.path:crossings(b.path)) do
        local x, y = c[1], c[2]
        if a.path:is_inner(x, M.touch) and b.path:is_inner(y, M.touch) then
          local below = lower(frame, a, x, b, y)
          if below == a then cut(b, y, a, x) elseif below then cut(a, x, b, y) end
        end
      end
    end
  end end
end

-- give every piece its gaps
function Weave.cut(frame, pieces)
  for _, p in ipairs(pieces) do p.cuts = {} end
  braids(frame, pieces)
  view(frame, pieces)
end

return Weave
