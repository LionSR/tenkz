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
--          .map                a function instead of rulers and axes
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local Frame = {}
Frame.__index = Frame
local EPS = Space.EPS
local max, min, abs, floor, huge = math.max, math.min, math.abs, math.floor, math.huge

local function integer(x) return abs(x - floor(x + .5)) < EPS end
local function round(x) return floor(x + .5) end

-- tensors and pieces of wire that stand on sites, not on wires
local function placed(net)
  local list = {}
  for _, n in ipairs(net.nodes) do if not n.crossing then list[#list + 1] = n end end
  return list
end

-- ---------------------------------------------------------------- what is there
function Frame:survey()
  local net, O = self.net, self.O
  local all = #self.nodes > 0 and Space.hull(self.nodes) or { lo = { 1, 1, 1 }, hi = { 1, 1, 1 } }
  self.lo, self.hi, self.free = all.lo, all.hi, {}
  self.layered = self.hi[O] - self.lo[O] > EPS
  self.solid = self.layered
  for _, n in ipairs(self.nodes) do for a = 1, 3 do
    self.free[a] = self.free[a] or not integer(n.lo[a])
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    self.solid = self.solid or abs(l.dir[O]) > EPS and not l.string
  end end
end

-- one ruler with the same steps on both axes unless the rows are rows of a matrix
function Frame:is_metric()
  local opt = self.net.opt
  if opt.map or self.layered or tonumber(opt.shear or '') then return false end
  for _, n in ipairs(self.nodes) do if n.matrix then return false end end
  return true
end

-- the length of a wire with everything that stands on it
function Frame:room_on(wire)
  local sum = max(self.net.st.gap, .65)
  for _, c in ipairs(wire) do sum = sum + c.tensor.w + .3 end
  return sum
end

-- the length of the longest such wire along the axis a
function Frame:crossed_wires(a)
  local long = 0
  for _, n in ipairs(self.net.nodes) do
    local wire = n.crossing and n.crossing.wire
    if wire and wire.from.to and abs(wire.from.dir[a]) > EPS then long = max(long, self:room_on(wire)) end
  end
  return long
end

-- With several layers the rows are staggered, so that no vertical wire crosses a tensor.
function Frame:spacing()
  local net, st = self.net, self.net.st
  local opt = net.opt
  self.size, self.gap = st.size, max(st.gap, self:crossed_wires(1))
  local rows = self.hi[2] - self.lo[2] + 1
  local stagger = self.layered and self.V == 2 and not opt.flat and max(2, min(4, rows))
  self.shear = tonumber(opt.shear or '') or 0
  if stagger then
    self.gap = max(self.gap, stagger * (self.size / 2 + .15) - self.size)
    self.shear = (self.size + self.gap) / stagger
    self.rowgap = .1 * self.size
  else
    self.rowgap = max(tonumber(opt.rowgap or '') or .95 * st.gap, self:crossed_wires(self.V))
  end
  if (self.free[1] or self.free[self.V]) and not opt.rowgap or self:is_metric() then
    self.gap = max(self.gap, self:crossed_wires(self.V))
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
local function scale(lo, hi, room, gap)
  local r = { first = lo, last = hi }
  function r.at(t) return (t - (lo + hi) / 2) * (room + gap) end
  function r.room() return room end
  return r
end

-- the largest tensor that takes one column or one row
function Frame:largest()
  local top, V = 0, self.V
  for _, n in ipairs(self.nodes) do
    if n.lo[1] == n.hi[1] then top = max(top, n.w) end
    if n.lo[V] == n.hi[V] then top = max(top, n.h) end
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
-- so that the rows of the two sides of an equation match.
function Frame:rows()
  local V, room = self.V, {}
  if self.free[V] then
    local h = self.free[1] and self:largest() or widest(self.nodes, 'h')
    self.R[V] = scale(self.lo[V], self.hi[V], h, self.rowgap)
    return
  end
  for _, n in ipairs(self.nodes) do for v = round(n.lo[V]), round(n.hi[V]) do
    local whole = n.lo[V] ~= n.hi[V] or is_level(n)
    room[v] = max(room[v] or 0, n.h, whole and self.size or 0)
  end end
  self.R[V] = ruler(round(self.lo[V]), round(self.hi[V]), room, {}, self.rowgap)
end

-- a cup is a half circle beside its rows, with room for a matrix at the turn
function Frame:cups(sizes)
  local rows = self.R[self.V]
  for _, n in ipairs(self.nodes) do if n.bend == 'left' or n.bend == 'right' then
    local text = sizes['T' .. n.text]
    n.lw = n.kind == 'tensor' and max(self.size, (text and text.w or 0) + .6) or 0
    n.arc = min((rows.at(n.hi[self.V]) - rows.at(n.lo[self.V])) / 2, 1.7)
    n.w = n.arc + n.lw / 2
  end end
end

-- the gaps behind columns: a cup needs little, the label of a wire its width
function Frame:column_gaps(sizes)
  local gaps = {}
  for _, n in ipairs(self.nodes) do
    if n.bend == 'left' then gaps[n.hi[1]] = .3 elseif n.bend == 'right' then gaps[n.lo[1] - 1] = .3 end
    for _, l in ipairs(n.legs) do if l.word == 'right' and l.to and not l.wrap then
      local m = sizes['S' .. (l.label or l.to.label or '')]
      if m then gaps[n.hi[1]] = max(gaps[n.hi[1]] or self.gap, m.w + .5) end
    end end
  end
  return gaps
end

-- a tensor wider than its columns widens them all alike
function Frame:widen(n, room, gaps)
  local have, count = 0, n.hi[1] - n.lo[1] + 1
  for x = n.lo[1], n.hi[1] do have = have + room[x] + (x < n.hi[1] and (gaps[x] or self.gap) or 0) end
  for x = n.lo[1], n.hi[1] do room[x] = room[x] + max(0, n.w - have) / count end
end

function Frame:columns(sizes)
  if self.free[1] then
    local w = self.free[self.V] and self:largest() or widest(self.nodes, 'w')
    self.R[1] = scale(self.lo[1], self.hi[1], w, self.gap)
    return
  end
  local first, last = round(self.lo[1]), round(self.hi[1])
  local room, gaps = {}, self:column_gaps(sizes)
  for x = first, last do room[x] = 0 end
  for _, n in ipairs(self.nodes) do if n.lo[1] == n.hi[1] then room[n.lo[1]] = max(room[n.lo[1]], n.w) end end
  if not self.net.opt.empty then for x = first, last do if room[x] == 0 then room[x] = .7 end end end
  for _, n in ipairs(self.nodes) do
    if n.hi[1] > n.lo[1] and n.class == 'label' then self:widen(n, room, gaps) end
  end
  self.R[1] = ruler(first, last, room, gaps, self.gap)
end

-- layers are lifted clear of each other
function Frame:layers()
  local O, depth = self.O, tonumber(self.net.opt.layer or '') or 0
  if depth == 0 then
    if O ~= 3 then depth = .9 * self.gap
    elseif self.layered then
      depth = (self.hi[2] - self.lo[2]) * (self.size + self.rowgap) + .5 * self.gap + self.net.st.leg
    else depth = 1.35 * self.gap end
  end
  if self.free[O] then depth = depth + self.size end          -- tensors stand between the layers
  self.R[O] = scale(self.lo[O], self.hi[O], self.size, depth)
end

-- ---------------------------------------------------------------- axes
function Frame:axes()
  local opt = self.net.opt
  local E = { { 1, 0 }, { 0, 1 }, { 0, 1 } }
  if self.V == 2 and self.shear > 0 then E[2] = { self.shear / (self.size + self.rowgap), 1 }
  else E[self.O] = { .5, .5 } end
  for a, v in ipairs(S.list(opt.view or '')) do E[a] = Number.point(v) end
  if opt.map then
    local f = S.list(opt.map)
    self.map = function(p)
      local env = { x = p[1], y = p[self.V], z = p[self.O], X = self.hi[1], Y = self.hi[self.V],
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

function Frame.new(net, sizes)
  local frame = setmetatable({ net = net, V = net.V, O = 5 - net.V, R = {}, nodes = placed(net) }, Frame)
  frame:survey()
  frame:spacing()
  frame:rows()
  frame:cups(sizes)
  frame:columns(sizes)
  frame:layers()
  frame:axes()
  return frame
end

return Frame
