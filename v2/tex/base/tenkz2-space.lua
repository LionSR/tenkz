-- tenkz2, space: sites, boxes of sites, legs, and the one rule by which legs contract.
--
-- A picture lives in the lattice Z^3 with axes x (right), y (back), z (up).
--
--   site   { x, y, z }
--   box    { lo = site, hi = site }          all sites in between, both ends included
--   grain  { columns, rows }                 the sites that are one site of a coarser lattice;
--                                            without it one of these sites
--   leg    .node .port .index    whose leg it is, and its place in the type
--          .word                 its direction as it was written:  up, (1,2,0)
--          .of_each              its side has one for every row or column
--          .dir                  its direction as a vector
--          .lo .hi               the sites of the face from which it may start
--          .across .at           the axis along that face, and where the leg is drawn on it
--          .reach                how far it looks for a partner, in units of .dir
--          .to                   its partner
--          .outer                true, or the side it counts for: an open end on purpose
--          .routed               its partner was given, not found
--          .tie                  the name  @x  that it shares with its partner
--          .wrap                 the axis along which it meets its partner behind the end of the picture
--          .looped               and this wire is a loop, that of a trace
--          .way                  what is known of the way of a wire that was drawn, see way
--          .link                 the wire joins two gates of a circuit and carries no qubit
--          .on                   its wire, if tensors stand on it;  .along  if it looks along it
--          .beyond               the leg on the other side of a tensor on a wire
--          .label .arrow .sty    what is written on it;  .written_by  the line that wrote it
--          .inner                its name in the tensor
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Space = {}
local EPS = 1e-6
local abs, min, max, floor, ceil = math.abs, math.min, math.max, math.floor, math.ceil
Space.EPS = EPS                                    -- coordinates that differ by less are equal
Space.SITE = { 1, 1 }                              -- the grain of the finest lattice

-- ---------------------------------------------------------------- sites and boxes
function Space.copy(p) return { p[1], p[2], p[3] } end
function Space.neg(v) return { -v[1], -v[2], -v[3] } end
function Space.add(p, q, t) t = t or 1; return { p[1] + t * q[1], p[2] + t * q[2], p[3] + t * q[3] } end
function Space.sub(p, q) return Space.add(p, q, -1) end
local function distance(p, q) return abs(p[1] - q[1]) + abs(p[2] - q[2]) + abs(p[3] - q[3]) end
-- is a coordinate a whole number?
function Space.is_integer(x) return abs(x - floor(x + .5)) <= EPS end
-- is p on the straight way from a to b?
function Space.is_between(p, a, b)
  local d, v = Space.sub(b, a), Space.sub(p, a)
  local long = d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2
  local t = long > 0 and (d[1] * v[1] + d[2] * v[2] + d[3] * v[3]) / long or 0
  return t >= -EPS and t <= 1 + EPS and Space.same(v, { t * d[1], t * d[2], t * d[3] })
end
-- a list from its end
function Space.backwards(list)
  local out = {}
  for i = #list, 1, -1 do out[#out + 1] = list[i] end
  return out
end
-- the same text for points that are the same
function Space.key(p)
  local out = {}
  for a, x in ipairs(p) do out[a] = floor(1000 * x + .5) end
  return table.concat(out, ' ')
end
local copy, neg, add = Space.copy, Space.neg, Space.add

-- Points are written (x), (x, v) or (x, y, z), where v counts along the axis V of the rows.
-- With a .grain a point is a site of the coarser lattice, that is, a block of sites.
function Space.block(p, V)
  local q = #p == 3 and copy(p) or { p[1], 0, 0 }
  if #p < 3 then q[V] = p[2] or 1 end
  local block = { lo = q, hi = copy(q) }
  for a, g in pairs(p.grain and { [1] = p.grain[1], [V] = p.grain[2] } or {}) do
    block.lo[a], block.hi[a] = g * (q[a] - 1) + 1, g * q[a]
  end
  return block
end

-- the site itself, or the middle of the block
function Space.site(p, V)
  local block = Space.block(p, V)
  return p.grain and Space.middle(block) or block.lo
end

-- is it a site of the finest lattice?
function Space.is_whole(p)
  return Space.is_integer(p[1]) and Space.is_integer(p[2]) and Space.is_integer(p[3])
