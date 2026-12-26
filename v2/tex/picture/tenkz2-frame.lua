-- tenkz2, frames: from sites to paper.  All lengths are in em.
--
-- A site p goes to  sum over the axes of  ruler_a(p_a) e_a .  A ruler keeps the gap between
-- neighbours constant, not the distance of their middles, so wide tensors get wide columns.
--
--   frame  .V .O               the axis of the rows; the axis out of the plane of the picture
--          .lo .hi             the least and the largest site in use
--          .free[a]            sites along a are numbers on a line, not lines of a table
--          .R[a] .E[a]         the ruler of an axis, and the axis on paper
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

-- One ruler with the same steps on all axes, unless the rows are rows of a matrix or, seen from
-- the side, lattices of several scales, or tensors stand in layers.
local function is_metric(frame)
  if frame.net.opt.map or frame.net.st.shear or frame.layered and not frame.points then return false end
  for _, n in ipairs(frame.nodes) do
    if n.matrix or frame.V == 3 and n.grain and n.grain[1] > 1 then return false end
  end
  return true
end

-- ---------------------------------------------------------------- what is there
local function survey(frame)
  local net, O = frame.net, frame.O
  local bare, lines = #frame.nodes == 0, stops(net)
  if bare and #lines == 0 then lines[1] = { lo = { 1, 1, 1 }, hi = { 1, 1, 1 } } end
  local all = Space.hull(bare and lines or frame.nodes)
  frame.lo, frame.hi, frame.free = all.lo, all.hi, { bare, [frame.V] = bare }
  frame.points = is_drawing(net, frame.nodes, O)
  local deep = frame.points and Space.hull(drawn_things(net, all)) or all
  frame.layered = deep.hi[O] - deep.lo[O] > EPS
  if frame.layered then frame.lo[O], frame.hi[O] = deep.lo[O], deep.hi[O] end
  if not bare and #lines > 0 and is_metric(frame) then
    local more = Space.hull { all, Space.hull(lines) }
    for _, a in ipairs { 1, frame.V } do frame.lo[a], frame.hi[a] = more.lo[a], more.hi[a] end
  end
  frame.solid = frame.layered
  for _, n in ipairs(frame.nodes) do for a = 1, 3 do
    frame.free[a] = frame.free[a] or not Space.is_integer(n.lo[a])
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    frame.solid = frame.solid or abs(l.dir[O]) > EPS
  end end
  for _, line in ipairs(net.drawn) do for _, c in ipairs(line.stops) do
    frame.solid = frame.solid or abs(c.p[O] - line.stops[1].p[O]) > EPS
  end end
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
local function room_on_wires(frame, a)
  local gaps, most = {}, 0
  for _, w in ipairs(frame.net.divided) do if w.to and abs(w.from.dir[a]) > EPS then
    local room, n, k = frame:room_on(w), w.from.node, w.to.node
    local first, last = round(min(n.hi[a], k.hi[a])), round(max(n.lo[a], k.lo[a]))
    gaps[first] = max(gaps[first] or 0, room - (last - first - 1) * (frame.net.st.gap + M.grid.empty))
    most = max(most, room)
  end end
  return gaps, most
end

