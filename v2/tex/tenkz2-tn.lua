-- tenkz2, tensor networks: tensors that stand on wires, strings of operators across the legs
-- of a network, and the reading of conjugate layers.  The types are in tenkz2-tn.tex.
--
--   X \at A.right      X \at A--B            a tensor on a leg or on the wire between two others
--   O \along (1,1).up, (2,1).up              a string: a wire with a tensor, a bead, on every leg
--   O \around (1,1)..(2,1)                   it crosses, here all those that leave the box
--
-- Such tensors stand between the sites, so the ordinary rule contracts them with the leg.
--
--   string  .text .label .look .sty       as of a tensor
--           .along .around                what was written
--           .path  .cyclic                stops; is the last one joined to the first?
--   stop    .leg .wire .count             it crosses a leg, as the count-th thing on that wire
--           .near .far .ahead .back       the legs of its tensor on the wire: toward the first
--                                         tensor and the last; away from .leg and toward it
--           .tensor                       what stands there
--           .node  or  .point             it ends at a tensor, or anywhere
--           .p .v                         its place, and the whole wire as a vector
--           .enter .leave                 the legs of its bead along the string
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Read = require_tenkz 'read'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Refer = require_tenkz 'refer'
local N = require_tenkz 'net'
local EPS, abs = Space.EPS, math.abs
W.word('flow', 'loop')

Read.clause('along', 'references')
Read.clause('around', 'ranges')