end

-- the box with two opposite corners
function Space.box(p, q)
  local box = { lo = {}, hi = {} }
  for a = 1, 3 do box.lo[a], box.hi[a] = min(p[a], q[a]), max(p[a], q[a]) end
  return box
end

-- the least box around some boxes
function Space.hull(boxes)
  local box = { lo = copy(boxes[1].lo), hi = copy(boxes[1].hi) }
  for _, b in ipairs(boxes) do for a = 1, 3 do
    box.lo[a], box.hi[a] = min(box.lo[a], b.lo[a]), max(box.hi[a], b.hi[a])
  end end
  return box
end

-- the site in its middle
function Space.middle(b)
  return { (b.lo[1] + b.hi[1]) / 2, (b.lo[2] + b.hi[2]) / 2, (b.lo[3] + b.hi[3]) / 2 }
end

-- is the site p in one of the boxes of n?
function Space.covers(n, p)
  for _, b in ipairs(n.boxes or { n }) do
    local inside = true
    for a = 1, 3 do inside = inside and b.lo[a] - EPS <= p[a] and p[a] <= b.hi[a] + EPS end
    if inside then return true end
  end
  return false
end

-- does one of the boxes of n have a site in common with the box b?
function Space.touches(n, b)
  for _, c in ipairs(n.boxes or { n }) do
    local apart = false
    for a = 1, 3 do apart = apart or c.lo[a] > b.hi[a] + EPS or c.hi[a] < b.lo[a] - EPS end
    if not apart then return true end
  end
  return false
end

-- ---------------------------------------------------------------- directions
-- those along the axes by their words
Space.DIR = {
  left = { -1, 0, 0 }, right = { 1, 0, 0 }, back = { 0, 1, 0 }, front = { 0, -1, 0 },
  up = { 0, 0, 1 }, down = { 0, 0, -1 },
}
-- the same between two axes of the paper
Space.DIAGONAL = { upleft = { -1, 1 }, upright = { 1, 1 }, downleft = { -1, -1 }, downright = { 1, -1 } }
-- the word of the other direction
Space.OPPOSITE = { left = 'right', right = 'left', up = 'down', down = 'up', back = 'front', front = 'back',
  out = 'in', ['in'] = 'out' }
local DIR, DIAGONAL = Space.DIR, Space.DIAGONAL

-- is it the word of one,  up  or  upleft , or a vector,  (1,-1) ?
function Space.is_direction(word) return DIR[word] or DIAGONAL[word] or word:sub(1, 1) == '(' end

-- a direction by its word or as a vector;  V  as for a point
function Space.direction(word, V)
  if DIR[word] then return DIR[word] end
  if word:match '^%a' and not DIAGONAL[word] then S.unknown('direction', word, DIR, DIAGONAL) end
  return Space.site(DIAGONAL[word] or Number.point(word), V)
end

-- the only axis along which v points, if there is one
function Space.axis(v)
  local axis
  for a = 1, 3 do if abs(v[a]) > EPS then
    if axis then return nil end
    axis = a
  end end
  return axis
end

local function norm(v) return math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) end

-- equal for equal directions
local function heading(v)
  local n = norm(v)
  local s = ('%.4f %.4f %.4f'):format(v[1] / n + 0.0, v[2] / n + 0.0, v[3] / n + 0.0)
  return (s:gsub('%-0%.0000', '0.0000'))
end

-- ---------------------------------------------------------------- legs
function Space.leg(node, port, index, dir, lo, hi)
  return { node = node, port = port, index = index, dir = dir, lo = copy(lo), hi = copy(hi or lo), reach = 1 }
end