-- With several layers the rows are staggered, so that no vertical wire crosses a tensor.
local function spacing(frame)
  local net, st = frame.net, frame.net.st
  local _, across = room_on_wires(frame, 1)
  local _, along = room_on_wires(frame, frame.V)
  local table_like = frame.V == 3 and not net.opt.map   -- a lattice has equal gaps
  frame.size, frame.gap = st.size, max(st.gap, table_like and 0 or across)
  local staggered = frame.layered and frame.V == 2 and not is_metric(frame)
  local stagger = staggered and max(2, min(4, frame.hi[2] - frame.lo[2] + 1))
  frame.shear = st.shear or 0
  if stagger then
    frame.gap = max(frame.gap, stagger * (frame.size / 2 + M.layer.lean) - frame.size)
    frame.shear = (frame.size + frame.gap) / stagger
    frame.rowgap = M.layer.rows * frame.size
  else
    frame.rowgap = max(st.rowgap or M.grid.row * st.gap, table_like and 0 or along)
  end
  if (frame.free[1] or frame.free[frame.V]) and not st.rowgap or is_metric(frame) then
    frame.gap = max(frame.gap, across, along)
    frame.free[1], frame.free[frame.V], frame.rowgap = true, true, frame.gap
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
local function step(frame, size, gap)
  if frame.net.st.spaced then return size + gap end
  local x, y, z = table.unpack(frame.E)
  local function on_paper(p)
    return { p[1] * x[1] + p[2] * y[1] + p[3] * z[1], p[1] * x[2] + p[2] * y[2] + p[3] * z[2] }
  end
  local solid = frame.points and frame.layered
  return max(size + gap, M.step, Room.least_step(frame.net, frame.sizes, on_paper, solid))
end

-- The width a tensor wants of each of its columns, and the height of its rows.  One over
-- several columns takes what is there, but in a plane a block of sites is as wide as the sites,
-- which look like the one that stands for them.
local function claim(frame, n)
  if n.lo[1] == n.hi[1] then return n.w end
  local block = frame.V == 2 and n.grain and n.grain[1] > 1
  return block and (n.class == 'dot' and n.w or frame.size) or 0
end
local function height(frame, n) return n.single and n.hi[frame.V] > n.lo[frame.V] and frame.size or n.h end

-- the largest tensor that takes one column or one row
local function largest(frame)
  local top, V = 0, frame.V
  for _, n in ipairs(frame.nodes) do
    top = max(top, claim(frame, n), n.lo[V] == n.hi[V] and n.h or 0)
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
local function rows(frame)
  local V, room = frame.V, {}
  if frame.free[V] then
    local h = frame.free[1] and largest(frame) or widest(frame.nodes, 'h')
    frame.R[V] = scale(frame.lo[V], frame.hi[V], h, step(frame, h, frame.rowgap))
    return
  end
  for _, n in ipairs(frame.nodes) do for v = round(n.lo[V]), round(n.hi[V]) do
    local whole = n.lo[V] ~= n.hi[V] or is_level(n) and (V == 3 or frame.solid)
    local least = whole and frame.size or n.wire and not n.dots and Size.across(frame.size, 1) or 0
    room[v] = max(room[v] or 0, height(frame, n), least)
  end end
  local gaps = room_on_wires(frame, V)
  for v, gap in pairs(gaps) do gaps[v] = max(gap, frame.rowgap) end
  frame.R[V] = ruler(round(frame.lo[V]), round(frame.hi[V]), room, gaps, frame.rowgap)
end

-- a cup is a half circle beside its rows, with room for a matrix at the turn;  .inside  is how far the matrix
-- reaches over the ends of the half circle
local function cups(frame)
  local rows = frame.R[frame.V]
  for _, n in ipairs(frame.nodes) do if n.bend == 'left' or n.bend == 'right' then
    local text = frame.sizes['T' .. n.text]
    n.lw = n.kind == 'tensor' and max(frame.size, (text and text.w or 0) + M.grid.matrix) or 0
    n.arc = min((rows.at(n.hi[frame.V]) - rows.at(n.lo[frame.V])) / 2, M.grid.turn)
    n.w, n.inside = n.arc + n.lw / 2, max(n.lw / 2 - n.arc, 0)
  end end
end

