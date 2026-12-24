-- tenkz2, frames: from sites to paper.  All lengths are in em.
--
-- A site p goes to  sum over the axes of  ruler_a(p_a) e_a .  A ruler keeps the gap between
-- neighbours constant, not the distance of their middles, so wide tensors get wide columns.
--
--   frame  .V .O               the axis of the rows; the axis out of the plane of the picture
--          .lo .hi             the least and the largest site in use
--          .free[a]            sites along a are numbers on a line, not lines of a table
--          .R[a] .E[a]         the ruler of an axis, and the axis on paper
--          .widths .heights    the room of columns and of rows
--          .size .gap .rowgap  the size of a cell, and the gaps between columns and rows
--          .flat               columns and rows are parallel to the edges of the paper
--          .solid              wires have a depth, the near ones are drawn over the far ones
--          .points             nothing here has a label in it, so nothing is as large as a cell
--          .map                a function instead of rulers and axes
--          .looped[a]          wires along a are closed by loops
--          .loop_side          the side of a loop around the only row               (see free_side)
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Size = require_tenkz 'size'
local Room = require_tenkz 'room'
local M = require_tenkz 'measure'
local Frame = {}
Frame.__index = Frame
local EPS = Space.EPS
local max, min, abs, floor, huge = math.max, math.min, math.abs, math.floor, math.huge

local function integer(x) return abs(x - floor(x + .5)) < EPS end
local function round(x) return floor(x + .5) end

