-- tenkz2, tensors on wires: a tensor that stands on a wire divides it, and is contracted with
-- both pieces.
--
--   stop    .leg          it stands on the wire at this leg
--           .t            where, as a fraction of the way from .leg to the other end; without it
--                         the stops of a wire have equal gaps, in the order in which they came
--           .tensor       what stands there
--           .wire         the wire, see below
--           .p .v         its site, and the direction of the wire there, away from .leg
--           .place        its place on the path of the wire
--           .ahead .back  the legs of its tensor along the wire: away from .leg and toward it
--           .near .far    the same two: toward the beginning and the end of the wire
--   wire    .from .to     the leg of the tensor that was written first, and the other one, if
--                         the wire is not open; and its stops in order              (net.divided)
--           .path         its way in the plane, from .from                            (see way)
local Space = require_tenkz 'space'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local OnWire = {}

-- The stops of a wire by their places.  If two are at the same place they all get equal gaps.
local function in_order(w)
  for i, c in ipairs(w) do c.t, c.count = c.t or .5, i end
  table.sort(w, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.count < b.count
  end)
  for i = 2, #w do w.exact = w.exact and w[i].t - w[i - 1].t > M.apart end
end

-- the wires of these stops, each with its stops in order
local function divide(net, stops)
  local order, of = {}, {}
  for i, n in ipairs(net.nodes) do order[n] = i end
  for _, c in ipairs(stops) do
    local l, m = c.leg, c.leg.to
    local first = m and (of[m] or order[m.node] < order[l.node]) and m or l
    local w = of[first]
    if not w then
      w = { from = first, to = first.to, back = {} }
      of[first], net.divided[#net.divided + 1] = w, w
    end
    if l ~= first and c.t then c.t = 1 - c.t end
    w.exact = w.exact or c.t ~= nil and w.to ~= nil
    table.insert((l == first or c.t) and w or w.back, c)
    c.wire = w
  end
  for _, w in ipairs(net.divided) do
    for _, c in ipairs(Space.backwards(w.back)) do w[#w + 1] = c end
    if w.exact then in_order(w) end
  end
end

local function place(V, w)
  w.path = Way.path(V, w.from)
  for i, c in ipairs(w) do
    local t = w.exact and c.t or i / (#w + 1)
    local d = w.path:tangent(t)
    c.place, c.p = w.path:place(t), Way.to_site(V, w.path:at(t))
    c.v = c.leg.dir
    if d[1] ~= 0 or d[2] ~= 0 then                 -- else the wire leaves the plane
      c.v = Way.to_site(V, { d[1], d[2], 0 })
      if c.leg ~= w.from then c.v = Space.neg(c.v) end
    end
  end
end

-- Give every stop its wire and its place.  These stops are all there are.
function OnWire.find(net, stops)
  net.divided = {}
  divide(net, stops)
  for _, w in ipairs(net.divided) do place(net.V, w) end
end

-- Put the tensor n at the stop c; ahead and back are its ports along the wire.  Returns a
-- function that gives it another leg.
function OnWire.stand(net, n, c, ahead, back)
  n.lo, n.hi, n.middle, n.legs = c.p, c.p, c.p, {}
  n.floating, c.tensor = true, n
  local function leg(port, dir, word)
    local l = Space.leg(n, port, 1, dir, c.p)
    l.word, l.routed = word, true
    n.legs[#n.legs + 1] = l
    return l
  end
  c.ahead = leg(ahead, c.v, c.leg.word)
  c.back = leg(back, Space.neg(c.v), 'inner')
  net.nodes[#net.nodes + 1] = n
  return leg
end

-- The tensors on a wire cut it into pieces that are joined on purpose.
local MOVES = { 'label', 'label_style', 'label_side', 'arrow' }
local function cut(w)
  local l, m, whole = w.from, w.to, #w.path
  local before, from = l, 0
  local function piece(a, b, to)                   -- the last piece of an open wire has no b
    local path = w.path:slice(from, to)
    a.on, a.along, a.track = w, true, { path = path, skip = math.floor(from) }
    from = to
    if not b then return end
    Space.join(a, b)
    b.on, b.along, b.track = w, false, { path = path:reversed(), skip = whole - math.ceil(to) }
  end
  for _, c in ipairs(w) do
    c.near, c.far = c.back, c.ahead
    if c.leg ~= l then c.near, c.far = c.ahead, c.back end
    c.near.beyond, c.far.beyond = c.far, c.near
    piece(before, c.near, c.place)
    before = c.far
  end
  piece(before, m, whole)
  if m then
    if l.routed then m.label = nil end             -- it was written on both legs
    return
  end
  before.outer = l.outer
  for _, key in ipairs(MOVES) do before[key], l[key] = l[key], nil end
end

-- divide every wire on which something stands
function OnWire.cut(net)
  for _, w in ipairs(net.divided) do cut(w) end
end

return OnWire
