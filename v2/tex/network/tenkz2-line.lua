-- tenkz2, lines: curves through a picture that are drawn on purpose.
--
--   k \wire A, (1,2), (2,2), B.left, C : options
--
-- joins A to B and B to C.  Points between two tensors are corners of the wire, points at the
-- ends of the line are open ends.  A line without a tensor is a wire by itself.
--
--   line   .text .look .sty        what is written on it, and its options as of a tensor
--          .number                 lines are counted in the order in which they were written
--          .stops                  where it goes, in order; .cyclic if it comes back
--          .acts                   it puts an operator on every wire it crosses   (see string)
--          .pieces                 the first leg of every piece between two anchors
--          .first .last            its legs at open ends
--          .joint                  it meets no tensor
--          .painted[n]             the tensors that take its colour, if it paints
--   leg    .heading                the direction in which a drawn wire leaves the tensor
--   stop   .p                      its site
--          .node .word             the tensor there and the leg that was named
--          .pass                   over or under, up to the next stop
--          .enter .leave           an anchor: the legs where the line comes in and goes on
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local Way = require_tenkz 'way'
local Line = {}
local EPS, abs = Space.EPS, math.abs

-- the words that only lines know
Line.WORDS = S.set 'over under alternate smooth bend paint start end > < /'

-- ---------------------------------------------------------------- stops
-- The stops of a list of references.  Between two of them may stand  over  or  under ; a line
-- says nothing, or  pass , where nothing else is written.  cycle  leads back to the first one,
-- and one rectangle  p..q  is a closed line.
function Line.stops(net, list, pass)
  local stops = { cyclic = #list == 1 and list[1][2] ~= nil }
  for _, part in ipairs(list) do
    local word = not part[2] and part[1]
    if word == 'cycle' then stops.cyclic = true
    elseif word == 'over' or word == 'under' then
      local last = stops[#stops] or S.fail('%s  stands between two stops', word)
      last.pass = word
    else for _, t in ipairs(Refer.stops(net, { part })) do
      t.p, t.pass = t.is_point and t.site or t.middle, pass
      stops[#stops + 1] = t
    end end
  end
  return stops
end

-- does the line pass over or under what it crosses
function Line.pass_of(line) return line.look.over and 'over' or line.look.under and 'under' or nil end

-- the tensors among these that the line runs through, on the straight ways from stop to stop
function Line.runs_through(line, nodes)
  local stops, look, out = line.stops, line.look, {}
  local straight = not (look.smooth or look.bend)
  for i, a in ipairs(stops) do
    local b = stops[i + 1] or stops.cyclic and stops[1] or a
    for _, n in ipairs(nodes) do
      local inside = n.kind == 'tensor' and Space.is_between(n.middle, a.p, straight and b.p or a.p)
      if inside then out[n] = true end
    end
  end
  return out
end

-- paint: what is there gets the style of a line, and so does everything through which it runs
function Line.paint(net)
  for _, line in ipairs(net.drawn) do
    if line.look.paint then line.painted = Line.runs_through(line, net.nodes) end
  end
end

-- take a line into the network
function Line.new(net, line)
  net.drawn[#net.drawn + 1] = line
  line.number, line.pieces = #net.drawn, {}
  return line
end

-- the stops beside the i-th one
function Line.beside(stops, i)
  local n = #stops
  if stops.cyclic then return stops[(i - 2) % n + 1], stops[i % n + 1] end
  return stops[i - 1], stops[i + 1]
end

-- ---------------------------------------------------------------- legs
-- a leg that begins at a site within a tensor and leaves it in any direction
local function free_leg(n, site)
  local l = Space.attach(n, { Space.leg(n, 'wire', 1, { 0, 0, 0 }, site) }, 'wire')[1]
  l.free, l.routed = true, true
  return l
end

-- the leg at a stop: the free one that was named, or a new one
local function leg_at(net, c)
  local n, word = c.node, c.word
  if not word then return free_leg(n, c.p) end
  for _, l in ipairs(Ports.called(n, word)) do if not (l.to or l.routed) then
    l.routed = true
    return l
  end end
  if S.leg(word) ~= word then S.fail('the leg  %s.%s  has a wire', n.text, word) end
  local l = Space.attach(n, Space.face(n, word, Space.direction(word, net.V), 1), word)[1]
  l.routed = true
  return l
end

-- gives a stop at a tensor its legs, one toward each of its neighbours
function Line.anchor(net, stops, i)
  local before, after = Line.beside(stops, i)
  local c = stops[i]
  if before then c.enter = leg_at(net, c) end
  if after then c.leave = leg_at(net, c) end
end

-- A line that meets no tensor begins in a joint: a piece of wire without a length.
local function joint(net, line, c)
  local n = { kind = 'wire', text = '', floating = true, V = net.V, look = {}, sty = {}, asked = {} }
  Space.stand(n, c.p)
  c.enter, c.leave = free_leg(n, c.p), free_leg(n, c.p)
  n.pairs, n.tip, line.joint = { { c.enter, c.leave } }, not line.stops.cyclic, n
  net.nodes[#net.nodes + 1] = n
end

-- ---------------------------------------------------------------- threading
local function give_way(line, l, way)
  way.line, way.from = line, l
  way.smooth, way.bend, way.round = line.look.smooth, line.bend, line.round
  l.way = way
  return way
end

-- the open end of a line at the leg l; back: the line runs from the end to the leg
local function finish(line, l, way, back)
  give_way(line, l, way).back = back
  if #way.stretch == 0 then                        -- it ends a step behind the last wire it crosses
    way.stretch[1] = { pass = Line.pass_of(line), number = back and 0 or #line.stops }
  end
  way.end_at = table.remove(way.via)
  way.text = line.look[back and 'start' or 'end']
  l.label = way.text or l.label
  l.outer = line.acts and (back and 'start' or 'end') or l.word
  line[back and 'first' or 'last'] = l
end

local function lead(line, l, way, m)
  m.way = give_way(line, l, way)
  way.closed = l.node == line.joint and m.node == line.joint
  Space.join(l, m)
  line.pieces[#line.pieces + 1] = l
end

-- Joins the anchors of a line in order.
function Line.thread(net, line)
  local stops, first = line.stops, nil
  for i, c in ipairs(stops) do if c.enter or c.leave then first = first or i end end
  if not first then
    joint(net, line, stops[1])
    first = 1
  end
  local n, from = #stops, stops[first]
  local function new_way() return { via = {}, stretch = {} } end
  local way = new_way()
  local function go(i, p, pass)                    -- from stop i on, or back to it, to the site p
    way.via[#way.via + 1] = p
    way.stretch[#way.stretch + 1] = { pass = pass, number = i }
  end
  for k = first, stops.cyclic and first + n - 1 or n - 1 do
    local a, c = stops[(k - 1) % n + 1], stops[k % n + 1]
    go(k, c.p, a.pass)
    if c.enter then
      table.remove(way.via)
      lead(line, from.leave, way, c.enter)
      from, way = c, new_way()
    end
  end
  if stops.cyclic then return end
  if from.leave then finish(line, from.leave, way, false) end
  way = new_way()
  for i = first - 1, 1, -1 do go(i, stops[i].p, stops[i].pass) end
  if stops[first].enter then finish(line, stops[first].enter, way, true) end
end

-- ---------------------------------------------------------------- wires
-- The options of a wire are those of a tensor.
local function read(net, line)
  line.look, line.sty, line.asked = {}, {}, {}
  line.words, line.untyped = Line.WORDS, true
  W.apply(net.world, line, line.mods)
  local look, sty = line.look, line.sty
  if look.label and line.text == '' and not (look.start or look['end']) then
    S.fail('label=%s  is a side; the text of a wire stands in front of  \\wire', look.label)
  end
  local colour = look.tint and W.colour(look.tint)      -- the name of a line has its colour
  line.side, line.label_style = look.label, W.chain(colour and 'text=' .. colour, sty.label)
  for _, q in ipairs(line.asked) do line.side = q.dir end
  if look.bend then
    local angle = look.bend == true and 30 or look.bend
    line.bend = tonumber(angle) or S.fail('bend=%s is not a number', angle)
  end
  line.style = W.chain(colour, W.chain(sty.wire, sty.tensor))
  for mark in ('></'):gmatch '.' do if look[mark] then line.style = W.chain(line.style, mark) end end
end

local function dress(line, l)
  l.sty, l.label_style, l.label_side = line.style, line.label_style, line.side
end

-- A line has its name once: beside one of its pieces, see notes, or at its open end.
local function write_name(line)
  if line.text == '' or line.joint then return end
  local l = line.pieces[#line.pieces // 2 + 1] or line.last or line.first
  if not l.way.text then l.label, l.named = line.text, l.to and line end
end

-- several straight wires between the same two tensors bend apart
local function part(bundles)
  for _, b in ipairs(bundles) do for i, l in ipairs(b) do
    if #b > 1 and not l.way.bend then
      local side = l.node == b.first and 1 or -1
      l.way.bend = side * (i - (#b + 1) / 2) * 60 / (#b - 1)
    end
  end end
end

local function bundle(bundles, n, m)
  for _, b in ipairs(bundles) do
    if b.first == n and b.second == m or b.first == m and b.second == n then return b end
  end
  bundles[#bundles + 1] = { first = n, second = m }
  return bundles[#bundles]
end

-- the texts  start=i  and  end=j  of a line that begins, or ends, at a tensor
local function write_ends(line)
  local stops, look = line.stops, line.look
  if stops.cyclic and (look.start or look['end']) then S.fail('a closed line has no start and no end') end
  local function write(c, l, text)
    if c.node and l and text then
      l.beside = { text = text, side = line.side, style = line.label_style }
    end
  end
  write(stops[1], stops[1].leave, look.start)
  write(stops[#stops], stops[#stops].enter, look['end'])
end

-- the closed line  p..q  as an ellipse in the rectangle
local function around_ellipse(net, line)
  line.stops, line.look.smooth = Refer.ellipse(net, line.stops), true
  line.stops.cyclic = true
  for _, t in ipairs(line.stops) do t.p, t.pass = t.site, Line.pass_of(line) end
end

-- Where a function places the sites, a straight way leads through all sites between its ends.
local function through_sites(stops)
  local out = { cyclic = stops.cyclic }
  for i, a in ipairs(stops) do
    out[#out + 1] = a
    local b = stops[i + 1] or stops.cyclic and stops[1] or a
    local d = Space.sub(b.p, a.p)
    local steps = math.ceil(math.max(abs(d[1]), abs(d[2]), abs(d[3])) - EPS)
    for k = 1, steps - 1 do
      local p = Space.add(a.p, d, k / steps)
      out[#out + 1] = { is_point = true, name = a.name, p = p, site = p, middle = p, pass = a.pass }
    end
  end
  return out
end

local function draw(net, line, bundles)
  read(net, Line.new(net, line))
  line.stops = Line.stops(net, line.path, Line.pass_of(line))
  if net.opt.map and not line.look.smooth then line.stops = through_sites(line.stops) end
  if line.look.shape == 'ellipse' then around_ellipse(net, line) end
  if #line.stops < 2 then S.fail('a wire needs two ends') end
  for i, c in ipairs(line.stops) do if c.node then Line.anchor(net, line.stops, i) end end
  Line.thread(net, line)
  write_ends(line)
  local all = { line.first, line.last, table.unpack(line.pieces) }
  for _, l in pairs(all) do dress(line, l) end
  write_name(line)
  for _, l in ipairs(line.pieces) do
    local straight = l.free and l.to.free and #l.way.via == 0 and l.node ~= l.to.node
    local lies_on_others = line.look.paint
    if straight and not lies_on_others then table.insert(bundle(bundles, l.node, l.to.node), l) end
  end
  local l = line.pieces[1] or line.last or line.first
  if line.look.name then net.wires[Refer.key(line.look.name)] = l end
  local label = Refer.key(line.text)
  net.labelled[label] = net.labelled[label] or l
end

-- A wire from a tensor to itself,  \wire A, A , is a loop on the side where most room is left: in the
-- middle of the widest angle between two other legs.
local LOOP = { width = 42, length = 1 }           -- half the angle at the tensor; to a control point
local function widest_angle(net, n)
  local angles = {}
  for _, l in ipairs(n.legs) do
    local d = l.free and Space.sub(Way.next(l), Space.place(l)) or l.dir
    if abs(d[1]) + abs(d[net.V]) > EPS then angles[#angles + 1] = math.deg(math.atan(d[net.V], d[1])) end
  end
  if #angles == 0 then return 90 end
  table.sort(angles)
  local best, widest = 90, 0
  for i, a in ipairs(angles) do
    local width = (angles[i + 1] or angles[1] + 360) - a
    if width > widest + EPS then best, widest = a + width / 2, width end
  end
  return best
end

local function loop(net, l)
  local way, p, angle = l.way, Space.place(l), widest_angle(net, l.node)
  way.loop = true
  for i, turn in ipairs { LOOP.width, -LOOP.width } do
    local a, q = math.rad(angle + turn), { p[1], p[2], p[3] }
    q[1], q[net.V] = q[1] + LOOP.length * math.cos(a), q[net.V] + LOOP.length * math.sin(a)
    way.via[i] = q
  end
end

-- all lines  \wire ...
function Line.wires(net, lines)
  local bundles = {}
  for _, line in ipairs(lines) do draw(net, line, bundles) end
  part(bundles)
  for _, line in ipairs(net.drawn) do for _, l in ipairs(line.pieces) do
    if l.node == l.to.node and l.free and l.to.free and #l.way.via == 0 then loop(net, l) end
  end end
end

-- ---------------------------------------------------------------- names
-- Wires that begin in the middle of a tensor, and those that end at a point, have the names of
-- the sides to which they go: up or down, or left or right if they are level.  Ports of one
-- name are counted like all others, from the left or from the top.
local function side_of(V, d)
  if abs(d[2]) <= EPS then return d[1] < 0 and 'left' or 'right' end
  if V == 2 then return d[2] > 0 and 'back' or 'front' end
  return d[2] > 0 and 'up' or 'down'
end

local function name_ports(net, n)
  local V, by = net.V, {}
  for _, l in ipairs(n.legs) do
    local d = l.free and Space.sub(Way.next(l), Space.place(l))
    local path = l.free and Way.path(V, l)
    if path then
      l.port, l.heading = side_of(V, { d[1], d[V] }), path:heading(0)
      by[l.port] = by[l.port] or {}
      table.insert(by[l.port], l)
    end
  end
  for side, list in pairs(by) do
    local count = 0
    for _, l in ipairs(n.legs) do if l.port == side and not l.free then count = count + 1 end end
    local level = side == 'left' or side == 'right'
    table.sort(list, function(l, m)
      if level then return l.heading[2] > m.heading[2] end
      return l.heading[1] < m.heading[1]
    end)
    for i, l in ipairs(list) do l.index = count + i end
  end
end

-- the direction in which the line leaves the picture at its open end
local function outward(V, line, l)
  local path = Way.path(V, l)
  if path then return path:heading(#path) end
  local d = Way.path(V, line.last):heading(0)      -- the first end of a line without a tensor
  return { -d[1], -d[2] }
end

-- the names of the ports of tensors, and the side to which each free end of a line points
function Line.name_ends(net)
  for _, n in ipairs(net.nodes) do if n.kind == 'tensor' then name_ports(net, n) end end
  for _, line in ipairs(net.drawn) do if not line.acts then
    for _, l in pairs { line.first or line.last, line.last } do
      local last = l.on and l.on[#l.on].far or l   -- behind what stands on it
      if l.free then last.outer = side_of(net.V, outward(net.V, line, last)) end
    end
  end end
end

return Line
