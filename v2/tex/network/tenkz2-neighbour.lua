-- tenkz2, neighbours: the legs that a tensor has because others point at it.
--
-- A block has a leg wherever a neighbour points at it.  A tensor that joins the legs of one side to one
-- leg, as  fuse  and  isometry  do, has one for each row or column of that side, but if they do not meet
-- the legs that come, and the cell does not say how many there are, it takes those that come instead.
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Neighbour = {}
local EPS, place = Space.EPS, Space.place

local WORD = {
  { [-1] = 'left', [1] = 'right' }, { [-1] = 'front', [1] = 'back' }, { [-1] = 'down', [1] = 'up' },
}

-- a side of a union is where it is outermost
local function trim(b)
  for i = #b.legs, 1, -1 do
    if not Space.covers(b, place(b.legs[i])) then table.remove(b.legs, i) end
  end
end

-- has b a leg that meets one with this foot and direction?
local function answered(b, foot, a, sign)
  for _, l in ipairs(b.legs) do
    if l.dir[a] * sign < 0 and Space.same(place(l), foot) then return true end
  end
  return false
end

-- the site next to a leg, and the axis and the sign of its direction
local function foot_of(l)
  local a = Space.axis(l.dir)
  if not a then return nil end
  local foot, sign = Space.middle(l), l.dir[a] > 0 and 1 or -1
  foot[a] = foot[a] + sign
  return foot, a, sign
end

-- a tensor in front of which this leg would end, as it has no leg there
local function wall(net, l)
  local foot, a, sign = foot_of(l)
  if not foot then return nil end
  for _, b in ipairs(net.nodes) do
    local solid = b ~= l.node and b.type and not b.floating and b.look.shape ~= 'joint'
    if solid and Space.covers(b, foot) and not answered(b, foot, a, sign) then return b end
  end
end

-- the legs of b that would meet the legs of others which end at it;  .known  if b has this leg,
-- .from  the other tensor
local function answers(net, b)
  local out = {}
  for _, n in ipairs(net.nodes) do if n ~= b then for _, l in ipairs(n.legs) do
    local foot, a, sign = foot_of(l)
    if foot and Space.covers(b, foot) then
      local leg = Space.leg(b, '', 1, Space.neg(l.dir), foot)
      leg.word, leg.known, leg.from = WORD[a][-sign], answered(b, foot, a, sign), n
      out[#out + 1] = leg
    end
  end end end
  return out
end

-- the order of legs on a side: from left to right and from top to bottom
local function in_order(b)
  return function(l, m)
    if l.word ~= m.word then return l.word < m.word end
    local p, q = place(l), place(m)
    return Space.precedes({ p[1], -p[b.V] }, { q[1], -q[b.V] })
  end
end

local function joins(n)
  local one, many = false, false
  for _, p in ipairs(n.type and n.type.ports or {}) do
    if p.count == 1 then one = true elseif p.count == '*' then many = true end
  end
  return one and many
end

-- Pairs the legs of a side with the legs of neighbours that they meet, each with one.
local function pair_up(net, legs)
  local partner, taken, compass = {}, {}, Space.compass()
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do compass.add(l) end end
  for _, l in ipairs(legs) do for _, m in ipairs(compass.facing(l)) do
    local t = not partner[l] and not taken[m] and Space.meets(l, m)
    if t and t <= 1 + EPS then partner[l], taken[m] = m, true end
  end end
  return partner
end

-- does a leg run into a tensor from which one of the legs that come starts?
local function runs_into(l, come)
  local foot = foot_of(l)
  for _, c in ipairs(come) do if foot and Space.covers(c.from, foot) then return true end end
  return false
end

-- The legs of one side, one for each row or column, and those that come there.  Nothing is to be done if
-- each that runs into a neighbour with such a leg has a partner.  Otherwise those that come are the legs,
-- and what looks elsewhere stays.
local function settle(net, n, word, come)
  local old, kept, lost = Ports.with(n, word), {}, false
  if not old[1].of_each then return end
  local partner = pair_up(net, old)
  for _, l in ipairs(old) do
    if not runs_into(l, come) then kept[#kept + 1] = l elseif not partner[l] then lost = true end
  end
  if not lost then return end
  local names = {}
  for i, l in ipairs(old) do names[i] = { l.label, l.inner, l.tie } end
  local new = table.move(kept, 1, #kept, #come + 1, come)
  table.sort(new, in_order(n))
  Ports.remove(n, word)
  for i, l in ipairs(new) do
    local like, name = old[i] or old[1], names[i] or {}
    l.port, l.index, l.arrow, l.sty, l.of_each = like.port, i, like.arrow, like.sty, true
    l.label, l.inner, l.tie = name[1], name[2], name[3]
    n.legs[#n.legs + 1] = l
  end
end

local function take_what_comes(net, n)
  local come = {}
  for _, l in ipairs(answers(net, n)) do
    come[l.word] = come[l.word] or {}
    table.insert(come[l.word], l)
  end
  for word, legs in pairs(come) do if Ports.with(n, word)[1] then settle(net, n, word, legs) end end
end

-- the legs of a side are numbered in their order
local function number(b)
  local count = {}
  table.sort(b.legs, in_order(b))
  for _, l in ipairs(b.legs) do
    count[l.word] = (count[l.word] or 0) + 1
    l.port, l.index = l.word, count[l.word]
  end
end

-- An open leg that ends in front of a tensor without a leg there looks like a wire between them:
-- a warning about the first one.
function Neighbour.unanswered(net)
  for _, l in ipairs(net.open) do
    local b = not l.outer and not l.hidden and wall(net, l)
    if b then
      return ('the leg  %s  of  %s  ends in front of  %s , which has no leg there')
        :format(l.word or '', l.node.text or '', b.text or '')
    end
  end
end

-- Blocks without legs of their own, and tensors that join whatever points at them, get legs where others ask.
function Neighbour.legs(net)
  local blocks = {}
  for _, n in ipairs(net.nodes) do if n.look.auto then blocks[#blocks + 1] = n end end
  for _, b in ipairs(blocks) do
    if b.boxes and #b.boxes > 1 then trim(b) end
    for _, l in ipairs(answers(net, b)) do if not l.known then b.legs[#b.legs + 1] = l end end
    number(b)
  end
  for _, n in ipairs(net.nodes) do if joins(n) then take_what_comes(net, n) end end
end

return Neighbour
