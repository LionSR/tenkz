-- tenkz2, references: lines that speak about tensors which are already there.
--
-- A tensor is called by its name, its label or a site it covers; a leg by the tensor and the
-- word or the direction of the leg:   A   (2,1)   A.right   (2,1).up   A.(1,-1)
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Refer = {}

-- the tensor called  name=q , or the first one with this label
function Refer.named(net, who)
  if net.names[who] then return net.names[who] end
  if who:sub(1, 1) == '(' then return nil end
  local key = S.key(S.label(who))
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and S.key(n.label) == key then return n end
  end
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

-- What a reference means:  .node .word .name  and  .site , which is the middle of the tensor, or
-- the point itself if no tensor stands there.
function Refer.target(net, item)
  if type(item) == 'table' then
    local p = Space.site(item, net.V)
    local n = tensor_at(net, p)
    local name = ('(%g,%g)'):format(p[1], p[net.V])
    return { node = n, name = name, site = p, middle = n and n.middle or p }
  end
  local who, word = item:match '^(.-)%.(%a+)$'
  if not who then who, word = item:match '^(.-)%.(%b())$' end
  who = S.trim(who or item)
  local n = Refer.named(net, who)
  if not n and who:sub(1, 1) == '(' then
    local t = Refer.target(net, S.point(who))
    t.word = word
    return t
  elseif not n then S.fail('there is no tensor  %s', who) end
  return { node = n, name = who, word = word, site = n.middle, middle = n.middle }
end

-- The legs that a word calls: by the word itself, or else by the direction it means.  Seen
-- from above, up on paper is back.
local ABOVE = { up = 'back', down = 'front' }
function Refer.legs(target)
  local n, word = target.node, target.word
  local found, words = {}, {}
  if not n then S.fail('there is no tensor at  %s', target.name) end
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
  S.fail('there is no leg  %s  at  %s , only  %s', target.word, target.name, table.concat(words, ', '))
end