-- Gives the node these legs;  word  is their direction as it was written.
function Space.attach(node, legs, word)
  for _, l in ipairs(legs) do
    l.word = word
    node.legs[#node.legs + 1] = l
  end
  return legs
end

-- a node that has only one point, p, and no legs yet
function Space.stand(node, p)
  node.lo, node.hi, node.middle, node.legs = p, p, p, {}
end

-- the point of the face at which a leg is drawn
function Space.place(l)
  local p = Space.middle(l)
  if l.at then p[l.across] = l.at end
  return p
end
local place = Space.place

-- One leg for every site under a box that covers a part of a plane, line by line from the back.
local function face_of_plane(node, port, dir)
  local lo, hi, gx, gy = node.lo, node.hi, table.unpack(node.grain or Space.SITE)
  local legs, z = {}, dir[3] > 0 and node.hi[3] or node.lo[3]
  for y = hi[2], lo[2] - EPS, -gy do for x = lo[1], hi[1] + EPS, gx do
    local first, last = { x, y - gy + 1, z }, { x + gx - 1, y, z }
    legs[#legs + 1] = Space.leg(node, port, #legs + 1, dir, first, last)
  end end
  return legs
end

-- Which leg of its side is it?  On a tensor with several lines the number of its line.
function Space.line_of(l)
  local n, a = l.node, Space.axis(l.dir)
  local across = a == 1 and n.V or 1
  if not a or a == 3 and n.V == 2 or n.hi[across] - n.lo[across] < EPS then return l.index end
  local grain, p = (n.grain or Space.SITE)[across == 1 and 1 or 2], place(l)[across]
  return floor((across == 1 and p - n.lo[1] or n.hi[across] - p) / grain) + 1
end

-- a leg that begins at the whole side of a box to which it points
local function on_side(node, port, i, dir)
  local a, l = Space.axis(dir), Space.leg(node, port, i, dir, node.lo, node.hi)
  l.lo[a] = dir[a] > 0 and node.hi[a] or node.lo[a]
  l.hi[a] = l.lo[a]
  return l
end

-- The legs of one port.  `count' legs, or * for one on every line of its own lattice, share the
-- lines of the face evenly.  Rows are counted from the top, columns from the left.
function Space.face(node, port, dir, count)
  local a = Space.axis(dir)
  if not a then return { Space.leg(node, port, 1, dir, Space.middle(node)) } end
  local across = a == 1 and node.V or 1
  local first, last = node.lo[across], node.hi[across]
  local lines = floor(last - first + 1.5)
  if count == '*' then
    if a == 3 and node.V == 2 and node.hi[2] > node.lo[2] then return face_of_plane(node, port, dir) end
    local grain = (node.grain or Space.SITE)[across == 1 and 1 or 2]
    count = node.centred and across == node.V and 1 or lines / grain
  end
  local legs = {}
  for i = 1, count do
    local l = on_side(node, port, i, dir)
    if lines > 1 or count > 1 then
      local u, v = floor((i - 1) * lines / count + EPS), ceil(i * lines / count - EPS) - 1
      local t = (i - .5) * lines / count - .5
      if across == node.V then l.lo[across], l.hi[across], l.at = last - v, last - u, last - t
      else l.lo[across], l.hi[across], l.at = first + u, first + v, first + t end
      l.across = across
    end
    legs[i] = l
  end
  return legs
end

-- the two legs of a side at its ends, the upper one first
function Space.ends(node, port, dir)
  local V, legs = node.V, {}
  for i, v in ipairs { node.hi[V], node.lo[V] } do
    local l = on_side(node, port, i, dir)
    l.lo[V], l.hi[V], l.at, l.across = v, v, v, V
    legs[i] = l
  end
  return legs
end

-- ---------------------------------------------------------------- contraction
-- t with foot(M) = foot(L) + t dir(L), if the two legs face each other
function Space.meets(L, M)
  if L.node == M.node then return nil end
  local t
  for a = 1, 3 do
    if abs(L.dir[a]) > EPS then
      local s = (M.lo[a] - L.lo[a]) / L.dir[a]
      if t and abs(s - t) > EPS then return nil end
      t = s
    else                                           -- one face lies within the other
      local p, q, r, s = L.lo[a], L.hi[a], M.lo[a], M.hi[a]
      if not (p <= r + EPS and s <= q + EPS or r <= p + EPS and q <= s + EPS) then return nil end
    end
  end
  return t > EPS and t or nil
end

-- contract two legs;  given : somebody asked for it
function Space.join(L, M, given)
  L.to, M.to = M, L
  if given then L.routed, M.routed = true, true end
end

-- A direction and a unit cell across it, for all cells that a leg covers.  Two legs that meet share one.
local function lanes(l, dir)
  local out = { heading(dir) }
  for a = 1, 3 do if abs(dir[a]) <= EPS then
    local more = {}
    for x = floor(l.lo[a] - EPS), floor(l.hi[a] + EPS) do
      for _, lane in ipairs(out) do more[#more + 1] = lane .. ' ' .. x end
    end
    out = more
  end end
  return out
end

-- Legs by their lanes, so that a leg of a large network is compared with a few others only:
--   .add(l, entry)  puts in a leg, or something that is known of it;  .facing(l)  is all that could meet l
function Space.compass()
  local by, compass = {}, {}
  function compass.add(l, entry)
    for _, lane in ipairs(lanes(l, l.dir)) do
      by[lane] = by[lane] or {}
      table.insert(by[lane], entry or l)
    end
  end
  function compass.facing(l)
    local out, seen = {}, {}
    for _, lane in ipairs(lanes(l, neg(l.dir))) do for _, e in ipairs(by[lane] or {}) do
      if not seen[e] then out[#out + 1], seen[e] = e, true end
    end end
    return out
  end
  return compass
end

-- how far apart the middles of two faces are, across the direction of the legs
local function offset(L, M)
  local a, b, sum = Space.middle(L), Space.middle(M), 0
  for i = 1, 3 do if abs(L.dir[i]) < EPS then sum = sum + abs(a[i] - b[i]) end end
  return sum
end

-- the order of two lists of numbers: their first difference decides
local function precedes(p, q)
  for i = 1, #p do if abs(p[i] - q[i]) > EPS then return p[i] < q[i] end end
  return false
end
Space.precedes = precedes                          -- see above

-- Legs that reach each other along opposite directions contract, the nearest pair first.
function Space.contract(net)
  local free, candidates, compass = {}, {}, Space.compass()
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    free[#free + 1] = l
    l.order = #free
    if not l.to and not l.tie and not l.outer then compass.add(l) end
  end end
  for _, L in ipairs(free) do if not L.to and not L.tie and not L.outer then
    for _, M in ipairs(compass.facing(L)) do
      local t = Space.meets(L, M)
      if t and t <= L.reach + EPS then
        local rank = { t * norm(L.dir), offset(L, M), L.order, M.order }
        candidates[#candidates + 1] = { L = L, M = M, rank = rank }
      end
    end
  end end
  table.sort(candidates, function(p, q) return precedes(p.rank, q.rank) end)
  for _, c in ipairs(candidates) do if not c.L.to and not c.M.to then Space.join(c.L, c.M) end end
end

-- The ends of a periodic direction are neighbours, also with tensors on the wire between them;  line  is
-- the number of the only row or column for which this holds.  Gives the number of the joined wires.
function Space.wrap(net, a, line, looped)
  local sites = {}
  for _, n in ipairs(net.nodes) do if not n.floating then sites[#sites + 1] = n end end
  local all = Space.hull(sites)
  local across = a == 1 and net.V or 1
  local function chosen(l)
    local p = place(l)[across]
    return not line or floor((across == 1 and p - all.lo[1] or all.hi[across] - p) + .5) + 1 == line
  end
  local first, last, count = {}, {}, 0
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if not l.to and Space.axis(l.dir) == a and chosen(l) then
      local from = l.on and l.on.from or l
      if l.dir[a] < 0 and from.lo[a] < all.lo[a] + EPS then first[#first + 1] = l
      elseif l.dir[a] > 0 and from.hi[a] > all.hi[a] - EPS then last[#last + 1] = l end
    end
  end end
  for _, L in ipairs(last) do for _, M in ipairs(first) do
    if not L.to and not M.to then
      local shifted = Space.leg({}, M.port, M.index, M.dir, M.lo, M.hi)
      shifted.lo[a], shifted.hi[a] = all.hi[a] + 1, all.hi[a] + 1
      if Space.meets(L, shifted) then
        Space.join(L, M)
        L.wrap, M.wrap, L.looped, M.looped = a, a, looped, looped
        count = count + 1
      end
    end
  end end
  return count
end

-- the site one step along a leg
function Space.ahead(l) return add(place(l), l.dir) end
function Space.same(p, q) return distance(p, q) < EPS end

return Space
