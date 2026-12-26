-- tenkz2, layers: which way an operator is read.
--
-- An operator is read as it is drawn, with its output above and its input below; a gate on two sites that
-- stands on its corner has  flow={left-up, down-right} .  In a picture with layers some parts hang:
--   Between a ket and a bra an operator takes the ket to the bra, whichever of the two is drawn on top.
--   \bar A  is a bra if there is a ket on its wires or if its leg points down; else it is the ket with
--   conjugate entries.
--   \bar T  on a wire with  T  is the mirror image of  T  if it has bonds:  above or below it, upside down;
--   beside it, if they are gates and outputs meet outputs, with left and right exchanged.  A matrix has no
--   bonds:  its mirror image is  M^\dagger , and  \bar M  is the complex conjugate and nothing else.
-- What closes an open leg is neither a ket nor a bra and says nothing.  Only port names change, not legs, and
-- mark=right , which shows where this leg of it is.
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Cell = require_tenkz 'cell'
local N = require_tenkz 'net'
W.word 'flow'

local BOND = S.set 'left right back front'

-- the legs that are no bonds, one for each port; and are there bonds
local function outer_legs(n)
  local outer, bonds = {}, false
  for _, l in ipairs(n.legs) do
    if BOND[l.port] and l.dir[3] == 0 and not n.look.flow then bonds = true
    else outer[l.port] = outer[l.port] or l end
  end
  return outer, bonds
end

-- the ways through an operator:  { from, to } .  On an upright wire a matrix is one.
local function ways_through(n, outer)
  local flow = n.look.flow                         -- the word alone:  down-up
  if flow then return Cell.pairing('flow', flow == true and 'down-up' or flow) end
  if outer.up and outer.down then return { { 'down', 'up' } } end
  if outer.left and outer.right then
    return outer.left.dir[3] > 0 and { { 'right', 'left' } } or { { 'left', 'right' } }
  end
end

-- What stands on the wires between the layers, an operator or a vector, which has legs of one kind:
--   .n .bar     its node; does its name have a bar
--   .out[p]     1 if its port p is an output, -1 if it is an input
--   .turn[p]    of an operator: the port at the other end of the way through p
--   .aside[p]   of a gate on two sites: the port of the same kind at the other site
--   .bonds      of an operator: does it have bonds, too
--   .port .down of a vector: its port, and do its legs point down
--   .bra        of a vector: is it  \psi^\dagger  or  \langle x|
local function describe(n)
  local outer, bonds = outer_legs(n)
  local label, bar = S.bar(n.label)
  local ways, t = ways_through(n, outer), { n = n, bar = bar, out = {} }
  if ways then
    t.turn, t.bonds = {}, bonds or n.look.flow
    for i, way in ipairs(ways) do
      local from, to, other = way[1], way[2], ways[3 - i]
      t.turn[from], t.turn[to], t.out[from], t.out[to] = to, from, -1, 1
      if #ways == 2 then t.aside = t.aside or {}; t.aside[from], t.aside[to] = other[1], other[2] end
    end
    return t
  end
  local port, leg = next(outer)
  if port and not next(outer, port) and (port == 'up' or S.is_vector(n.text)) then
    t.port, t.down, t.out[port] = port, leg.dir[3] < 0, 1
    t.bra = select(3, S.transposed(label)) or n.text:match '^\\langle%A' ~= nil
    return t
  end
end

-- do they point to the same side?
local function same_side(l, m)
  return l.dir[1] * m.dir[1] + l.dir[2] * m.dir[2] + l.dir[3] * m.dir[3] > 0
end

-- the leg at the other end of a wire, through wire cells
local function partner(l, through)
  for _ = 1, 1000 do
    l = l and l.to
    if not l or l.node.kind == 'tensor' then return l end
    l = through[l]
  end
end

-- read it the other way round;  n.swapped[port]  is the name that a leg has now
local function turn(n, back)
  for _, l in ipairs(n.legs) do l.port = back[l.port] or l.port end
  n.swapped = back
end

-- all that is joined to  t ;  meet(l)  is what stands at the other end of the leg  l  and the leg there
local function joined(t, meet, seen)
  local all = { t }
  seen[t] = true
  for _, u in ipairs(all) do
    for _, l in ipairs(u.n.legs) do
      local v = u.out[l.port] and meet(l)
      if v and not seen[v] then seen[v], all[#all + 1] = true, v end
    end
  end
  return all
end

-- Is \bar A a bra?  And the mirror image of a tensor with bonds has its outputs where that has its inputs.
local function decide(all)
  local ket, layer = false, false
  for _, t in ipairs(all) do
    ket = ket or not (t.turn or t.bar or t.bra)
    layer = layer or t.bonds and not t.bar
  end
  for _, t in ipairs(all) do
    t.sign = t.bonds and t.bar and layer and -1 or 1
    if t.port then
      t.bra = t.bra or t.bar and (ket or t.down)
      t.out[t.port] = t.bra and -1 or 1
    end
  end
end

-- the operators on the wires of the vector  t :  an output is joined to an input
local function read_from(t, meet, read)
  local all = { t }
  for _, u in ipairs(all) do
    for _, l in ipairs(u.n.legs) do
      local v, m
      if u.out[l.port] then v, m = meet(l) end
      if v and v.turn and not read[v] then
        read[v], all[#all + 1] = true, v
        if v.sign * v.out[m.port] == u.sign * u.out[l.port] then turn(v.n, v.turn) end
      end
    end
  end
end

-- does a gate stand beside its conjugate, outputs at outputs?
local function beside(all, meet)
  for _, t in ipairs(all) do
    for _, l in ipairs(t.sign < 0 and t.aside and t.n.legs or {}) do
      local u, m = meet(l)
      if u and u.aside and not u.bar then return u.out[m.port] == t.out[l.port] end
    end
  end
end

-- A vector is upright if it is a ket with its legs up or a bra with its legs down.  Those come first.
local function read_layers(all, meet)
  local read = {}
  decide(all)
  for _, upright in ipairs { true, false } do
    for _, t in ipairs(all) do
      if t.port and (not t.bra ~= t.down) == upright then read_from(t, meet, read) end
    end
  end
  local how = beside(all, meet) and 'aside' or 'turn'
  for _, t in ipairs(all) do if t.sign < 0 and not read[t] then turn(t.n, t[how] or t.turn) end end
end

N.hook('done', function(net)
  local at, order, through, seen = {}, {}, {}, {}
  for _, n in ipairs(net.nodes) do
    for _, p in ipairs(n.pairs or {}) do through[p[1]], through[p[2]] = p[2], p[1] end
    if n.kind == 'tensor' and n.type and not n.cap and not n.bend then
      at[n] = describe(n)
      order[#order + 1] = at[n]
    end
  end
  -- a wire that turns back is the end of the layers:  what stands on a cup is read as it is drawn
  local function meet(l)
    local m = partner(l, through)
    local t = m and at[m.node]
    if t and t.out[m.port] and not same_side(l, m) then return t, m end
  end
  for _, t in ipairs(order) do
    if not seen[t] then read_layers(joined(t, meet, seen), meet) end
  end
end)
