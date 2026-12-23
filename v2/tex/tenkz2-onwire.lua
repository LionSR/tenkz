-- tenkz2, tensors on wires: a tensor that stands on a wire divides it, and is contracted with
-- both pieces.
--
--   stop    .leg          it stands on the wire at this leg
--           .t            where, as a fraction of the way from .leg to the other end; without it
--                         the stops of a wire have equal gaps, in the order in which they came
--           .tensor       what stands there
--           .wire         the wire, see below
--           .p .v         its place, and the whole wire as a vector away from .leg
--           .ahead .back  the legs of its tensor along the wire: away from .leg and toward it
--           .near .far    the same two: toward the beginning and the end of the wire
--   wire    .from .to     the leg of the tensor that was written first, and the other one, if
--                         the wire is not open; and its stops in order              (net.divided)
local Space = require_tenkz 'space'
local OnWire = {}
local CLOSE = .1

-- The stops of a wire by their places.  If two are at the same place they all get equal gaps.
local function in_order(w)
  for i, c in ipairs(w) do c.t, c.count = c.t or .5, i end
  table.sort(w, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.count < b.count
  end)
  for i = 2, #w do w.exact = w.exact and w[i].t - w[i - 1].t > CLOSE end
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

local function place(w)
  local l, m = w.from, w.to
  local a = Space.place(l)
  local v = Space.sub(m and not m.wrap and Space.place(m) or Space.add(a, l.dir), a)
  for i, c in ipairs(w) do
    c.p = Space.add(a, v, w.exact and c.t or i / (#w + 1))
    c.v = c.leg == l and v or Space.neg(v)
  end
end

-- Give every stop its wire and its place.  These stops are all there are.
function OnWire.find(net, stops)
  net.divided = {}
  divide(net, stops)
  for _, w in ipairs(net.divided) do place(w) end
end

-- Put the tensor n at the stop c; ahead and back are its ports along the wire.  Returns a
-- function that gives it another leg.
function OnWire.stand(net, n, c, ahead, back)
  n.lo, n.hi, n.middle, n.legs = c.p, c.p, c.p, {}
  n.floating, c.tensor = true, n
  local function leg(port, dir, word)
    local l = Space.leg(n, port, 1, dir, c.p)
    l.word = word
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
  local l, m = w.from, w.to
  local before, over = l, l.over or m and m.over
  local function piece(a, b)
    Space.join(a, b)
    a.on, b.on, a.along, b.along = w, w, true, false
  end
  for _, c in ipairs(w) do
    c.near, c.far = c.back, c.ahead
    if c.leg ~= l then c.near, c.far = c.ahead, c.back end
    c.near.beyond, c.far.beyond, c.near.over, c.far.over = c.far, c.near, over, over
    piece(before, c.near)
    before = c.far
  end
  if m then
    piece(before, m)
    if l.routed then m.label = nil end             -- it was written on both legs
    return
  end
  before.on, before.along, before.outer, before.end_at = w, true, l.outer, l.end_at
  for _, key in ipairs(MOVES) do before[key], l[key] = l[key], nil end
end

function OnWire.cut(net)
  for _, w in ipairs(net.divided) do cut(w) end
end

return OnWire
