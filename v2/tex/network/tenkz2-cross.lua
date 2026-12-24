-- tenkz2, crossings: where one wire passes over another one.
--
-- Two wires that cross on paper need not meet: if nothing is said they only exchange their
-- places, which means nothing.  If one of them passes  over  or  under  the other, or if both
-- are strings, the crossing is a braid, which is a part of the network like a tensor.
--
--   \wire (1,1), over, (3,3)           over everything up to the next stop
--   \wire ... : over    : under        everywhere
--   \wire ... : alternate              over, under, over, ... ; alternate=under begins below
--   \times : over    + : under         in a cell: the wire that was named first, from the left,
--                                      is above or below
--
-- Of two lines that say the same, the later one is above, and of two stretches of one line the
-- later one.
--
--   piece      a wire between two tensors, wire cells or open ends, or a wire within a cell
--              .from .to       its legs
--              .line           the line of which it is a part, if it was drawn on purpose
--              .path           its way in the plane                                 (see way)
--              .met            its crossings in order, { crossing =, place =, above = }
--   crossing   .over .under    the two pieces
--              .p              its place in the plane
--              .sign           1 if the lower wire goes from the right of the upper one to its
--                              left, else -1
--
-- An outer piece is the  .piece  of its legs, an inner one of its pair in the cell.
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Cross = {}
local EPS = Space.EPS
local abs, floor, min = math.abs, math.floor, math.min

-- ---------------------------------------------------------------- pieces
-- Where a leg of a wire cell meets the wire within: in the middle of the cell, or on its
-- border if the wires of the cell cross each other there.
local function mouth(V, l)
  local p = Space.place(l)
  return Way.to_plane(V, l.node.crossed and Space.add(p, l.dir, .5) or p)
end

local function outer_piece(V, l)
  local path = Way.path(V, l)
  if not path then return nil end
  local first, last = l.node.crossed and mouth(V, l), l.to and l.to.node.crossed and mouth(V, l.to)
  if (first or last) and #path == 1 and #path[1] == 2 then
    path = Path.line { first or path:first(), last or path:last() }
  end
  return { from = l, to = l.to, path = path, line = Way.line(l) }
end

-- Chords through a cell cross if their ends are interlaced.  The ends are moved a little, so
-- that no three of them meet in one point.
local function inner_piece(V, n, i, pair)
  local p, q = mouth(V, pair[1]), mouth(V, pair[2])
  q[1] = q[1] + 1e-3 * i * i
  if abs(p[1] - q[1]) + abs(p[2] - q[2]) < 1e-2 then return nil end
  return { from = pair[1], to = pair[2], path = Path.line { p, q }, cell = n, rank = -i }
end