-- the sites that lines pass; of strings only if there is nothing else
local function stops(net)
  local wires, strings = {}, {}
  for _, line in ipairs(net.drawn) do
    local list = line.acts and strings or wires
    for _, c in ipairs(line.stops) do list[#list + 1] = { lo = c.p, hi = c.p } end
  end
  return #wires > 0 and wires or strings
end

-- everything drawn: tensors, lines and faces
local function drawn_things(net, tensors)
  local list = { tensors }
  for _, line in ipairs(net.drawn) do for _, c in ipairs(line.stops) do
    if not line.acts then list[#list + 1] = { lo = c.p, hi = c.p } end
  end end
  for _, m in ipairs(net.remarks) do if m.corners and m.lo then list[#list + 1] = m end end
  return list
end

-- Is it a drawing in space, and no layers of tensors?  Then it has points only, or an edge or a face that
-- is given by its corners goes up.
local function is_drawing(net, nodes, up)
  local points = true
  for _, n in ipairs(nodes) do points = points and n.class ~= 'label' end
  if points then return true end
  for _, line in ipairs(net.drawn) do for i = 2, #line.stops do
    local c, d = line.stops[i - 1], line.stops[i]
    if not (line.acts or c.node or d.node) and abs(c.p[up] - d.p[up]) > EPS then return true end
  end end
  for _, m in ipairs(net.remarks) do
    if m.corners and m.lo and m.hi[up] - m.lo[up] > EPS then return true end
  end
  return false
end

-- tensors and pieces of wire that stand on sites, not on wires
local function placed(net)
  local list = {}
  for _, n in ipairs(net.nodes) do if not n.floating then list[#list + 1] = n end end
  return list
end

-- ---------------------------------------------------------------- what is there
function Frame:survey()
  local net, O = self.net, self.O
  local bare, lines = #self.nodes == 0, stops(net)
  if bare and #lines == 0 then lines[1] = { lo = { 1, 1, 1 }, hi = { 1, 1, 1 } } end
  local all = Space.hull(bare and lines or self.nodes)
  self.lo, self.hi, self.free = all.lo, all.hi, { bare, [self.V] = bare }
  self.points = is_drawing(net, self.nodes, O)
  local deep = self.points and Space.hull(drawn_things(net, all)) or all
  self.layered = deep.hi[O] - deep.lo[O] > EPS
  if self.layered then self.lo[O], self.hi[O] = deep.lo[O], deep.hi[O] end
  if not bare and #lines > 0 and self:is_metric() then
    local more = Space.hull { all, Space.hull(lines) }
    for _, a in ipairs { 1, self.V } do self.lo[a], self.hi[a] = more.lo[a], more.hi[a] end
  end
  self.solid = self.layered
  for _, n in ipairs(self.nodes) do for a = 1, 3 do
    self.free[a] = self.free[a] or not integer(n.lo[a])
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    self.solid = self.solid or abs(l.dir[O]) > EPS
  end end
  for _, line in ipairs(net.drawn) do for _, c in ipairs(line.stops) do
    self.solid = self.solid or abs(c.p[O] - line.stops[1].p[O]) > EPS
  end end
end

-- One ruler with the same steps on all axes, unless the rows are rows of a matrix or, seen from
-- the side, lattices of several scales, or tensors stand in layers.
function Frame:is_metric()
  local opt = self.net.opt
  if opt.map or self.layered and not self.points or tonumber(opt.shear or '') then return false end
  for _, n in ipairs(self.nodes) do
    if n.matrix or self.V == 3 and n.grain and n.grain[1] > 1 then return false end
  end
  return true
end

-- The length of a wire with everything that stands on it.  A tensor of the usual size has the
-- usual gaps beside it, a small one smaller ones.
function Frame:room_on(wire)
  local st = self.net.st
  local gap = max(st.gap, M.grid.wire)
  local sum = gap
  for _, c in ipairs(wire) do
    local w = c.tensor.w
    sum = sum + w + max(M.grid.small, gap * min(1, 2 * w / st.size - 1))
  end
  return sum
end

-- The room for tensors on the wires along the axis a: the gaps they need behind the lines of a
-- table, and the largest one.
function Frame:room_on_wires(a)
  local gaps, most = {}, 0
  for _, w in ipairs(self.net.divided) do if w.to and abs(w.from.dir[a]) > EPS then
    local room, n, k = self:room_on(w), w.from.node, w.to.node
    local first, last = round(min(n.hi[a], k.hi[a])), round(max(n.lo[a], k.lo[a]))
    gaps[first] = max(gaps[first] or 0, room - (last - first - 1) * (self.net.st.gap + M.grid.empty))
    most = max(most, room)
  end end
  return gaps, most
end

-- With several layers the rows are staggered, so that no vertical wire crosses a tensor.
function Frame:spacing()
  local net, st = self.net, self.net.st
  local opt = net.opt
  local _, across = self:room_on_wires(1)
  local _, along = self:room_on_wires(self.V)
  local table_like = self.V == 3 and not opt.map   -- a lattice has equal gaps
  self.size, self.gap = st.size, max(st.gap, table_like and 0 or across)
  local staggered = self.layered and self.V == 2 and not opt.flat and not self:is_metric()
  local stagger = staggered and max(2, min(4, self.hi[2] - self.lo[2] + 1))
  local rowgap = tonumber(opt.rowgap or '') or st.rowgap
  self.shear = tonumber(opt.shear or '') or 0
  if stagger then
    self.gap = max(self.gap, stagger * (self.size / 2 + M.layer.lean) - self.size)
    self.shear = (self.size + self.gap) / stagger
    self.rowgap = M.layer.rows * self.size
  else
    self.rowgap = max(rowgap or M.grid.row * st.gap, table_like and 0 or along)
  end
  if (self.free[1] or self.free[self.V]) and not rowgap or self:is_metric() then
    self.gap = max(self.gap, across, along)
    self.free[1], self.free[self.V], self.rowgap = true, true, self.gap
  end
end

-- ---------------------------------------------------------------- rulers
-- room[i] is the room of line i, gaps[i] the gap behind it
local function ruler(first, last, room, gaps, gap)
  local at, x = {}, 0
  for i = first, last do
    if i > first then x = x + (room[i - 1] or 0) / 2 + (gaps[i - 1] or gap) + (room[i] or 0) / 2 end
    at[i] = x
  end
  local middle = (at[first] + at[last]) / 2
  local step = gap + max(room[first] or 0, room[last] or 0)
  local r = { first = first, last = last }
  function r.at(t)
    if t <= first then return at[first] - middle + (t - first) * step end
    if t >= last then return at[last] - middle + (t - last) * step end
    local i = floor(t + EPS)
    local f = t - i
    return at[i] - middle + (f < EPS and 0 or f * (at[i + 1] - at[i]))
  end
  function r.room(i) return room[round(i)] end
  return r
end

-- equal steps for sites that are numbers
local function scale(lo, hi, room, step)
  local r = { first = lo, last = hi }
  function r.at(t) return (t - (lo + hi) / 2) * step end
  function r.room() return room end
  return r
end

-- A step of coordinates is the size of a tensor and the gap behind it.  Unless the picture itself says
-- how large that is, it is enough for lines between points and for all texts.
function Frame:step(size, gap)
  if self.net.spaced then return size + gap end
  local x, y, z = table.unpack(self.E)
  local function on_paper(p)
    return { p[1] * x[1] + p[2] * y[1] + p[3] * z[1], p[1] * x[2] + p[2] * y[2] + p[3] * z[2] }
  end
  local solid = self.points and self.layered
  return max(size + gap, M.step, Room.least_step(self.net, self.sizes, on_paper, solid))
end

-- The width a tensor wants of each of its columns, and the height of its rows.  One over
-- several columns takes what is there, but in a plane a block of sites is as wide as the sites,
-- which look like the one that stands for them.
function Frame:claim(n)
  if n.lo[1] == n.hi[1] then return n.w end
  local block = self.V == 2 and n.grain and n.grain[1] > 1
  return block and (n.class == 'dot' and n.w or self.size) or 0
end
local function height(frame, n) return n.single and n.hi[frame.V] > n.lo[frame.V] and frame.size or n.h end

-- the largest tensor that takes one column or one row
function Frame:largest()
  local top, V = 0, self.V
  for _, n in ipairs(self.nodes) do
    top = max(top, self:claim(n), n.lo[V] == n.hi[V] and n.h or 0)
  end
  return top
end

local function widest(list, key)
  local top = 0
  for _, n in ipairs(list) do top = max(top, n[key]) end
  return top
end

-- does a wire run through the tensor from side to side
local function is_level(n)
  for _, l in ipairs(n.legs) do
    if (l.word == 'left' or l.word == 'right') and not l.hidden then return true end
  end
  return false
end

-- A row in which a wire runs from side to side is as high as a tensor, whatever stands in it,
-- so that the rows of the two sides of an equation match; one of bare wires as high as a crossing.
-- In a plane that is seen from above the rows are like the columns.
function Frame:rows()
  local V, room = self.V, {}
  if self.free[V] then
    local h = self.free[1] and self:largest() or widest(self.nodes, 'h')
    self.R[V] = scale(self.lo[V], self.hi[V], h, self:step(h, self.rowgap))
    return
  end
  for _, n in ipairs(self.nodes) do for v = round(n.lo[V]), round(n.hi[V]) do
    local whole = n.lo[V] ~= n.hi[V] or is_level(n) and (V == 3 or self.solid)
    local least = whole and self.size or n.wire and not n.dots and Size.across(self.size, 1) or 0
    room[v] = max(room[v] or 0, height(self, n), least)
  end end
  local gaps = self:room_on_wires(V)
  for v, gap in pairs(gaps) do gaps[v] = max(gap, self.rowgap) end
  self.R[V] = ruler(round(self.lo[V]), round(self.hi[V]), room, gaps, self.rowgap)
end

-- a cup is a half circle beside its rows, with room for a matrix at the turn
function Frame:cups()
  local rows = self.R[self.V]
  for _, n in ipairs(self.nodes) do if n.bend == 'left' or n.bend == 'right' then
    local text = self.sizes['T' .. n.text]
    n.lw = n.kind == 'tensor' and max(self.size, (text and text.w or 0) + M.grid.matrix) or 0
    n.arc = min((rows.at(n.hi[self.V]) - rows.at(n.lo[self.V])) / 2, M.grid.turn)
    n.w = n.arc + n.lw / 2
  end end
end

-- the gaps behind columns: a cup needs little, the label of a wire its width
function Frame:column_gaps()
  local gaps = self:room_on_wires(1)
  for x, gap in pairs(gaps) do gaps[x] = max(gap, self.gap) end
  local function text_behind(x, text)
    local m = self.sizes['S' .. (text or '')]
    if m then gaps[x] = max(gaps[x] or self.gap, m.w + M.grid.label) end
  end
  for _, n in ipairs(self.nodes) do
    if n.bend == 'left' then gaps[n.hi[1]] = M.grid.cup
    elseif n.bend == 'right' then gaps[n.lo[1] - 1] = M.grid.cup end
    for _, l in ipairs(n.legs) do if l.word == 'right' and l.to and not l.wrap then
      text_behind(n.hi[1], l.label or l.to.label)
    end end
  end
  for _, line in ipairs(self.net.drawn) do                    -- the name of a line between two columns
    local p, q = line.stops[1].p, line.stops[#line.stops].p
    if #line.stops == 2 and p[self.V] == q[self.V] and abs(p[1] - q[1]) == 1 then
      text_behind(min(p[1], q[1]), line.text)
    end
  end
  return gaps
end

-- a tensor wider than its columns widens them all alike
function Frame:widen(n, room, gaps)
  local have, count = 0, n.hi[1] - n.lo[1] + 1
  for x = n.lo[1], n.hi[1] do have = have + room[x] + (x < n.hi[1] and (gaps[x] or self.gap) or 0) end
  for x = n.lo[1], n.hi[1] do room[x] = room[x] + max(0, n.w - have) / count end
end

function Frame:columns()
  if self.free[1] then
    local w = self.free[self.V] and self:largest() or widest(self.nodes, 'w')
    self.R[1] = scale(self.lo[1], self.hi[1], w, self:step(w, self.gap))
    return
  end
  local first, last = round(self.lo[1]), round(self.hi[1])
  local room, gaps = {}, self:column_gaps()
  for x = first, last do room[x] = 0 end
  for _, n in ipairs(self.nodes) do
    for x = n.lo[1], n.hi[1] do room[x] = max(room[x], self:claim(n)) end
  end
  if not self.net.opt.empty then
    for x = first, last do if room[x] == 0 then room[x] = M.grid.empty end end
  end
  for _, n in ipairs(self.nodes) do
    if n.hi[1] > n.lo[1] and n.class == 'label' then self:widen(n, room, gaps) end
  end
  if self.net.time.axis ~= 1 and self.net.opt.empty then       -- the wires are equally far apart
    local same = M.grid.upright * self.size
    for x = first, last do same = max(same, room[x]) end
    for x = first, last do room[x] = same end
  end
  self.R[1] = ruler(first, last, room, gaps, self.gap)
end

-- layers are lifted clear of each other; a drawing in space has the same step on all axes
function Frame:layers()
  local O, depth = self.O, tonumber(self.net.opt.layer or '') or 0
  if depth == 0 and self.points and self:is_metric() then
    self.R[O] = scale(self.lo[O], self.hi[O], 0, self.R[1].at(1) - self.R[1].at(0))
    return
  elseif depth == 0 then
    if O ~= 3 then depth = M.layer.plane * self.gap
    elseif self.layered then
      depth = (self.hi[2] - self.lo[2]) * (self.size + self.rowgap)
        + M.layer.clear * self.gap + self.net.st.leg
    else depth = M.layer.side * self.gap end
  end
  if self.free[O] then depth = depth + self.size end          -- tensors stand between the layers
  self.R[O] = scale(self.lo[O], self.hi[O], self.size, self.size + depth)
end

-- ---------------------------------------------------------------- axes
function Frame:axes()
  local opt = self.net.opt
  local E = { { 1, 0 }, { 0, 1 }, { 0, 1 } }
  if self.layered and self:is_metric() then E[2] = M.layer.depth
  elseif self.V == 2 and self.shear > 0 then E[2] = { self.shear / (self.size + self.rowgap), 1 }
  else E[self.O] = { .5, .5 } end
  for a, v in ipairs(S.list(opt.view or '')) do E[a] = Number.point(v) end
  if opt.map then
    local f = S.list(opt.map)
    local function whole(x) return math.floor(x + EPS) end         -- what stands on a wire is no column
    self.map = function(p)
      local env = { x = p[1], y = p[self.V], z = p[self.O], X = whole(self.hi[1]), Y = whole(self.hi[self.V]),
        u = self.size + self.gap, size = self.size, gap = self.gap }
      return { Number.value(f[1], env), Number.value(f[2], env) }
    end
  end
  self.E = E
  self.flat = not self.map and abs(E[1][2]) < EPS and abs(E[self.V][1]) < EPS
end

-- a site on paper
function Frame:point(p)
  if self.map then return self.map(p) end
  local x, y = 0, 0
  for a = 1, 3 do
    local r = self.R[a].at(p[a])
    x, y = x + r * self.E[a][1], y + r * self.E[a][2]
  end
  return { x, y }
end

-- a direction at a site on paper
function Frame:toward(p, d)
  local a, b = self:point(Space.add(p, d, -1e-4)), self:point(Space.add(p, d, 1e-4))
  return G.unit { b[1] - a[1], b[2] - a[2] }
end

-- are columns and rows lines of a table?
function Frame:is_table() return self.flat and not self.free[1] and not self.free[self.V] end

-- ---------------------------------------------------------------- loops
function Frame:loops()
  self.looped, self.loop_side = {}, self:free_side(self.net.nodes, 1)
  if not self.flat then return end
  for a in pairs(self.net.traced) do
    for _, n in ipairs(self.net.nodes) do for _, l in ipairs(n.legs) do
      if l.wrap == a then self.looped[a] = true end
    end end
  end
end

-- The side on which a loop along an axis goes past some tensors: where fewer of their legs are.
-- It is 1 or -1 in the direction of the other axis; most often a level loop is below and an
-- upright one on the right.
function Frame:free_side(nodes, axis)
  local other, usual, count = axis == 1 and self.V or 1, axis == 1 and -1 or 1, 0
  for _, n in ipairs(nodes) do for _, l in ipairs(n.legs) do
    if not l.hidden and abs(l.dir[other]) > EPS then count = count + (l.dir[other] > 0 and 1 or -1) end
  end end
  return count * usual > 0 and -usual or usual
end

-- does the wire at the leg l cross the loops of a trace?
function Frame:crosses_loops(l)
  if abs(l.d[2]) > .9 then return self.looped[1] and (self:several_rows() or l.d[2] * self.loop_side > 0) end
  return abs(l.d[1]) > .9 and self.looped[self.V]
end

function Frame:several_rows() return self.R[self.V].last > self.R[self.V].first end

function Frame.new(net, sizes)
  local frame = { net = net, sizes = sizes, V = net.V, O = 5 - net.V, R = {}, nodes = placed(net) }
  setmetatable(frame, Frame)
  frame:survey()
  frame:spacing()
  frame:axes()
  frame:rows()
  frame:cups()
  frame:columns()
  frame:layers()
  frame:loops()
  return frame
end

return Frame
