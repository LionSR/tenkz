-- tenkz2, leaders: notes that stand outside a picture and point at things inside.
--
-- The notes of one side share one line.  Each stands as close as it can to its thing, and
-- thin lines join them if it would not be plain otherwise which text belongs to what.
--
--   note   .text .style .line     the text, its style and the style of its lines
--          .aims                  the things it speaks about
--          .side .shift           where it stands, and how far beside the things on that side
--   aim    .box(side)             the rectangle to point at, seen from a side
--          .node .leg .range      the thing itself
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Pen = require_tenkz 'pen'
local Leader = {}
local max, min, abs, huge = math.max, math.min, math.abs, math.huge
local chain, SIDE = W.chain, Pen.SIDE

local NEAR, FAR = .12, .45      -- the distance of a line of notes without and with leaders
local AIR = .6                  -- between two notes
local OFF = .25                 -- a note this far from its thing needs a leader; a fraction of its width
local REACH = 2                 -- a text this close to a range of things stands beside it without a line
local CORNER = .3               -- a corner needs this much to the side, and .2 more to the front
local TRY = { thing = .3, text = .6 }  -- leaders also begin at this fraction, end this far from the middle

-- What a leader costs: a wire that it crosses, 1em to the side, a corner, 1em of length.  A text
-- inside the picture, between the things, costs more than one outside.  A side
-- costs more than the one before it in SIDES, and a place moved by half a cell more than the first.
local COST = { wire = .5, slant = .35, corner = .1, length = .4, inside = 1, side = .1, shift = .2 }

-- the style of the text of a remark
function Leader.text_style(n)
  local tint = n.look.tint
  return chain(tint and 'text=' .. tint, n.sty.label)
end

-- ---------------------------------------------------------------- things
-- An open leg is met at its end by a note that stands in its direction, every other wire in
-- the middle.
function Leader.aim(pen, target)
  local n, l = target.node, target.leg
  if target.range then
    local box = pen:around(target.range)
    return { range = target.range, box = function() return box end }
  end
  if n and not l then return { node = n, box = function() return Pen.box(n) end } end
  local p = pen.frame:point(target.site)
  if l then
    local far = l.to and l.to.p or l.e or l.p
    p = l.curve and l.curve:at(.5) or { (l.p[1] + far[1]) / 2, (l.p[2] + far[2]) / 2 }
  end
  return { leg = l, box = function(side)
    local ahead = side and l and not l.to and l.e and l.d[1] * side[1] + l.d[2] * side[2] > .9
    local q = ahead and l.e or p
    return { q[1], q[2], q[1], q[2] }
  end }
end

local function read(pen, n)
  local tint = n.look.tint
  local note = { text = n.text, style = Leader.text_style(n), aims = {}, shift = 0 }
  note.line = chain(tint and 'color=' .. tint, n.sty.tensor)
  for k, t in ipairs(n.on) do note.aims[k] = Leader.aim(pen, t) end
  return note
end

