-- tenkz2, remarks: what is said about a network, and about which part of it.
--
--   text : note \on A..C, B.right         a text about tensors and wires
--   : check \face (1,1), (2,2)            a surface with corners
--   a & \region{ b & c }_{text}           a bracket around cells
--
-- A remark is a node of the kind  remark , see cell, and changes nothing in the network.
--
--   remark .text .look              its text;  .look.remark  is its kind,  .look.label  the side of the text
--          .on                      what it speaks about, a list of targets                   (see refer)
--          .lo .hi .boxes           the sites of all that
--          .from .to                the two ends of the first range, as they were written
--          .tensors[n] .wires[l]    the tensors that it covers, and the legs of the wires
--          .corners .at .aim        of a face: its corners, the tensors there or false, its middle
--          .round                   the face is an ellipse
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Refer = require_tenkz 'refer'
local Remark = {}

-- ---------------------------------------------------------------- new ones
-- a remark of some type about these boxes, its text on this side
function Remark.new(net, type, text, boxes, side)
  local mods = { { key = type }, side and { key = 'label', value = side } }
  local n = Cell.read(net, { text = text, mods = mods })
  local all = Space.hull(boxes)
  n.boxes, n.lo, n.hi = boxes, all.lo, all.hi
  return n
end

-- [ ... ]_{text}  in consecutive rows and equal columns is one remark
function Remark.brackets(net, cells, rows)
  local list, merged = {}, {}
  for _, c in ipairs(cells) do
    local b = c.bracket
    if b and b.close then
      local wide, tall = table.unpack(c.grain or Space.SITE)
      local top = rows + 1 - c.row
      list[#list + 1] = { type = b.type, note = b.close, top = top, low = top - tall + 1,
                          x1 = wide * (b.first - 1) + 1, x2 = c.col + wide - 1 }
    end
  end
  table.sort(list, function(a, b) return Space.precedes({ a.x1, a.x2, -a.top }, { b.x1, b.x2, -b.top }) end)
  for _, b in ipairs(list) do
    local above = merged[#merged] or {}
    local goes_on = above.type == b.type and above.x1 == b.x1 and above.x2 == b.x2
    if goes_on and above.low == b.top + 1 then
      above.low = b.low
      if b.note ~= '' then above.note = b.note end
    else merged[#merged + 1] = b end
  end
  for _, b in ipairs(merged) do
    local range = { lo = Space.site({ b.x1, b.low }, net.V), hi = Space.site({ b.x2, b.top }, net.V) }
    local side = b.note:sub(1, 1) == '^' and 'above' or 'below'
    net.remarks[#net.remarks + 1] = Remark.new(net, b.type, S.unbrace(b.note:sub(2)), { range }, side)
  end
end

-- ---------------------------------------------------------------- \face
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

-- the corners of a face, the tensors that stand there and the middle of them all
local function corners(net, mark, period)
  mark.corners, mark.at, mark.aim = {}, {}, { 0, 0, 0 }
  local list = mark.cell.corners
  local stops = Refer.stops(net, list)
  if #list == 1 and #stops < 4 then S.fail('p..q  in a \\face are two opposite corners of a rectangle') end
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

-- ---------------------------------------------------------------- \on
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
    local stops = #part == 1 and type(part[1]) == 'string' and S.divide(part[1], '--') or {}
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

-- A band and an arrow run from one end to another.  Only a stretch of a longer way may be of no length.
local RUNS = S.set 'band arrow'
local function goes_somewhere(mark)
  for i, b in ipairs(mark.boxes) do
    local t, behind = mark.on[i], mark.on[i + 1]
    local stretch = t.goes_on or behind and behind.goes_on
    if not stretch and not t.leg and Space.same(b.lo, b.hi) then
      S.fail('the %s needs two ends, as in  \\on A..C', mark.look.remark)
    end
  end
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

-- ---------------------------------------------------------------- all remarks
-- the corners of all faces, and the tensors that stand there
function Remark.faces(net)
  local period = periods(net)
  for _, mark in ipairs(net.remarks) do
    if mark.cell and mark.cell.corners then corners(net, mark, period) end
  end
end

-- A text, a note and a small number may stand at a point, a face has corners, all others are  \on  something.
local AT_A_POINT = S.set 'text note badge'
local function has_place(mark)
  local kind, cell = mark.look.remark, mark.cell or {}
  if kind == 'face' then return mark.corners end
  return mark.boxes or mark.corners or cell.area or cell.site and AT_A_POINT[kind]
end

-- what every remark is about:  .on  its targets, or the range that it covers
function Remark.targets(net)
  for _, mark in ipairs(net.remarks) do
    if not has_place(mark) then
      S.fail(mark.look.remark == 'face' and 'the %s  %s  has no corners, as in  \\face A, B, C'
        or 'the %s  %s  is about nothing, as in  \\on A..C', mark.look.remark, mark.text)
    end
    if mark.cell and mark.cell.area then
      targets(net, mark)
      if RUNS[mark.look.remark] then goes_somewhere(mark) end
      covered(net, mark)
    elseif mark.cell and mark.cell.site then mark.on = { Refer.target(net, mark.cell.site) } end
  end
end

return Remark