-- the gaps behind columns: a cup needs little, the label of a wire its width
local function column_gaps(frame)
  local gaps = room_on_wires(frame, 1)
  for x, gap in pairs(gaps) do gaps[x] = max(gap, frame.gap) end
  local function text_behind(x, text)
    local m = frame.sizes['S' .. (text or '')]
    if m then gaps[x] = max(gaps[x] or frame.gap, m.w + M.grid.label) end
  end
  for _, n in ipairs(frame.nodes) do
    if n.bend == 'left' then gaps[n.hi[1]] = M.grid.cup + n.inside
    elseif n.bend == 'right' then gaps[n.lo[1] - 1] = M.grid.cup + n.inside end
    for _, l in ipairs(n.legs) do if l.word == 'right' and l.to and not l.wrap then
      text_behind(n.hi[1], l.label or l.to.label)
    end end
  end
  for _, line in ipairs(frame.net.drawn) do                    -- the name of a line between two columns
    local p, q = line.stops[1].p, line.stops[#line.stops].p
    if #line.stops == 2 and p[frame.V] == q[frame.V] and abs(p[1] - q[1]) == 1 then
      text_behind(min(p[1], q[1]), line.text)
    end
  end
  return gaps
end

-- How far apart two columns are, from middle to middle.
local function between(x, y, room, gaps, gap)
  local far = (room[x] + room[y]) / 2 + (gaps[x] or gap)
  for i = x + 1, y - 1 do far = far + room[i] + (gaps[i] or gap) end
  return far
end

-- Names of legs that end side by side need room.  The same is added behind all columns of a row of names, so
-- that they are equally far apart.
local function spread_names(frame, room, gaps)
  local first, last, more = nil, nil, 0
  for _, pair in ipairs(Room.beside_names(frame.nodes, frame.V, frame.sizes)) do
    local x, y, far = table.unpack(pair)
    if Space.is_integer(x) and Space.is_integer(y) then
      x, y = round(x), round(y)
      first, last = min(first or x, x), max(last or y, y)
      more = max(more, (far - between(x, y, room, gaps, frame.gap)) / (y - x))
    end
  end
  if more <= EPS then return end
  for x = first, last - 1 do gaps[x] = (gaps[x] or frame.gap) + more end
end

-- a tensor wider than its columns widens them all alike
local function widen(frame, n, room, gaps)
  local have, count = 0, n.hi[1] - n.lo[1] + 1
  for x = n.lo[1], n.hi[1] do have = have + room[x] + (x < n.hi[1] and (gaps[x] or frame.gap) or 0) end
  for x = n.lo[1], n.hi[1] do room[x] = room[x] + max(0, n.w - have) / count end
end

local function columns(frame)
  if frame.free[1] then
    local w = frame.free[frame.V] and largest(frame) or widest(frame.nodes, 'w')
    frame.R[1] = scale(frame.lo[1], frame.hi[1], w, step(frame, w, frame.gap))
    return
  end
  local first, last = round(frame.lo[1]), round(frame.hi[1])
  local room, gaps = {}, column_gaps(frame)
  for x = first, last do room[x] = 0 end
  for _, n in ipairs(frame.nodes) do
    for x = n.lo[1], n.hi[1] do room[x] = max(room[x], claim(frame, n)) end
  end
  if not frame.net.opt.empty then
    for x = first, last do if room[x] == 0 then room[x] = M.grid.empty end end
  end
  for _, n in ipairs(frame.nodes) do
    if n.hi[1] > n.lo[1] and n.class == 'label' then widen(frame, n, room, gaps) end
  end
  if frame.net.time.axis ~= 1 and frame.net.opt.empty then       -- the wires are equally far apart
    local same = M.grid.upright * frame.size
    for x = first, last do same = max(same, room[x]) end
    for x = first, last do room[x] = same end
  end
  spread_names(frame, room, gaps)
  frame.R[1] = ruler(first, last, room, gaps, frame.gap)
end

-- layers are lifted clear of each other; a drawing in space has the same step on all axes
local function layers(frame)
  local O, depth = frame.O, frame.net.st.layer or 0
  if depth == 0 and frame.points and is_metric(frame) then
    frame.R[O] = scale(frame.lo[O], frame.hi[O], 0, frame.R[1].at(1) - frame.R[1].at(0))
    return
  elseif depth == 0 then
    if O ~= 3 then depth = M.layer.plane * frame.gap
    elseif frame.layered then
      depth = (frame.hi[2] - frame.lo[2]) * (frame.size + frame.rowgap)
        + M.layer.clear * frame.gap + frame.net.st.leg
    else depth = M.layer.side * frame.gap end
  end
  if frame.free[O] then depth = depth + frame.size end          -- tensors stand between the layers
  frame.R[O] = scale(frame.lo[O], frame.hi[O], frame.size, frame.size + depth)
end

-- ---------------------------------------------------------------- axes
local function axes(frame)
  local opt = frame.net.opt
  local E = { { 1, 0 }, { 0, 1 }, { 0, 1 } }
  if frame.layered and is_metric(frame) then E[2] = M.layer.depth
  elseif frame.V == 2 and frame.shear > 0 then E[2] = { frame.shear / (frame.size + frame.rowgap), 1 }
  else E[frame.O] = { .5, .5 } end
  for a, v in ipairs(S.list(opt.view or '')) do E[a] = Number.point(v) end
  if opt.map then
    local f = S.list(opt.map)
    if #f ~= 2 then S.fail('map=%s  is no point, as in  map={x+y,y}', opt.map) end
    local function whole(x) return math.floor(x + EPS) end         -- what stands on a wire is no column
    frame.map = function(p)
      local env = { x = p[1], y = p[frame.V], z = p[frame.O],
        X = whole(frame.hi[1]), Y = whole(frame.hi[frame.V]),
        u = frame.size + frame.gap, size = frame.size, gap = frame.gap }
      return { Number.value(f[1], env), Number.value(f[2], env) }
    end
  end
  frame.E = E
  frame.flat = not frame.map and abs(E[1][2]) < EPS and abs(E[frame.V][1]) < EPS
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
local function loops(frame)
  frame.looped, frame.loop_side = {}, frame:free_side(frame.net.nodes, 1)
  if not frame.flat then return end
  for _, n in ipairs(frame.net.nodes) do for _, l in ipairs(n.legs) do
    if l.looped then frame.looped[l.wrap] = true end
  end end
end

-- The side on which the loop of the column at x goes: where it passes behind fewer tensors, then where
-- fewer columns are open, and else on the right.  So the trace over the first of two systems leaves the
-- second alone.
function Frame:side_of_column(x)
  local behind, open = 0, 0                        -- how many more there are on the right than on the left
  for _, n in ipairs(self.net.nodes) do
    if n.lo[1] < x + EPS and n.hi[1] > x - EPS then
      behind = behind + (n.hi[1] >= x + 1 - EPS and 1 or 0) - (n.lo[1] <= x - 1 + EPS and 1 or 0)
    end
    for _, l in ipairs(n.legs) do
      if not (l.to or l.hidden) and Space.axis(l.dir) == self.V then
        local at = Space.place(l)[1] - x
        open = open + (at > EPS and 1 or at < -EPS and -1 or 0)
      end
    end
  end
  return (behind > 0 or behind == 0 and open > 0) and -1 or 1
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
  local rows = self.R[self.V]
  local past = rows.last > rows.first or l.d[2] * self.loop_side > 0
  if abs(l.d[2]) > .9 then return self.looped[1] and past end
  return abs(l.d[1]) > .9 and self.looped[self.V]
end

-- the frame of a network whose texts have these sizes
function Frame.new(net, sizes)
  local frame = { net = net, sizes = sizes, V = net.V, O = 5 - net.V, R = {}, nodes = placed(net) }
  setmetatable(frame, Frame)
  survey(frame)
  spacing(frame)
  axes(frame)
  rows(frame)
  cups(frame)
  columns(frame)
  layers(frame)
  loops(frame)
  return frame
end

return Frame
