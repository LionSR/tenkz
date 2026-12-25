-- tenkz2, rim: the open legs of a picture, which lie on its sides.
--
--   \circ \at down                a tensor at every open leg of a side,
--   a \at down_3                  another one at the third leg there,
--   b : end \at A.right           and one with a single leg at the open leg of a tensor
--
--   leg    .side                  the side on which it is open: its word, or an end of a string
--          .number                its number there, from top to bottom or from left to right
--          .hidden                there is no wire
--   net    .open .signature       all of them in order, and how many there are on every side
--   n      .cap                   the leg of a tensor that stands at an open leg
--   cap    a cell with .rim       { side =, which = } , or .on, a reference         (see read)
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local Way = require_tenkz 'way'
local M = require_tenkz 'measure'
local Rim = {}

-- What continues at the dots is not an end.
local function goes_on(dots, l)
  for _, n in ipairs(dots) do if Space.covers(n, Space.ahead(l)) then return true end end
  return false
end

local function open_legs(net)
  local open, dots = {}, {}
  for _, n in ipairs(net.nodes) do if n.dots then dots[#dots + 1] = n end end
  for _, n in ipairs(net.nodes) do if not n.dots then for _, l in ipairs(n.legs) do
    if not l.to and l.outer ~= true then
      l.hidden = goes_on(dots, l) or nil
      if not l.hidden then open[#open + 1] = l end
    end
  end end end
  return open
end

local SIDE = { left = 1, right = 2, up = 3, down = 4, back = 5, front = 6, start = 7, ['end'] = 8 }
local CLOSED = S.set 'left right back front'

-- side by side; on the left and right from top to bottom, elsewhere from left to right
local function rank(net, l)
  local whole, V = l.on and l.on.from or l, net.V  -- whatever stands on the wire
  local p = whole.way and Way.far(whole) or Space.place(whole)
  if l.side == 'left' or l.side == 'right' then return { -p[V], -p[5 - V], p[1], l.order or 0 } end
  return { V == 2 and -p[2] or 0, p[1], p[2], p[3], l.order or 0 }
end

-- the open legs in order, with their sides
local function sorted(net)
  local open = open_legs(net)
  for _, l in ipairs(open) do
    l.side = type(l.outer) == 'string' and l.outer or l.word or 'other'
    l.rank = rank(net, l)
  end
  table.sort(open, function(l, m)
    if l.side == m.side then return Space.precedes(l.rank, m.rank) end
    local p, q = SIDE[l.side] or 9, SIDE[m.side] or 9
    if p ~= q then return p < q end
    return l.side < m.side
  end)
  return open
end

-- ---------------------------------------------------------------- caps
-- A tensor with one leg, the only one of the type  end , on the leg l.  A small one stands close by.
local function stand(net, cell, l)
  local n = Cell.read(net, cell)
  if not n.type then S.fail('%s  is no tensor, so it cannot stand at the end of a leg', cell.source) end
  local shape = net.world.shapes[n.look.shape] or {}
  local p = Space.add(Space.place(l), l.dir, shape.class == 'dot' and M.cap or 1)
  Space.stand(n, p)
  n.cap = Space.attach(n, { Space.leg(n, 'out', 1, Space.neg(l.dir), p) }, 'inner')[1]
  Space.join(l, n.cap)
  net.nodes[#net.nodes + 1] = n
end

-- What has one leg ends the leg of a tensor on which it stands; any other tensor lets the wire go on.
local function ends_of_legs(net)
  local caps, rest = {}, {}
  for _, line in ipairs(net.lines) do
    local list = line.on and Cell.kind(net, line) == 'end' and caps or rest
    list[#list + 1] = line
  end
  net.lines = rest
  return caps
end

-- the open legs that a cap is for, and whether it names them
local function legs_of(net, cap, by)
  if cap.on then
    local legs = Refer.legs(Refer.target(net, cap.on))
    for _, l in ipairs(legs) do
      if l.to then S.fail('%s  has one leg, but the wire  %s  goes on', cap.source, cap.on) end
    end
    return legs, true
  end
  local side, which = cap.rim.side, cap.rim.which
  local legs, chosen = by[side] or S.fail('there is no open leg on the side  %s', side), {}
  if not which then return legs, false end
  for i, k in ipairs(which) do
    chosen[i] = legs[k] or S.fail('%s_%g: the number of open legs there is %d', side, k, #legs)
  end
  return chosen, true
end

-- One that names its leg takes it from one that is for the whole side, else the later one counts.
function Rim.close(net, caps)
  for _, cap in ipairs(ends_of_legs(net)) do caps[#caps + 1] = cap end
  if #caps == 0 then return end
  local open, by, cap_of, named = sorted(net), {}, {}, {}
  for _, l in ipairs(open) do
    by[l.side] = by[l.side] or {}
    table.insert(by[l.side], l)
  end
  for _, cap in ipairs(caps) do
    local legs, own = legs_of(net, cap, by)
    for _, l in ipairs(legs) do if own or not named[l] then cap_of[l], named[l] = cap, own end end
  end
  for _, l in ipairs(open) do if cap_of[l] then stand(net, cap_of[l], l) end end
end

-- ---------------------------------------------------------------- names
-- A name written at the other end of an open wire stands at the open end, wherever the wire goes first.
local function name_open_end(l)
  local at = l
  while at and not l.label do
    local from = Way.across(at)
    at = from and from.to
    if at and at.label then l.label, l.written_by, at.label = at.label, at.written_by, nil end
  end
end

-- left={i,j}  names the open legs of a side: every name must have its leg
local function names_have_legs(net, count)
  for _, side in ipairs(S.sorted(Space.OPPOSITE)) do
    local texts = net.opt[side]
    for i, text in ipairs(type(texts) == 'string' and texts ~= 'none' and S.list(texts) or {}) do
      if text ~= '' and i > (count[side] or 0) then
        S.fail('%s={%s}:  more names than open legs;  there are %d', side, texts, count[side] or 0)
      end
    end
  end
end

-- the names of the open legs, by side and number, and the texts at them:  .open
function Rim.name(net)
  local count, signature = {}, {}
  net.open = {}
  for _, l in ipairs(sorted(net)) do
    name_open_end(l)
    local bare = net.opt.closed and CLOSED[l.side] or net.opt[l.side] == 'none'
    if bare and not l.outer then l.hidden = true
    else
      count[l.side] = (count[l.side] or 0) + 1
      l.number = count[l.side]
      local texts = net.opt[l.side]                -- left={i,j} names the open legs of a side
      local text = type(texts) == 'string' and S.list(texts)[l.number]
      if text and not l.label then Ports.write(l, text) end
      net.open[#net.open + 1] = l
    end
  end
  names_have_legs(net, count)
  for side, n in pairs(count) do signature[#signature + 1] = side .. ' ' .. n end
  table.sort(signature)
  net.signature = table.concat(signature, ', ')
end

return Rim
