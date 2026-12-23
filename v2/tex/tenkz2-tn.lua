-- tenkz2, tensor networks: strings of operators across the legs of a network, and the
-- reading of conjugate layers.  The types are declared in tenkz2-tn.tex.
--
-- A string is a wire with a tensor, a bead, on every leg it crosses.  The beads sit between
-- the sites, so the ordinary rule contracts them with the leg.
--
--   string  .text .label .look .sty       as of a tensor
--           .along .around                what was written:   O \along (1,1).up, (2,1).up
--           .path  .cyclic                stops; is the last one joined to the first?
--   stop    .leg .count .total            it crosses a leg, as the count-th string of that wire
--           .node  or  .point             it ends at a tensor, or anywhere
--           .p .v                         its place, and the whole wire as a vector
--           .enter .leave                 the legs of its bead along the string
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Refer = require_tenkz 'refer'
local N = require_tenkz 'net'
local EPS, abs = Space.EPS, math.abs
W.word('flow', 'loop')

S.clause('along', function(line, arg) line.along = S.list(arg) end)
S.clause('around', function(line, arg) line.around = arg end)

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

-- seen from above, up on paper is back
local ABOVE = { up = 'back', down = 'front' }

local function stops_along(net, s)
  local list = {}
  for _, item in ipairs(s.along) do
    local t = item ~= 'cycle' and Refer.target(net, item)
    if not t then s.cyclic = true
    elseif not t.word then list[#list + 1] = t.node and { node = t.node } or { point = t.site }
    else
      if not t.node then S.fail('there is no tensor at  %s', item) end
      local by, before = {}, #list
      for _, l in ipairs(t.node.legs) do by[l.word or ''] = true end
      local word = net.V == 2 and not by[t.word] and ABOVE[t.word] or t.word
      for _, l in ipairs(t.node.legs) do if l.word == word or l.port == word then list[#list + 1] = { leg = l } end end
      if #list == before then S.fail('there is no leg  %s', item) end
    end
  end
  return list
end

local function find_stops(net, s)
  if not s.around then return stops_along(net, s) end
  s.cyclic = true
  if s.box then return stops_around(net, s.box) end
  local boxes = {}
  for i, item in ipairs(S.split(s.around, '..')) do
    boxes[i] = Refer.target(net, S.trim(item)).node or S.fail('there is no tensor at  %s', item)
  end
  return stops_around(net, Space.hull(boxes))
end

-- all crossings of one wire share it evenly
local function place_stops(net, crossed)
  for _, s in ipairs(net.strings) do for _, c in ipairs(s.path) do
    if c.leg then
      local l = c.leg
      local a = Space.place(l)
      local b = l.to and not l.wrap and Space.place(l.to) or Space.add(a, l.dir)
      c.total = crossed[l] + (l.to and crossed[l.to] or 0)
      c.v = Space.sub(b, a)
      c.p = Space.add(a, c.v, c.count / (c.total + 1))
      net.crossings = math.max(net.crossings, c.total)
    else c.p = c.point or c.node.middle end
  end end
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

local function bead(net, k, c, before, after)
  local s, tau, sign = net.strings[k], along(c, before, after, net.V)
  local far = not c.leg.wrap and c.leg.to
  local n = {
    kind = 'tensor', label = s.label, text = s.text, look = s.look, sty = s.sty, string = k,
    lo = c.p, hi = c.p, middle = c.p, legs = {}, asked = {},
    crossing = { leg = c.leg, far = far, t = c.count / (c.total + 1) },
  }
  local function leg(port, dir, word)
    local l = Space.leg(n, port, 1, dir, c.p)
    l.word = word
    n.legs[#n.legs + 1] = l
    return l
  end
  leg(sign > 0 and 'down' or 'up', c.v, c.leg.word)
  leg(sign > 0 and 'up' or 'down', Space.neg(c.v), 'inner')
  c.enter, c.leave = leg('left', Space.neg(tau), 'start'), leg('right', tau, 'end')
  c.enter.string, c.leave.string = k, k
  net.nodes[#net.nodes + 1] = n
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
  for i, c in ipairs(path) do
    local before = path[i > 1 and i - 1 or s.cyclic and m or 1]
    local after = path[i < m and i + 1 or s.cyclic and 1 or m]
    if c.leg then bead(net, k, c, before, after) elseif c.node then anchor(k, c) end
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
  if #net.strings == 0 then return end
  Space.contract(net)
  local crossed = {}                               -- leg -> number of strings, seen from that leg
  for _, s in ipairs(net.strings) do
    s.path = find_stops(net, s)
    for _, c in ipairs(s.path) do if c.leg then
      crossed[c.leg] = (crossed[c.leg] or 0) + 1
      c.count = crossed[c.leg]
    end end
  end
  place_stops(net, crossed)
  for k in ipairs(net.strings) do thread(net, k) end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.to and not l.routed and not l.link then l.to = nil end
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
