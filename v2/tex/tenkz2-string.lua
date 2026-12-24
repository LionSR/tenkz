-- tenkz2, strings: a line of operators through a network, on the routes of  route .
--
--   O \along (.5,1.5), (4.5,1.5)       an operator, a bead, on every wire that is crossed
--   O \around (2,2)                    a closed string
--   a : over \along (1,1), (3,2)       a line without operators that passes over everything
--
--   string  a line that acts                                                        (see line)
--           .along .around             what was written
--           .label                     its operator
--           .written                   are the beads large enough for the name?
--           .beads                     the stops with a bead
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Cell = require_tenkz 'cell'
local Read = require_tenkz 'read'
local Space = require_tenkz 'space'
local Refer = require_tenkz 'refer'
local Line = require_tenkz 'line'
local Route = require_tenkz 'route'
local OnWire = require_tenkz 'onwire'
local M = require_tenkz 'measure'
local String = {}
W.word 'loop'

Read.clause('along', 'around')

-- ---------------------------------------------------------------- reading
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }

-- Of the styles of a string those of lines,  dashes , heavy , -> , are for it, the others for its operators.
local LINE = S.set 'dashes dots heavy wavy double tube ribbon'
local function sort_styles(list)
  local line, others = {}, {}
  for _, word in ipairs(S.list(list)) do
    local to = (LINE[word:match '^%a+'] or word:find '^%p*%-%p*$') and line or others
    to[#to + 1] = word
  end
  return table.concat(line, ','), table.concat(others, ',')
end

-- the colour that a style names
local function colour_in(w, style)
  for _, o in ipairs(S.options(style or '')) do if w.colours[o.key] and not o.value then return o.key end end
end

local function has_wires(net)
  for _, n in ipairs(net.nodes) do if #n.legs > 0 then return true end end
  return false
end

-- the strings of a picture, from its lines and from  loop=
function String.read(net)
  local strings, w = {}, net.world
  for _, s in ipairs(net.lines) do if s.along or s.around then
    strings[#strings + 1] = s
  end end
  for _, n in ipairs(net.nodes) do if n.look.loop then        -- loop=O  is a string around one tensor
    strings[#strings + 1] = { text = n.look.loop, mods = {}, around = '', box = n }
  end end
  if #strings > 0 and not has_wires(net) then
    S.fail('the string  %s  has no network to go through; a line of its own is a  \\wire', strings[1].text)
  end
  for k, s in ipairs(strings) do
    s.label, s.look, s.sty, s.asked, s.words = S.label(s.text), {}, {}, {}, Line.WORDS
    Cell.dress(net, s, 'bead', S.named(w.names[net.scope], s.text) or {}, s.mods)
    local common, style = net.st.sty.string, nil
    s.look.tint = s.look.tint or colour_in(w, common) or COLOURS[(k - 1) % #COLOURS + 1]
    style, s.sty.tensor = sort_styles(s.sty.tensor)
    style = W.chain(W.chain(s.sty.string, s.sty.bond), style)
    s.style = W.chain(W.chain(common, s.look.tint), style)
    s.written = (w.shapes[s.look.shape] or {}).class == 'label'
    s.acts, s.round = true, M.bend
    Line.new(net, s)
  end
  return strings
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
  local pass = Line.pass_of(s)
  if s.around then
    s.stops = Route.around(net, box_around(net, s), pass)
    s.look.smooth = true
  else s.stops = Route.along(net, s.along, s.text, pass) end
  s.beads = {}
  for _, c in ipairs(s.stops) do if c.leg then s.beads[#s.beads + 1] = c end end
  if #s.stops < 2 and not s.beads[1] then S.fail('the string %s goes nowhere', s.text) end
  return s.beads
end

-- ---------------------------------------------------------------- beads
-- The direction of the string where it crosses the wire of c: the one of its way, or normal to
-- the wire, toward the next stop.  Also the side of the wire on which that is.
local function direction(c, before, after, V)
  local x, y, ahead = c.v[1], c.v[V], c.dir or Space.sub(after.p, before.p)
  if x == 0 and y == 0 then S.fail('no string can cross the leg  %s , which leaves its plane', c.leg.word) end
  local side = -y * ahead[1] + x * ahead[V] >= 0 and 1 or -1
  local d = { 0, 0, 0 }
  if c.dir then d[1], d[V] = ahead[1], ahead[V] else d[1], d[V] = -y * side, x * side end
  local len = math.sqrt(d[1] * d[1] + d[V] * d[V])
  return { d[1] / len, d[2] / len, d[3] / len }, side
end

local function bead(net, s, i)
  local c = s.stops[i]
  local before, after = Line.beside(s.stops, i)
  local tau, side = direction(c, before or c, after or c, net.V)
  local n = {
    kind = 'tensor', id = 'string ' .. s.number .. ',' .. i, line = s,
    label = s.label, text = s.written and s.text or '', look = s.look, sty = s.sty, tinted = true, asked = {},
  }
  local leg = OnWire.stand(net, n, c, side > 0 and 'down' or 'up', side > 0 and 'up' or 'down')
  c.enter, c.leave = leg('left', Space.neg(tau), 'start'), leg('right', tau, 'end')
end

-- Gives the stops of a string their legs and joins them.
function String.thread(net, s)
  for i, c in ipairs(s.stops) do
    if c.leg then bead(net, s, i) elseif c.node then Line.anchor(net, s.stops, i) end
  end
  Line.thread(net, s)
  local l = s.pieces[#s.pieces // 2 + 1] or s.last or s.first       -- > or <  in the middle
  l.arrow = s.look['>'] and '>' or s.look['<'] and '<' or nil
end

return String
