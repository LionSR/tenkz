-- tenkz2, references: calling tensors and wires that are already there.
--
-- A tensor is called by its name, its label or a site it covers; a leg by the tensor and the
-- word or the direction of the leg; the wire between two tensors by both:
--   A   (2,1)   A.right   (2,1).up   A.up_2   A.(1,-1)   A--B
-- and the way from tensor to tensor by all of them,  A--B--C .  A wire is also called by its name or
-- its label, as a tensor.  A name comes before a label, and the label of a tensor before that of a wire.
--
--   target  .name .node .word       what was called, the tensor and the word for the leg
--           .leg                    the leg, if a wire was called
--           .ends .goes_on          the two targets that  A--B  joins; is it a further stretch of a way?
--           .site                   the point or the middle of the tensor or of the wire
--           .middle                 the middle of the tensor, or the point
--           .range                  the box from here to the other end of  A..C
local S = require_tenkz 'syntax'
local Spell = require_tenkz 'spell'
local Number = require_tenkz 'number'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Refer = {}

-- names are compared as mathematics:  p_1  is  p_{1}
function Refer.key(name) return S.key(S.label(name)) end

-- the tensor called  name=q , or the only one with this label
function Refer.named(net, who)
  if who:sub(1, 1) == '(' then return nil end
  local key, found = Refer.key(who), {}
  if net.names[key] then return net.names[key] end
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and S.key(n.label) == key then found[#found + 1] = n end
  end
  if #found > 1 then
    S.fail('which  %s ?  There are %d of them: call one by its site, or give it a name=', who, #found)
  end
  return found[1]
end

local function called(net)
  local names = {}
  for _, n in ipairs(net.nodes) do if n.kind == 'tensor' then names[n.look.name or n.text] = true end end
  return names
end

-- the tensor with its middle at a site, or else the last one that covers it
local function tensor_at(net, p)
  local found
  for _, n in ipairs(net.nodes) do if n.type then
    if Space.same(n.middle, p) then return n end
    if Space.covers(n, p) then found = n end
  end end
  return found
end

local function at_point(net, item)
  local p, block = Space.site(item, net.V), Space.block(item, net.V)
  local n = tensor_at(net, p)
  local name = ('(%g,%g)'):format(p[1], p[net.V])
  return { node = n, name = name, site = p, block = block, middle = n and n.middle or p, is_point = true }
end

-- the wire at the leg l between two tensors, or without it the point between them
local function wire(name, a, b, l)
  local p = Space.middle { lo = a, hi = b }
  return { name = name, site = p, middle = p, leg = l }
end

-- the first wire between two tensors
local function between(net, who, other)
  local a, b = Refer.target(net, who), Refer.target(net, other)
  local t = wire(who .. '--' .. other, a.middle, b.middle)
  t.ends = { a, b }
  for _, l in ipairs(a.node and b.node and a.node.legs or {}) do
    if l.to and l.to.node == b.node then t.leg = t.leg or l end
  end
  return t
end

-- What  \on ,  \wire  and other clauses mean by an item, which is a site or a text:
--   .site .middle   where it is, and the middle of what stands there
--   .node .name     the tensor there, and what the item calls it;  .word  the leg that it names
--   .leg .ends      a wire by one of its legs, and the two targets between which it goes
--   .block          a box of sites
--   .is_point       it is given by its coordinates
function Refer.target(net, item)
  if type(item) == 'table' then return at_point(net, item) end
  local key = Refer.key(item)
  local l = net.wires[key] or not Refer.named(net, item) and net.labelled[key]
  if l then return wire(item, l.node.middle, l.to and l.to.node.middle or l.way.end_at, l) end
  local a, b = item:match '^(.-)%-%-(.*)$'
  if a then return between(net, S.trim(a), S.trim(b)) end
  local who, word = S.leg_of(item)
  who = who or S.trim(item)
  local t
  if Number.is_point(who) then t = at_point(net, Number.point(who))
  else
    local n = Refer.named(net, who) or Spell.fail('tensor', who, called(net))
    t = { node = n, name = who, site = n.middle, middle = n.middle }
  end
  t.word = word
  return t
end

-- The legs that a word calls: by the word itself, or else by the direction it means.  Seen
-- from above, up on paper is back.
local ABOVE = { up = 'back', down = 'front' }
local function legs_of(n, word, name)
  local found, words = {}, {}
  local function collect(fits)
    for _, l in ipairs(n.legs) do if fits(l) then found[#found + 1] = l end end
  end
  collect(function(l) return l.word == word or l.port == word end)
  if #found > 0 then return found end
  word = n.V == 2 and ABOVE[word] or word
  if Ports.is_direction(word) then
    local d = Ports.vector(word, n.V)
    collect(function(l) return Space.same(l.dir, d) end)
  end
  if #found > 0 then return found end
  for i, l in ipairs(n.legs) do words[i] = l.word end
  S.fail('there is no leg  %s  at  %s , only  %s', word, name, table.concat(words, ', '))
end

-- the legs that a target calls, those of a side in the order of their numbers in  A.up_{1,4}
function Refer.legs(target)
  if target.leg then return { target.leg } end
  if not target.node then S.fail('there is no tensor at  %s', target.name) end
  local word, _, which = S.leg(target.word)
  local legs, chosen = legs_of(target.node, word, target.name), {}
  if not which then return legs end
  for i, k in ipairs(Number.values(which)) do
    for _, l in ipairs(legs) do if Space.line_of(l) == k then chosen[i] = l end end
    if not chosen[i] then S.fail('there is no leg  %s_%g  at  %s', word, k, target.name) end
  end
  return chosen
end

-- the word for the direction that is nearest to d
function Refer.toward(d, V)
  local best, most
  for _, word in ipairs { 'right', 'left', V == 2 and 'back' or 'up', V == 2 and 'front' or 'down' } do
    local v = Ports.vector(word, V)
    local k = v[1] * d[1] + v[2] * d[2] + v[3] * d[3]
    if not most or k > most then best, most = word, k end
  end
  return best
end

-- ---------------------------------------------------------------- \face and \on
-- after how many sites a periodic direction begins again
local function periods(net)
  local period = {}
  for a in pairs(net.periodic) do
    local values, seen, step = {}, {}, math.huge
    for _, n in ipairs(net.nodes) do
      local x = math.floor(n.middle[a] * 1000 + .5) / 1000
      if not seen[x] then seen[x], values[#values + 1] = true, x end
    end
    table.sort(values)
    for i = 2, #values do step = math.min(step, values[i] - values[i - 1]) end
    if #values > 1 then period[a] = { first = values[1], length = values[#values] - values[1] + step } end
  end
  return period
end

-- the tensor with its middle at the point p, which may be beyond a periodic boundary
local function stands_at(net, p, period)
  p = Space.copy(p)
  for a, k in pairs(period) do p[a] = k.first + (p[a] - k.first + Space.EPS) % k.length - Space.EPS end
  for _, n in ipairs(net.nodes) do if n.type and Space.same(n.middle, p) then return n end end
end

-- the four corners of the rectangle from p to q, once around
local function rectangle(p, q)
  local a, b
  for k = 1, 3 do if math.abs(p[k] - q[k]) > Space.EPS then a, b = a or k, a and k end end
  if not b then S.fail('p..q  in a \\face are two opposite corners of a rectangle') end
  local r, s = Space.copy(p), Space.copy(q)
  r[a], s[a] = q[a], p[a]
  return { p, r, q, s }
end

-- what a list of references means where a line goes from one to the next; a range is a way
-- around a rectangle
function Refer.stops(net, list)
  local out = {}
  for _, part in ipairs(list) do
    local a, b = Refer.target(net, part[1]), part[2] and Refer.target(net, part[2])
    if b then
      for _, p in ipairs(rectangle(a.middle, b.middle)) do out[#out + 1] = at_point(net, p) end
    else out[#out + 1] = a end
  end
  return out
end

-- the ellipse in a rectangle whose corners are these stops: twelve points of it
function Refer.ellipse(net, corners)
  if #corners ~= 4 then S.fail('an ellipse is written  p..q , the rectangle around it') end
  local p, out = {}, {}
  for i, t in ipairs(corners) do p[i] = t.is_point and t.site or t.middle end
  local middle = Space.add(p[1], Space.sub(p[3], p[1]), .5)
  for k = 1, 12 do
    local a = math.rad(30 * k)
    local site = Space.add(middle, Space.sub(p[2], p[1]), math.cos(a) / 2)
    out[k] = at_point(net, Space.add(site, Space.sub(p[4], p[1]), math.sin(a) / 2))
  end
  return out
end

-- the corners of a face, the tensors that stand there and the middle of them all
local function corners(net, mark, period)
  mark.corners, mark.at, mark.aim = {}, {}, { 0, 0, 0 }
  local stops = Refer.stops(net, mark.cell.corners)
  mark.round = mark.look.shape == 'ellipse'
  if mark.round then stops = Refer.ellipse(net, stops) end
  for i, t in ipairs(stops) do
    mark.corners[i] = t.is_point and t.site or t.middle
  end
  local boxes = {}
  for i, p in ipairs(mark.corners) do
    mark.at[i] = stands_at(net, p, period) or false
    mark.aim = Space.add(mark.aim, p, 1 / #mark.corners)
    boxes[i] = Space.box(p, p)
  end
  local all = Space.hull(boxes)
  mark.lo, mark.hi = all.lo, all.hi
end

-- the sites a reference covers; a leg is the point halfway to its neighbour
local function box_of(t)
  if t.word and not t.leg then
    t.leg = Refer.legs(t)[1]
    t.site = Space.add(Space.place(t.leg), t.leg.dir, .5)
    return Space.box(t.site, t.site)
  elseif t.whole then return { lo = t.node.lo, hi = t.node.hi }
  elseif t.ends then return Space.box(t.ends[1].middle, t.ends[2].middle) end
  return t.block or Space.box(t.site, t.site)
end

-- a way  A--B--C  is  A--B, B--C
local function stretches(area)
  local out = {}
  for _, part in ipairs(area) do
    local stops = #part == 1 and type(part[1]) == 'string' and S.split(part[1], '--') or {}
    for i = 2, #stops do
      out[#out + 1] = { S.trim(stops[i - 1]) .. '--' .. S.trim(stops[i]), goes_on = i > 2 }
    end
    if #stops < 2 then out[#out + 1] = part end
  end
  return out
end

-- \on A..C, (1,2)..(3,2), B.right, A--B--C :  the boxes of a remark and the things it is about
local function targets(net, mark)
  mark.on, mark.boxes = {}, {}
  for i, part in ipairs(stretches(mark.cell.area)) do
    local ends = {}
    for k, item in ipairs(part) do
      ends[k] = Refer.target(net, item)
      ends[k].whole = (type(item) == 'string' or item.whole) and ends[k].node
      ends[k].box = box_of(ends[k])
    end
    mark.boxes[i] = Space.hull { ends[1].box, ends[#ends].box }
    mark.on[i], ends[1].goes_on, ends[1].range = ends[1], part.goes_on, ends[2] and mark.boxes[i]
    if i == 1 then mark.from, mark.to = ends[1].site, ends[#ends].site end
  end
  local all = Space.hull(mark.boxes)
  mark.lo, mark.hi = all.lo, all.hi
end

-- What a remark covers: the tensors in its boxes, the wires it names and those between two of
-- its tensors.
local function covered(net, mark)
  mark.tensors, mark.wires = {}, {}
  for _, t in ipairs(mark.on) do if t.leg then mark.wires[t.leg] = true end end
  local function inside(n)
    for i, b in ipairs(mark.boxes) do
      if not mark.on[i].leg and Space.covers(b, n.lo) and Space.covers(b, n.hi) then return true end
    end
    return false
  end
  for _, n in ipairs(net.nodes) do mark.tensors[n] = inside(n) or nil end
  for n in pairs(mark.tensors) do for _, l in ipairs(n.legs) do
    if l.to and mark.tensors[l.to.node] then mark.wires[l] = true end
  end end
end

-- the corners of all faces, and the tensors that stand there
function Refer.faces(net)
  local period = periods(net)
  for _, mark in ipairs(net.remarks) do
    if mark.cell and mark.cell.corners then corners(net, mark, period) end
  end
end

-- what every remark is about:  .on  its targets, or the range that it covers
function Refer.targets(net)
  for _, mark in ipairs(net.remarks) do
    if mark.cell and mark.cell.area then
      targets(net, mark)
      covered(net, mark)
    elseif mark.cell and mark.cell.site then mark.on = { Refer.target(net, mark.cell.site) } end
  end
end

return Refer