-- ---------------------------------------------------------------- places on the line
-- Positions as close as possible to the wishes, which are in order.  Texts that would touch
-- form a block, which stands at the mean of what its members wish.
local function spread(wish, width)
  local blocks, before = {}, 0
  for k = 1, #wish do
    if k > 1 then before = before + (width[k - 1] + width[k]) / 2 + AIR end
    local b = { sum = wish[k] - before, count = 1, shift = { [k] = before } }
    while #blocks > 0 and blocks[#blocks].sum / blocks[#blocks].count > b.sum / b.count do
      local a = table.remove(blocks)
      for i, x in pairs(a.shift) do b.shift[i] = x end
      b.sum, b.count = a.sum + b.sum, a.count + b.count
    end
    blocks[#blocks + 1] = b
  end
  local at = {}
  for _, b in ipairs(blocks) do for k, x in pairs(b.shift) do at[k] = b.sum / b.count + x end end
  return at
end

-- the axis along the line of notes: 1 for lines above and below, 2 at the sides
local function along(side) return side[1] == 0 and 1 or 2 end

-- where every note would like to stand, and its extent, both along the line
local function wishes(pen, notes, side)
  local i, wish, width = along(side), {}, {}
  for k, note in ipairs(notes) do
    local m, sum = pen:size(note.text), 0
    for _, aim in ipairs(note.aims) do
      local b = aim.box(side)
      sum = sum + (b[i] + b[i + 2]) / 2
    end
    wish[k], width[k] = sum / #note.aims + note.shift, i == 1 and m.w or m.h + m.d
  end
  return wish, width
end

-- how far out the things reach on this side
local function edge(notes, side)
  local i, top = 3 - along(side), -huge
  for _, note in ipairs(notes) do for _, aim in ipairs(note.aims) do
    local b = aim.box(side)
    top = max(top, side[i] > 0 and b[i + 2] or -b[i])
  end end
  return top
end

local function needs_leaders(notes, side, at, width)
  local i = along(side)
  for k, note in ipairs(notes) do for _, aim in ipairs(note.aims) do
    local b = aim.box(side)
    if aim.leg or not aim.range and abs((b[i] + b[i + 2]) / 2 - at[k]) > OFF * width[k] then return true end
  end end
  return false
end

-- how far out the whole picture reaches on this side
local function outermost(pen, side)
  local i, b = 3 - along(side), pen.picture
  return side[i] > 0 and b[i + 2] or -b[i]
end

-- The line of notes on one side:  .points beside which the texts stand, .boxes they take,
-- .room the common height of texts above or below, .leaders.
local function line_up(pen, notes, side)
  local i, s = along(side), side[3 - along(side)]
  local wish, width = wishes(pen, notes, side)
  local at, out = spread(wish, width), edge(notes, side)
  local tall = { h = 0, d = 0 }
  for _, note in ipairs(notes) do
    local m = pen:size(note.text)
    tall.h, tall.d = max(tall.h, m.h), max(tall.d, m.d)
  end
  local line = { points = {}, boxes = {}, rooms = {}, leaders = needs_leaders(notes, side, at, width) }
  local function place(t)
    for k, note in ipairs(notes) do
      local p, m = {}, pen:size(note.text)
      p[i], p[3 - i] = at[k], s * (out + t)
      if i == 1 then m = { w = m.w, h = tall.h, d = tall.d } end
      line.points[k], line.rooms[k], line.boxes[k] = p, m, Pen.spot(p, side, m, 0)
    end
    return line.boxes
  end
  local off = pen:slide(place, line.leaders and FAR or NEAR, .1)
  local inside, outer = false, max(off, outermost(pen, side) - out + NEAR)
  for _, box in ipairs(place(off)) do inside = inside or G.overlap(box, pen.picture, 0) end
  if inside and COST.length * (outer - off) < COST.inside then off = outer end
  place(off)
  line.leaders = line.leaders or off > FAR
  return line
end

-- ---------------------------------------------------------------- lines
local function clamp(x, lo, hi)
  local middle = (lo + hi) / 2
  return max(min(lo, middle), min(max(hi, middle), x))
end

-- From the thing q to the text p with one corner: straight at one end and at 45 degrees at
-- the other.  Nothing if there is no room for a corner.
local function bent(q, p, side)
  local i = along(side)
  local j, s = 3 - i, side[3 - i]
  local rise = abs(p[i] - q[i])
  if rise < CORNER or (p[j] - q[j]) * s < rise + .2 then return end
  local near, far = { p[1], p[2] }, { q[1], q[2] }
  near[j], far[j] = q[j] + s * rise, p[j] - s * rise
  return { q, near, p }, { q, far, p }
end

-- from three points of the thing to three points of the inner side of the text
local function candidates(box, side, aim)
  local b, out = aim.box(side), {}
  local cx, cy, flat = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, side[1] == 0
  local k = flat and 2 or 1
  local inner = side[k] > 0 and box[k] - .1 or box[k + 2] + .1
  if aim.range then                                -- its nearest side
    if flat then cy = side[2] > 0 and b[4] or b[2] else cx = side[1] > 0 and b[3] or b[1] end
  end
  for _, f in ipairs(aim.node and { 0, TRY.thing, -TRY.thing } or { 0 }) do
    local q = flat and { cx + f * (b[3] - b[1]), cy } or { cx, cy + f * (b[4] - b[2]) }
    for _, g in ipairs { 0, TRY.text, -TRY.text } do
      local p = flat and { clamp(q[1] + g, box[1] + .15, box[3] - .15), inner }
        or { inner, clamp(q[2] + g, box[2] + .1, box[4] - .1) }
      out[#out + 1] = { q, p }
      for _, c in ipairs { bent(q, p, side) } do out[#out + 1] = c end
    end
  end
  return out
end

-- what the piece of a line from p to q runs into: a tensor or a text is worse than a wire
local function obstacles(pen, p, q, aim)
  local sum = 0
  for _, n in ipairs(pen.net.nodes) do
    if n ~= aim.node and n.w > 0 and G.segment_meets(p, q, table.unpack(Pen.box(n))) then sum = sum + 3 end
  end
  for _, t in ipairs(pen.texts) do
    if G.segment_meets(p, q, table.unpack(t)) then sum = sum + 3 end
  end
  for _, w in ipairs(pen:lines()) do
    local own = aim.leg and (w.leg == aim.leg or w.leg == aim.leg.to)
    if not own and G.segments_cross(p, q, w[1], w[2]) then sum = sum + COST.wire end
  end
  return sum
end

-- a line is best that meets little, is short, leans little and has no corner
local function cost(pen, c, aim)
  local first, last = c[1], c[#c]
  local sum = COST.slant * min(abs(first[1] - last[1]), abs(first[2] - last[2])) + COST.corner * (#c - 2)
  for i = 1, #c - 1 do
    local p, q = c[i], c[i + 1]
    sum = sum + obstacles(pen, p, q, aim) + COST.length * (abs(p[1] - q[1]) + abs(p[2] - q[2]))
  end
  return sum
end

local function best_line(pen, box, side, aim)
  local best, least = nil, huge
  for _, c in ipairs(candidates(box, side, aim)) do
    if aim.node then c[1] = Path.line({ c[1], c[2] }):leave(aim.node, pen.st.rounding):first() end
    local x = cost(pen, c, aim)
    if x < least then best, least = c, x end
  end
  return best, least
end

-- a text beside a range of things needs no line; returns how far it is from the middle of them
local function beside_range(box, side, aim)
  if not aim.range then return nil end
  local b, j = aim.box(side), 3 - along(side)
  local far = side[j] > 0 and box[j] - b[j + 2] or b[j] - box[j + 2]
  return far < REACH and far + (b[j + 2] - b[j]) / 2 or nil
end

-- ---------------------------------------------------------------- the choice of places
local SIDES = { 'above', 'below', 'right', 'left' }        -- the earlier wins a tie

-- the notes of one side, in order along it
local function on_side(notes, name)
  local out, side = {}, SIDE[name]
  local i = along(side)
  for _, note in ipairs(notes) do if note.side == name then out[#out + 1] = note end end
  local function place(note) local b = note.aims[1].box(side); return b[i] + b[i + 2] + 2 * note.shift end
  table.sort(out, function(a, b) return place(a) < place(b) end)
  return out
end

-- what all places and lines of the notes on one side cost
local function side_cost(pen, notes, name)
  local list, side, sum = on_side(notes, name), SIDE[name], 0
  if #list == 0 then return 0 end
  local line = line_up(pen, list, side)
  for k, note in ipairs(list) do
    local box = line.boxes[k]
    if G.overlap(box, pen.picture, 0) then sum = sum + COST.inside end
    for _, aim in ipairs(note.aims) do
      local far = beside_range(box, side, aim)
      sum = sum + (far and COST.length * far or select(2, best_line(pen, box, side, aim)))
    end
  end
  return sum
end

-- A note goes where it adds least to the cost of the notes that are there.  Besides the place
-- next to its thing it may stand half a cell further, that is, between two rows.
local function choose_place(pen, notes, note, given)
  local best, least = {}, huge
  local step = (pen.frame.size + pen.frame.gap) / 2
  for k, name in ipairs(given and { given } or SIDES) do
    note.side = nil
    local before = side_cost(pen, notes, name)
    note.side = name
    for j, shift in ipairs { 0, step, -step } do
      note.shift = shift
      local sum = side_cost(pen, notes, name) - before + COST.side * k + COST.shift * j
      if sum < least then best, least = { name, shift }, sum end
    end
  end
  note.side, note.shift = best[1], best[2]
end

-- ---------------------------------------------------------------- one side after the other
local function write_side(pen, notes, side)
  local line = line_up(pen, notes, side)
  for k, note in ipairs(line.leaders and notes or {}) do for _, aim in ipairs(note.aims) do
    local style = chain(aim.leg and 'tnpoint' or 'tnleader', note.line)
    if not beside_range(line.boxes[k], side, aim) then
      pen:line(style, G.polyline(best_line(pen, line.boxes[k], side, aim)))
    end
  end end
  for k, note in ipairs(notes) do
    local how = { style = note.style, room = line.rooms[k], hang = along(side) == 1 }
    pen:text(line.points[k], side, note.text, how)
  end
end

-- place these remarks and draw them with their lines
function Leader.write(pen, marks)
  local notes = {}
  pen.picture = pen:extent()                       -- of everything but the notes
  for _, n in ipairs(marks) do
    local note, given = read(pen, n), n.look.label
    if given and not (given == 'above' or given == 'below' or given == 'left' or given == 'right') then
      S.fail('a note stands above, below, left or right, not  %s', given)
    end
    notes[#notes + 1] = note
    choose_place(pen, notes, note, given)
  end
  for _, name in ipairs(SIDES) do
    local list = on_side(notes, name)
    if #list > 0 then write_side(pen, list, SIDE[name]) end
  end
end

return Leader