-- ---------------------------------------------------------------- \wire
-- \wire A, B.left, (3,2) : options
local function read_wire(line)
  local w, sty = {}, {}
  for _, o in ipairs(line.options) do
    if o.key == 'label' then w.label, w.label_style = o.value, o.style
    elseif o.key == 'bend' then w.bend = tonumber(o.value or 30) or S.fail('bend=%s is not a number', o.value)
    else sty[#sty + 1] = o.key .. (o.value and '={' .. o.value .. '}' or '') end
  end
  w.sty = #sty > 0 and table.concat(sty, ',') or nil
  return w
end

-- a leg of the tensor at one end toward the other end: the free one that was named, or one
-- that begins in the middle of the tensor
local function leg_toward(net, w, from, to, count)
  local n, word = from.node, from.word
  if not n then return nil end
  local l
  if word then
    for _, m in ipairs(n.legs) do if not l and m.word == word and not m.to then l = m end end
    if not l then
      l = Space.face(n, word, Ports.vector(word, net.V), 1)[1]
      n.legs[#n.legs + 1] = l
    end
  else
    count[n] = (count[n] or 0) + 1
    l = Space.leg(n, 'wire', count[n], Space.sub(to.middle, from.middle), n.middle)
    n.legs[#n.legs + 1] = l
  end
  l.word, l.sty = word or 'wire', w.sty
  l.label, l.label_style = w.label or l.label, w.label_style
  return l
end

-- a wire that meets no tensor is drawn through its points and joins nothing
local function path(net, w, stops)
  local corners = {}
  for i, t in ipairs(stops) do corners[i] = t.middle end
  net.marks[#net.marks + 1] = {
    kind = 'mark', text = w.label or '', corners = corners, at = {}, lo = corners[1], hi = corners[1],
    look = { mark = 'path', label = 'above' }, sty = { tensor = w.sty, label = w.label_style },
  }
end

-- several wires between the same two tensors bend apart
local function spread(bundles)
  for _, b in ipairs(bundles) do for i, l in ipairs(b.legs) do
    if #b.legs > 1 and not l.bend then
      local side = l.node == b.first and 1 or -1
      l.bend = side * (i - (#b.legs + 1) / 2) * 60 / (#b.legs - 1)
    end
  end end
end

local function bundle_of(bundles, n, m)
  for _, b in ipairs(bundles) do
    if b.first == n and b.second == m or b.first == m and b.second == n then return b end
  end
  bundles[#bundles + 1] = { first = n, second = m, legs = {} }
  return bundles[#bundles]
end

function Refer.wires(net, lines)
  local count, bundles = {}, {}
  local function connect(w, from, to)
    local l, m = leg_toward(net, w, from, to, count), leg_toward(net, w, to, from, count)
    if l and m then
      Space.join(l, m)
      l.routed, m.routed = true, true
      if not from.word and not to.word then
        l.bend = w.bend
        table.insert(bundle_of(bundles, from.node, to.node).legs, l)
      end
    elseif l or m then
      local open, far = l or m, l and to or from
      open.outer, open.end_at = open.word, far.middle
    end
  end
  for _, line in ipairs(lines) do
    local w, stops, tensors = read_wire(line), {}, 0
    for i, item in ipairs(line.path) do
      stops[i] = Refer.target(net, item)
      if stops[i].node then tensors = tensors + 1 end
    end
    if tensors == 0 then path(net, w, stops)
    else for i = 1, #stops - 1 do connect(w, stops[i], stops[i + 1]) end end
  end
  spread(bundles)
end

-- ---------------------------------------------------------------- \face and \over
-- the corners of a face, the tensors that stand there and the middle of them all
local function corners(net, mark)
  mark.corners, mark.at, mark.aim = {}, {}, { 0, 0, 0 }
  local list = mark.cell.corners
  for i, item in ipairs(list) do
    local t = Refer.target(net, item)
    mark.corners[i] = type(item) == 'string' and t.middle or t.site
    mark.at[i] = t.node and Space.same(t.node.middle, mark.corners[i]) and t.node or false
    mark.aim = Space.add(mark.aim, mark.corners[i], 1 / #list)
  end
  local boxes = {}
  for i, p in ipairs(mark.corners) do boxes[i] = Space.box(p, p) end
  local all = Space.hull(boxes)
  mark.lo, mark.hi = all.lo, all.hi
end

-- the sites a reference covers; a leg is the point halfway to its neighbour
local function box_of(t)
  if t.word then
    t.leg = Refer.legs(t)[1]
    t.site = Space.add(Space.place(t.leg), t.leg.dir, .5)
    return Space.box(t.site, t.site)
  elseif t.whole then return { lo = t.node.lo, hi = t.node.hi } end
  return Space.box(t.site, t.site)
end

-- \over A..C, (1,2)..(3,2), B.right :  the boxes of a remark and the things it is about
local function targets(net, mark)
  mark.on, mark.boxes = {}, {}
  for i, part in ipairs(mark.cell.over) do
    local ends = {}
    for k, item in ipairs(part) do
      ends[k] = Refer.target(net, item)
      ends[k].whole = type(item) == 'string' and ends[k].node
      ends[k].box = box_of(ends[k])
    end
    mark.boxes[i] = Space.hull { ends[1].box, ends[#ends].box }
    mark.on[i] = ends[1]
    if i == 1 then mark.from, mark.to = ends[1].site, ends[#ends].site end
  end
  local all = Space.hull(mark.boxes)
  mark.lo, mark.hi = all.lo, all.hi
end

function Refer.faces(net)
  for _, mark in ipairs(net.marks) do
    if mark.cell and mark.cell.corners then corners(net, mark) end
  end
end

function Refer.targets(net)
  for _, mark in ipairs(net.marks) do
    if mark.cell and mark.cell.over then targets(net, mark)
    elseif mark.cell and mark.cell.site then mark.on = { Refer.target(net, mark.cell.site) } end
  end
end

return Refer