-- ---------------------------------------------------------------- stops
-- \around (1,1)..(2,1)  crosses every leg that leaves the box, clockwise from below left
local function stops_around(net, box)
  local V, list = net.V, {}
  local function inside(n)
    for a = 1, 3 do if n.lo[a] < box.lo[a] - EPS or n.hi[a] > box.hi[a] + EPS then return false end end
    return true
  end
  local middle = Space.middle(box)
  for _, n in ipairs(net.nodes) do if inside(n) then for _, l in ipairs(n.legs) do
    local flat = abs(l.dir[1]) > EPS or abs(l.dir[V]) > EPS
    if flat and not (l.to and inside(l.to.node)) then
      local d = Space.sub(Space.add(Space.place(l), l.dir, .5), middle)
      list[#list + 1] = { leg = l, angle = (224.9 - math.deg(math.atan(d[V], d[1]))) % 360 }
    end
  end end end
  table.sort(list, function(a, b) return a.angle < b.angle end)
  return list
end

local function stops_along(net, s)
  local list = {}
  for _, item in ipairs(s.along) do
    local t = item ~= 'cycle' and Refer.target(net, item)
    if not t then s.cyclic = true
    elseif t.word or t.leg then for _, l in ipairs(Refer.legs(t)) do list[#list + 1] = { leg = l } end
    else list[#list + 1] = t.node and { node = t.node } or { point = t.site } end
  end
  return list
end

local function find_stops(net, s)
  if not s.around then return stops_along(net, s) end
  s.cyclic = true
  if s.box then return stops_around(net, s.box) end
  local boxes = {}
  for _, range in ipairs(s.around) do for _, item in ipairs(range) do
    local t = Refer.target(net, item)
    boxes[#boxes + 1] = t.node or S.fail('there is no tensor at  %s', t.name)
  end end
  return stops_around(net, Space.hull(boxes))
end

-- The stops of every wire, in order from the leg of the tensor that was written first.  A wire
-- can be crossed on both of its legs; each of them counts from its own tensor.
local function divide(net, stops)
  local order, of = {}, {}
  for i, n in ipairs(net.nodes) do order[n] = i end
  for _, c in ipairs(stops) do if c.leg then
    local l, m = c.leg, c.leg.to
    local first = m and (of[m] or order[m.node] < order[l.node]) and m or l
    local w = of[first]
    if not w then
      w = { from = first, to = first.to, back = {} }
      of[first], net.divided[#net.divided + 1] = w, w
    end
    table.insert(l == first and w or w.back, c)
    c.wire = w
  end end
  for _, w in ipairs(net.divided) do
    for _, c in ipairs(Space.backwards(w.back)) do w[#w + 1] = c end
    for i, c in ipairs(w) do c.count = i end
  end
end

local function place_stop(c)
  if not c.leg then
    c.p = c.point or c.node.middle
    return
  end
  local l, m = c.wire.from, c.wire.to
  local a = Space.place(l)
  local v = Space.sub(m and not m.wrap and Space.place(m) or Space.add(a, l.dir), a)
  c.p = Space.add(a, v, c.count / (#c.wire + 1))
  c.v = c.leg == l and v or Space.neg(v)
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

-- ---------------------------------------------------------------- beads
-- the direction of the string where it crosses the wire v: normal to v, toward the next stop
local function along(c, before, after, V)
  local x, y = c.v[1], c.v[V]
  local ahead = Space.sub(after.p, before.p)
  local sign = -y * ahead[1] + x * ahead[V] >= 0 and 1 or -1
  local tau, len = { 0, 0, 0 }, math.sqrt(x * x + y * y)
  tau[1], tau[V] = -y / len * sign, x / len * sign
  return tau, sign
end

-- puts the tensor n on the wire of c; ahead and back are its ports along the wire
local function stand(net, n, c, ahead, back)
  n.lo, n.hi, n.middle, n.legs = c.p, c.p, c.p, {}
  n.crossing, c.tensor = c, n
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

local function bead(net, k, i, c, before, after)
  local s, tau, sign = net.strings[k], along(c, before, after, net.V)
  local n = {
    kind = 'tensor', label = s.label, text = s.text, look = s.look, sty = s.sty, asked = {}, string = k,
    id = 'string ' .. k .. ',' .. i,
  }
  local leg = stand(net, n, c, sign > 0 and 'down' or 'up', sign > 0 and 'up' or 'down')
  c.enter, c.leave = leg('left', Space.neg(tau), 'start'), leg('right', tau, 'end')
  c.enter.string, c.leave.string = k, k
end

-- X \at A.right  is read like a cell; it has the two ports of its wire
local function stand_alone(net, c)
  local n, V = c.tensor, net.V
  stand(net, n, c, Refer.toward(c.v, V), Refer.toward(Space.neg(c.v), V))
  if n.look.name then net.names[Refer.key(n.look.name)] = n end
end

-- a string that ends at a tensor takes a leg there, which is no leg of the network
local function anchor(k, c)
  local l = Space.leg(c.node, 'string', 1, { 0, 0, 0 }, c.p)
  l.string, l.outer = k, true
  c.node.legs[#c.node.legs + 1] = l
  c.enter, c.leave = l, l
end

local function thread(net, k)
  local s = net.strings[k]
  local path, m = s.path, #s.path
  if m == 1 and path[1].node then S.fail('the string %s goes nowhere', s.text) end
  for i, c in ipairs(path) do
    local before = path[i > 1 and i - 1 or s.cyclic and m or 1]
    local after = path[i < m and i + 1 or s.cyclic and 1 or m]
    if c.leg then bead(net, k, i, c, before, after) elseif c.node then anchor(k, c) end
  end
  for i = 1, s.cyclic and m or m - 1 do
    local a, b = path[i], path[i % m + 1]
    if a.point then b.enter.outer, b.enter.end_at = 'start', a.point
    elseif b.point then a.leave.outer, a.leave.end_at = 'end', b.point
    else
      Space.join(a.leave, b.enter)
      a.leave.routed, b.enter.routed = true, true
    end
  end
  if s.cyclic or m == 0 then return end
  local first, last = path[1], path[m]
  if first.leg and not first.enter.to then first.enter.outer = 'start' end
  if last.leg and not last.leave.to then last.leave.outer = 'end' end
end

-- ---------------------------------------------------------------- strings
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }

local function read_strings(net)
  local strings, names = net.strings, net.world.names[net.scope] or {}
  for _, s in ipairs(net.lines) do if s.along or s.around then
    s.label, s.look, s.sty, s.asked = S.label(s.text), {}, {}, {}
    W.apply(net.world, s, names[S.key(s.label)] or {})
    W.apply(net.world, s, s.mods)
    strings[#strings + 1] = s
  end end
  for _, n in ipairs(net.nodes) do if n.look.loop then        -- loop=O  is a string around one tensor
    local text = n.look.loop
    strings[#strings + 1] = { text = text, label = S.label(text), look = {}, sty = {}, around = '', box = n }
  end end
  for k, s in ipairs(strings) do s.look.tint = s.look.tint or COLOURS[(k - 1) % #COLOURS + 1] end
end

-- To know the wires there will be, contract once, put the beads on them and start again.
N.hook('cross', function(net)
  read_strings(net)
  local alone, stops = {}, {}
  for _, line in ipairs(net.lines) do if line.on then alone[#alone + 1] = line end end
  if #net.strings + #alone == 0 then return end
  Space.contract(net)
  for i, line in ipairs(alone) do
    alone[i] = { leg = Refer.legs(Refer.target(net, line.on))[1], tensor = Cell.read(net, line) }
    stops[i] = alone[i]
  end
  for _, s in ipairs(net.strings) do
    s.path = find_stops(net, s)
    table.move(s.path, 1, #s.path, #stops + 1, stops)
  end
  divide(net, stops)
  for _, c in ipairs(stops) do place_stop(c) end
  for _, c in ipairs(alone) do stand_alone(net, c) end
  for k in ipairs(net.strings) do thread(net, k) end
  for _, w in ipairs(net.divided) do cut(w) end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.to and not (l.routed or l.link or l.on) then l.to = nil end
  end end
end)

-- ---------------------------------------------------------------- flow
-- `up' is an output and `down' an input; for a conjugate tensor it is the other way round.
-- An operator between a ket and a bra is read so that outputs meet inputs, whichever of the
-- two is drawn on top, and a matrix in a cup likewise.  Only port names change, not legs.
local OUT = { up = 1, right = 1, down = -1, left = -1 }
local TURN = { up = 'down', down = 'up', left = 'right', right = 'left' }

-- the other end of a wire, through wire cells
local function partner(l, through)
  for _ = 1, 1000 do
    l = l and l.to
    if not l or l.node.kind == 'tensor' then return l end
    l = through[l]
  end
end

local function sign(n) return (n.text:match '^\\bar%A' or n.text:match '^\\overline%A') and -1 or 1 end

-- positive if outputs meet inputs, negative if the tensor must be read the other way round
local function agreement(n, turns, fixed, through)
  local sum = 0
  for _, l in ipairs(n.legs) do if turns[l.port] then
    local m = partner(l, through)
    if m and fixed[m.node] and OUT[m.port] then
      sum = sum - OUT[l.port] * sign(n) * OUT[m.port] * sign(m.node)
    end
  end end
  return sum
end

local SIDEWAYS, UPRIGHT = { left = true, right = true }, { up = true, down = true }
N.hook('done', function(net)
  local free, fixed, through = {}, {}, {}
  for _, n in ipairs(net.nodes) do
    for _, p in ipairs(n.pairs or {}) do through[p[1]], through[p[2]] = p[2], p[1] end
    if n.kind == 'tensor' then
      local turns = n.bend and SIDEWAYS or n.type and n.look.flow and UPRIGHT
      if turns then free[#free + 1] = { n = n, turns = turns } else fixed[n] = true end
    end
  end
  local again = true
  while again do
    again = false
    for i = #free, 1, -1 do
      local n, turns = free[i].n, free[i].turns
      local sum = agreement(n, turns, fixed, through)
      if sum < 0 then
        for _, l in ipairs(n.legs) do if turns[l.port] then l.port = TURN[l.port] end end
      end
      if sum ~= 0 then
        fixed[n], again = true, true
        table.remove(free, i)
      end
    end
  end
end)
