-- tenkz2, wires that are drawn on purpose:
--
--   \wire A, (1,2), (2,2), B.left, C : options
--
-- joins A to B and B to C.  Points between two tensors are corners of the wire, points at the
-- ends of the line are open ends.  A line without tensors is a wire that joins nothing.  With
-- name=e  the wire, or the first piece of the line, is called  e .
--
--   leg    .via .smooth         the corners, in order from this leg, and whether to round them
--          .begins              the wire was written from this leg to the other
--          .bend .over          an angle; the wire passes over everything it meets
--          .end_at              the site of an open end
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local Wires = {}

-- ---------------------------------------------------------------- options
-- The options of a wire are those of a tensor, only its label is a text.  Returns
--   wire   .text .label_style .side      the label and where it stands
--          .style .tint .arrow           of the line
--          .bend .smooth .over .name
local WORDS = { smooth = true, over = true, bend = true, ['>'] = true, ['<'] = true, ['/'] = true }
local function options(net, line)
  local wire = { text = line.text ~= '' and line.text or nil }
  local rest = {}
  for _, o in ipairs(line.mods) do
    if o.key == 'label' then wire.text, wire.label_style = o.value or wire.text, o.style
    else rest[#rest + 1] = o end
  end
  local read = { look = {}, sty = {}, asked = {}, words = WORDS }
  W.apply(net.world, read, rest)
  local look, sty = read.look, read.sty
  wire.side, wire.name, wire.smooth, wire.over = look.label, look.name, look.smooth, look.over
  for mark in ('></'):gmatch '.' do if look[mark] then wire.arrow = mark end end
  if look.bend then
    local angle = look.bend == true and 30 or look.bend
    wire.bend = tonumber(angle) or S.fail('bend=%s is not a number', angle)
  end
  for _, q in ipairs(read.asked) do wire.side = q.dir end
  wire.style = W.chain(look.tint and W.colour(look.tint), W.chain(sty.wire, sty.tensor))
  return wire
end

-- ---------------------------------------------------------------- legs
-- a leg of the tensor `from' toward the site `to': the free one that was named, or one that
-- begins in the middle of the tensor
local function leg_toward(net, from, to)
  local n, word = from.node, from.word
  if not word then
    n.wires = (n.wires or 0) + 1
    local l = Space.leg(n, 'wire', n.wires, Space.sub(to, from.middle), n.middle)
    l.word = 'wire'
    n.legs[#n.legs + 1] = l
    return l
  end
  for _, m in ipairs(n.legs) do if m.word == word and not m.to then return m end end
  local l = Space.face(n, word, Ports.vector(word, net.V), 1)[1]
  l.word = word
  n.legs[#n.legs + 1] = l
  return l
end

local function dress(l, wire)
  l.sty = wire.style
  l.label, l.label_style, l.label_side = wire.text or l.label, wire.label_style, wire.side
  l.over, l.arrow = wire.over, wire.arrow or l.arrow
end

-- the wire from one stop to the next one, through the sites in between
local function connect(net, wire, from, via, to)
  local first, last = via[1] or to.middle, via[#via] or from.middle
  local l = from.node and leg_toward(net, from, first)
  local m = to.node and leg_toward(net, to, last)
  if l then dress(l, wire) end
  if m then dress(m, wire) end
  local start = l or m
  start.begins, start.smooth = l ~= nil, wire.smooth
  if #via > 0 then start.via = l and via or Space.backwards(via) end
  if l and m then
    m.arrow = nil
    Space.join(l, m)
    l.routed, m.routed = true, true
    if not from.word and not to.word and #via == 0 then l.bend = wire.bend end
  else start.outer, start.end_at = start.word, (l and to or from).middle end
  return l and m and l
end

-- several straight wires between the same two tensors bend apart
local function part(bundles)
  for _, b in ipairs(bundles) do for i, l in ipairs(b) do
    if #b > 1 and not l.bend then
      local side = l.node == b.first and 1 or -1
      l.bend = side * (i - (#b + 1) / 2) * 60 / (#b - 1)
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

-- ---------------------------------------------------------------- lines
-- a line that meets no tensor
local function bare(net, wire, stops, closed)
  local corners, boxes = {}, {}
  for i, t in ipairs(stops) do corners[i], boxes[i] = t.middle, Space.box(t.middle, t.middle) end
  local all = Space.hull(boxes)
  wire.look, wire.sty = { mark = 'path' }, {}
  net.marks[#net.marks + 1] = { kind = 'mark', text = wire.text or '', wire = wire, look = wire.look,
    sty = wire.sty, corners = corners, closed = closed, at = {}, lo = all.lo, hi = all.hi }
end

local function draw_line(net, line, bundles)
  local wire, path, tensors = options(net, line), line.path, 0
  local closed = #path == 1 and path[1][2] ~= nil              -- a rectangle
  if path[#path][1] == 'cycle' then
    closed = true
    path[#path] = nil
  end
  local stops = Refer.stops(net, path)
  for _, t in ipairs(stops) do if t.node then tensors = tensors + 1 end end
  if #stops < 2 then S.fail('a wire needs two ends') end
  if tensors == 0 then return bare(net, wire, stops, closed) end
  if closed then stops[#stops + 1] = stops[1] end
  local from, via = stops[1], {}
  for i = 2, #stops do
    local to = stops[i]
    if to.node or i == #stops then
      local l = connect(net, wire, from, via, to)
      if l and wire.name then
        net.wires[Refer.key(wire.name)], wire.name = l, nil
      end
      local straight = l and #via == 0 and not from.word and not to.word
      if straight then table.insert(bundle(bundles, from.node, to.node), l) end
      from, via = to, {}
    else via[#via + 1] = to.middle end
  end
end

function Wires.draw(net, lines)
  local bundles = {}
  for _, line in ipairs(lines) do draw_line(net, line, bundles) end
  part(bundles)
end

return Wires
