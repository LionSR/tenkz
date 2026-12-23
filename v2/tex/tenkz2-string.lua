-- tenkz2, strings: a line of operators through a network, on the routes of  route .
--
--   O \along (.5,1.5), (4.5,1.5)       an operator, a bead, on every wire that is crossed
--   O \around (2,2)                    a closed string
--   a : over \along (1,1), (3,2)       a line without operators that passes over everything
--
--   string  .text .label .look .sty    as of a tensor
--           .along .around             what was written
--           .path                      its way: stops, with .tensor where a bead stands
--           .start .last               its first and last stop at a wire or a tensor, if any
--           .pieces                    the legs at which its pieces begin
--           .written                   are the beads large enough for the name?
--   stop    .enter .leave              the legs along the string, of the bead or of the tensor
--                                      at which the string ends or through which it passes
--   leg     .string                    the number of its string
--           .via                       the points up to the next leg         (see wires, course)
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Cell = require_tenkz 'cell'
local Read = require_tenkz 'read'
local Space = require_tenkz 'space'
local Refer = require_tenkz 'refer'
local Route = require_tenkz 'route'
local OnWire = require_tenkz 'onwire'
local String = {}
W.word 'loop'

Read.clause('along', 'around')

-- ---------------------------------------------------------------- reading
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
local WORDS = { over = true, under = true, ['>'] = true, ['<'] = true }

function String.read(net)
  local strings, w = net.strings, net.world
  for _, s in ipairs(net.lines) do if s.along or s.around then
    strings[#strings + 1] = s
  end end
  for _, n in ipairs(net.nodes) do if n.look.loop then        -- loop=O  is a string around one tensor
    local text = n.look.loop
    strings[#strings + 1] = { text = text, mods = {}, around = '', box = n }
  end end
  for k, s in ipairs(strings) do
    s.label, s.look, s.sty, s.asked, s.words = S.label(s.text), {}, {}, {}, WORDS
    Cell.dress(net, s, 'bead', (w.names[net.scope] or {})[S.key(s.label)] or {}, s.mods)
    s.look.tint = s.look.tint or COLOURS[(k - 1) % #COLOURS + 1]
    s.written = (w.shapes[s.look.shape] or {}).class == 'label'
  end
end

local function box_around(net, s)
  if s.box then return s.box end
  local boxes = {}
  for _, range in ipairs(s.around) do for _, item in ipairs(range) do
    local t = Refer.target(net, item)
    boxes[#boxes + 1] = t.node or S.fail('there is no tensor at  %s', t.name)
  end end
  return Space.hull(boxes)
end

-- Finds the way of a string and returns the stops where it needs a bead.
function String.find(net, s)
  local pass = s.look.over and 'over' or s.look.under and 'under' or nil
  if s.around then s.path = Route.around(net, box_around(net, s), pass)
  else s.path = Route.along(net, s.along, s.text, pass) end
  if #s.path < 2 and not s.path[1].leg then S.fail('the string %s goes nowhere', s.text) end
  local beads = {}
  for _, c in ipairs(s.path) do if c.leg then beads[#beads + 1] = c end end
  return beads
end

-- ---------------------------------------------------------------- beads
-- The direction of the string where it crosses the wire of c: the one of its way, or normal to
-- the wire, toward the next stop.  Also the side of the wire's vector on which that is.
local function direction(c, before, after, V)
  local x, y, ahead = c.v[1], c.v[V], c.dir or Space.sub(after.p, before.p)
  if x == 0 and y == 0 then S.fail('no string can cross the leg  %s , which leaves its plane', c.leg.word) end
  local side = -y * ahead[1] + x * ahead[V] >= 0 and 1 or -1
  local d = { 0, 0, 0 }
  if c.dir then d[1], d[V] = ahead[1], ahead[V] else d[1], d[V] = -y * side, x * side end
  local len = math.sqrt(d[1] * d[1] + d[V] * d[V])
  return { d[1] / len, d[2] / len, d[3] / len }, side
end

local function bead(net, k, i, before, after)
  local s, c = net.strings[k], net.strings[k].path[i]
  local tau, side = direction(c, before, after, net.V)
  local n = {
    kind = 'tensor', id = 'string ' .. k .. ',' .. i, string = k,
    label = s.label, text = s.written and s.text or '', look = s.look, sty = s.sty, tinted = true, asked = {},
  }
  local leg = OnWire.stand(net, n, c, side > 0 and 'down' or 'up', side > 0 and 'up' or 'down')
  c.enter, c.leave = leg('left', Space.neg(tau), 'start'), leg('right', tau, 'end')
  c.enter.string, c.leave.string = k, k
end

-- a string at a tensor takes a leg there, which is no leg of the network
local function anchor(k, c)
  local l = Space.leg(c.node, 'string', 1, { 0, 0, 0 }, c.p)
  l.string, l.outer = k, true
  c.node.legs[#c.node.legs + 1] = l
  return l
end

-- ---------------------------------------------------------------- threading
-- the string from the leg l through some points to the leg m
local function lead(l, points, m)
  if #points > 0 then l.via = points end
  Space.join(l, m)
  l.routed, m.routed, l.begins, m.begins = true, true, true, false
end

-- the open end of a string at the leg l, through some points to the last of them; without
-- points it is a step long
local function finish(l, points, side)
  if #points == 0 and l.port == 'string' then return end      -- it ends at a tensor
  l.outer, l.end_at, l.begins = side, table.remove(points), side == 'end'
  if #points > 0 then l.via = points end
end

-- gives every stop at a wire or a tensor its legs; returns the number of the first one
local function give_legs(net, k)
  local path, first = net.strings[k].path, nil
  local m = #path
  local function stop(i) return path[path.cyclic and (i - 1) % m + 1 or math.max(1, math.min(m, i))] end
  for i, c in ipairs(path) do
    if c.leg then bead(net, k, i, stop(i - 1), stop(i + 1))
    elseif c.node then
      if i > 1 or path.cyclic then c.enter = anchor(k, c) end
      if i < m or path.cyclic then c.leave = anchor(k, c) end
    end
    first = first or (c.leg or c.node) and i
  end
  return first
end

-- > or <  in the middle piece of a string
local function mark(s)
  local l = s.pieces[#s.pieces // 2 + 1]
  if l then l.arrow = s.look['>'] and '>' or s.look['<'] and '<' or nil end
end

-- Gives the stops of the string k their legs and joins them.
function String.thread(net, k)
  local s = net.strings[k]
  local path, first = s.path, give_legs(net, k)
  if not first then return end                     -- a line that meets nothing
  local from, points = path[first], {}
  s.start, s.pieces = from, {}
  for i = first + 1, path.cyclic and first + #path or #path do
    local c = path[(i - 1) % #path + 1]
    if c.leg or c.node then
      lead(from.leave, points, c.enter)
      s.pieces[#s.pieces + 1] = from.leave
      from, points = c, {}
    else points[#points + 1] = c.p end
  end
  s.last = from
  if not path.cyclic then
    if from.leave then finish(from.leave, points, 'end') end
    local before = {}
    for i = first - 1, 1, -1 do before[#before + 1] = path[i].p end
    if s.start.enter then finish(s.start.enter, before, 'start') end
    if #s.pieces == 0 then s.pieces[1] = from.leave or from.enter end
  end
  mark(s)
end

return String