local function pieces_of(net)
  local V, list = net.V, {}
  for _, n in ipairs(net.nodes) do
    for _, l in ipairs(n.legs) do
      if not (l.piece or l.link or l.hidden) then
        local piece = outer_piece(V, l)
        if piece then
          l.piece, list[#list + 1] = piece, piece
          if l.to then l.to.piece = piece end
        end
      end
    end
    for i, pair in ipairs(n.pairs or {}) do
      local piece = inner_piece(V, n, i, pair)
      pair.piece, list[#list + 1] = piece, piece
    end
  end
  return list
end

-- ---------------------------------------------------------------- which one is above
local LEVEL = { over = 1, under = -1 }

-- the stretch of a line at a place of a piece; the end of a line belongs to its last one
local function stretch_at(piece, x)
  return Way.stretch(piece.from, min(floor(x) + 1, #piece.path))
end

-- What decides at a place of a piece, in this order: over or under; the later line; the later
-- stretch.  .free  if it leaves the decision to the other one.
local function rank(piece, x)
  if piece.cell then
    local pass = piece.cell.look.over and 1 or piece.cell.look.under and -1
    return { 0, 0, pass and pass * piece.rank or 0, cell = piece.cell, free = not pass }
  end
  local line = piece.line
  if not line then return { 0, 0, 0, free = true } end
  local stretch = stretch_at(piece, x)
  return { LEVEL[stretch.pass] or 0, line.number, stretch.number, line = line,
           free = not (stretch.pass or line.acts) }
end

-- 1 if the first of two wires is above, -1 if the second is, nothing if they only cross
local function compare(r, s)
  if r.cell ~= s.cell then
    if r.cell then r = { 0, 0, 0, free = true } else s = { 0, 0, 0, free = true } end
  end
  if r[1] ~= s[1] then return r[1] > s[1] and 1 or -1 end
  if r.free or s.free then return nil end
  for i = 2, 3 do if r[i] ~= s[i] then return r[i] > s[i] and 1 or -1 end end
end

-- ---------------------------------------------------------------- crossings
local function speaks(piece)
  if piece.cell then return piece.cell.look.over or piece.cell.look.under end
  local line = piece.line
  if not line then return false end
  if line.acts or line.look.alternate then return true end
  for i = 1, #piece.path do if Way.stretch(piece.from, i).pass then return true end end
  return false
end

-- the leg at the end of a piece if the place x is there; and is this end a real one, not the
-- middle of a cell through which the wire goes on?
local CLOSE = 1e-3
local function end_at(piece, x)
  local first, last = x < CLOSE, x > #piece.path - CLOSE
  if not (first or last) then return nil, false end
  local l = first and piece.from or piece.to
  return l, not l or l.node.kind ~= 'wire' or l.node.tip
end

-- pieces that end where they meet touch there, they do not cross
local function touches(a, x, b, y)
  local l, ends = end_at(a, x)
  local m, stops = end_at(b, y)
  return ends or stops or l and m and l.node == m.node
end

local function meet(list, a, b)
  for _, c in ipairs(a.path:crossings(b.path, a == b)) do
    local x, y = c[1], c[2]
    local p, q = a.path:point(x), b.path:point(y)
    if abs(p[3] - q[3]) < EPS and not touches(a, x, b, y) then
      local u, v = a.path:heading(x), b.path:heading(y)
      local turn = u[1] * v[2] - u[2] * v[1] > 0 and 1 or -1
      list[#list + 1] = { a = a, x = x, b = b, y = y, p = p, turn = turn }
    end
  end
end

-- Where a wire goes on through a cell, a line that runs through this point meets two pieces of
-- it at the same place, and one through the beginning of a closed line meets this line twice; only one
-- of them counts.
local function without_doubles(net, list)
  local across, out = {}, {}
  for _, n in ipairs(net.nodes) do for _, p in ipairs(n.pairs or {}) do
    across[p[1]], across[p[2]] = p[2], p[1]
  end end
  local function same(a, x, b, y)
    local apart = abs(x - y)
    if a == b then return apart < CLOSE or a.from.way and a.from.way.closed and apart > #a.path - CLOSE end
    local l, m = end_at(a, x), end_at(b, y)
    return l and across[l] == m
  end
  for _, c in ipairs(list) do
    local double = false
    for _, d in ipairs(out) do
      double = double or same(c.a, c.x, d.a, d.x) and same(c.b, c.y, d.b, d.y)
        or same(c.a, c.x, d.b, d.y) and same(c.b, c.y, d.a, d.x)
    end
    if not double then out[#out + 1] = c end
  end
  return out
end

-- ---------------------------------------------------------------- alternating lines
-- the encounters of each line with  alternate , in the order in which it runs
local function tours(list)
  local of, order = {}, {}
  local function add(c, side, piece, x)
    local line = piece.line
    if not (line and line.look.alternate) then return end
    if not of[line] then of[line], order[#order + 1] = {}, line end
    local stretch = stretch_at(piece, x)
    local part = Way.runs(piece.from) and x % 1 or 1 - x % 1
    table.insert(of[line], { c = c, side = side, at = stretch.number + part })
  end
  for _, c in ipairs(list) do
    add(c, 1, c.a, c.x)
    add(c, -1, c.b, c.y)
  end
  for _, line in ipairs(order) do table.sort(of[line], function(p, q) return p.at < q.at end) end
  return of, order
end

-- A line that alternates begins above, unless it is said otherwise or a line before it has
-- decided one of their crossings.
local function alternate(list)
  local of, order = tours(list)
  for _, line in ipairs(order) do
    local sign = line.look.alternate == 'under' and -1 or 1
    for i, e in ipairs(of[line]) do if e.c.above then
      sign = e.side * e.c.above * (i % 2 == 1 and 1 or -1)
      break
    end end
    for i, e in ipairs(of[line]) do
      e.c.above = e.c.above or e.side * sign * (i % 2 == 1 and 1 or -1)
    end
  end
end

-- ---------------------------------------------------------------- the network
local function keep(net, c)
  local over, under = c.a, c.b
  if c.above < 0 then over, under = c.b, c.a end
  local crossing = { over = over, under = under, p = c.p, sign = c.turn * c.above }
  net.crossings[#net.crossings + 1] = crossing
  table.insert(c.a.met, { crossing = crossing, place = c.x, above = c.above > 0 })
  table.insert(c.b.met, { crossing = crossing, place = c.y, above = c.above < 0 })
end

-- does a path in the plane go over the sites of a tensor?
local function meets(V, path, n)
  local lo, hi, e = Way.to_plane(V, n.lo), Way.to_plane(V, n.hi), M.veil
  for _, s in ipairs(path:segments()) do
    local level = lo[3] - EPS < s[1][3] and s[1][3] < hi[3] + EPS
    if level and G.segment_meets(s[1], s[2], lo[1] - e, lo[2] - e, hi[1] + e, hi[2] + e) then return true end
  end
  return false
end

-- a tensor that lies on a stretch of a line that passes over or under
local function veiled_by(net, piece)
  local first, last = piece.from.node, piece.to and piece.to.node
  for i = 1, piece.line and #piece.path or 0 do if Way.stretch(piece.from, i).pass then
    local path = piece.path:slice(i - 1, i)
    for _, n in ipairs(net.nodes) do
      if n.kind == 'tensor' and n ~= first and n ~= last and meets(net.V, path, n) then return n end
    end
  end end
end

-- Finds all crossings that are braids.
function Cross.find(net)
  net.crossings = {}
  local pieces, list, any = pieces_of(net), {}, false
  for _, a in ipairs(pieces) do
    a.met, a.speaks = {}, speaks(a)
    any = any or a.speaks
  end
  if not any then return end
  for _, a in ipairs(pieces) do if a.speaks then net.veiled = net.veiled or veiled_by(net, a) end end
  for i, a in ipairs(pieces) do if a.speaks then
    for k, b in ipairs(pieces) do if (k <= i or not b.speaks) and (not a.cell or a.cell == b.cell) then
      meet(list, a, b)
    end end
  end end
  list = without_doubles(net, list)
  for _, c in ipairs(list) do c.above = compare(rank(c.a, c.x), rank(c.b, c.y)) end
  alternate(list)
  for _, c in ipairs(list) do if c.above then keep(net, c) end end
  for _, a in ipairs(pieces) do table.sort(a.met, function(p, q) return p.place < q.place end) end
end

return Cross
