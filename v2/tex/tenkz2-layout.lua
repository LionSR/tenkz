-- tenkz2, layout: a network, the sizes of its texts and the numbers of a theme give the
-- place of every tensor, the foot and the end of every leg.  All lengths are in em.
-- Positions are  p -> sum over the axes of  ruler(p_a) e_a ; a ruler keeps the gap between
-- neighbours constant instead of the distance of their centres.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local G = require_tenkz 'geometry'
local L = {}
local EPS = 1e-6
local max, min, abs, sqrt, floor = math.max, math.min, math.abs, math.sqrt, math.floor
local unit = G.unit

-- ---------------------------------------------------------------- texts to measure
local function add_text(list, seen, style, text)
  if text and text ~= '' and not seen[style .. text] then seen[style .. text] = true; list[#list + 1] = { style = style, text = text } end
end
local function shape_of(w, net, n)
  local s = n.look.shape or net.st.shape
  if not s then
    local vertical = false
    for _, l in ipairs(n.legs) do vertical = vertical or l.word and (l.word:match('^up') or l.word:match('^down')) end
    s = n.string and 'bead' or (n.bend or n.look.fan) and 'round' or type(net.opt.shape) == 'string' and net.opt.shape or vertical and 'box' or 'round'
  end
  return s, w.shapes[s] or S.fail('the shape  %s  is not declared', s)
end
function L.texts(w, net)
  local list, seen = {}, {}
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and not n.string then
      n.shape, n.def = shape_of(w, net, n); n.class = n.def.class
      if n.class == 'label' then
        if n.look.label == 'none' then n.text = '' end
        if n.look.label and n.look.label ~= 'none' and n.look.label ~= 'inside' then n.beside = n.look.label end
      elseif n.text ~= '' and n.look.label ~= 'none' then n.beside = n.look.label or 'auto' end
      if n.beside then add_text(list, seen, 'T', n.text)
      elseif n.class == 'label' then add_text(list, seen, 'T', n.text); add_text(list, seen, 'T', S.nucleus(n.text)) end
    elseif n.string then n.shape, n.def = shape_of(w, net, n); n.class = n.def.class; if n.class == 'label' then add_text(list, seen, 'T', n.text); add_text(list, seen, 'T', S.nucleus(n.text)) end
    elseif n.dots then add_text(list, seen, 'T', n.text) end
    add_text(list, seen, 'S', n.look.note)
    for _, l in ipairs(n.legs) do add_text(list, seen, 'S', l.label) end
  end
  for _, s in ipairs(net.strings) do add_text(list, seen, 'S', s.text) end
  for _, m in ipairs(net.marks) do add_text(list, seen, m.look.mark == 'text' and 'T' or 'S', m.text) end
  for _, c in ipairs(S.list(net.opt.cut or '')) do add_text(list, seen, 'S', S.trim(S.split(c, ':', 2)[2] or '')) end
  return list
end

-- ---------------------------------------------------------------- rulers
-- widths[i] is the room taken by line i, gaps[i] the gap behind it.
local function ruler(first, last, widths, gaps, gap)
  local at = {}
  local x = 0
  for i = first, last do
    if i > first then x = x + (widths[i - 1] or 0) / 2 + (gaps[i - 1] or gap) + (widths[i] or 0) / 2 end
    at[i] = x
  end
  local mid = (at[first] + at[last]) / 2
  local pitch = gap + max(widths[first] or 0, widths[last] or 0)
  local r = { first = first, last = last, w = widths }
  function r.at(t)
    if t <= first then return at[first] - mid + (t - first) * pitch end
    if t >= last then return at[last] - mid + (t - last) * pitch end
    local i = floor(t + EPS); local f = t - i
    if f < EPS then return at[i] - mid end
    return at[i] - mid + f * (at[i + 1] - at[i])
  end
  return r
end

-- ---------------------------------------------------------------- layout
local function integer(x) return abs(x - floor(x + .5)) < EPS end

local function sizes(net, M, st)
  local size = st.size
  for _, n in ipairs(net.nodes) do
    n.rise = 0
    if n.class == 'label' and not n.beside then
      local m, k = M['T' .. n.text], M['T' .. S.nucleus(n.text)]
      if m and k then
        n.rise = (k.h - k.d) / 2                   -- a line of labels stands on one height
        n.rise = n.rise + .4 * ((m.h - m.d) / 2 - n.rise)
        size = max(size, 2 * (max(m.h - n.rise, m.d + n.rise) + .1))
      end
    end
  end
  for _, n in ipairs(net.nodes) do
    if n.class == 'label' and n.beside then n.w, n.h = size, size
    elseif n.class == 'label' then
      local m = M['T' .. n.text] or { w = 0 }
      if n.shape == 'plain' then n.w = m.w + .3
      else n.w = m.w + .72; if n.w < 1.2 * size then n.w = size end end
      n.h = size
      if n.def.points then
        local a, b = .42 * m.w, .3 * ((m.h or 0) + (m.d or 0))   -- the corners of a text are mostly empty
        local k = 1.2
        n.w, n.h = size, size
        repeat
          local q = G.polygon(n.def, k * size, min(k, 1.35) * size)
          local x, y = G.middle(q)
          local fits = n.wide > 1 or n.tall > 1 or k > 4
          if not fits then fits = true; for _, c in ipairs { { a, b }, { -a, b }, { a, -b }, { -a, -b } } do fits = fits and G.inside_polygon(q, x + c[1], y + c[2]) end end
          if n.wide == 1 and n.tall == 1 then n.w, n.h = k * size, min(k, 1.35) * size end
          k = k + .05
        until fits
      end
    elseif n.class == 'dot' then n.w, n.h = st.dot, st.dot
    elseif n.class then
      local a, b = n.class:match('^(.-)x(.*)$'); n.w, n.h = (tonumber(a) or 1.5) * size / 1.5, (tonumber(b) or 1.5) * size / 1.5   -- * is as large as the cells
    elseif n.dots then
      local m = M['T' .. n.text] or { w = 1, h = .5 }
      n.w, n.h = m.w + .2, .45
      if n.text == '\\vdots' then n.h = 1.2 end
    elseif n.perm then
      local far = 0                                -- the further a wire goes, the higher the cell
      for _, p in ipairs(n.pairs) do far = max(far, abs(N.centre(p[1])[1] - N.centre(p[2])[1])) end
      n.w, n.h = 1, size * (.55 + .4 * far)
    else n.w, n.h = 0, 0 end
    if n.look.size and n.class then
      local k = tonumber(n.look.size) or S.fail('size=%s is not a number', n.look.size)
      if n.class == 'label' and not n.beside and not n.def.points then n.w = n.w - n.h + k; n.h = k else n.w, n.h = k, k * n.h / n.w end
    end
  end
  return size
end

-- The height at which a picture sits on the axis of its formula.  Two sides of an equation
-- have the same open legs, so a picture sits there with its open legs to the left and right;
-- without any, with the middle of its rows.  axis=A chooses the tensor A, axis=2 the row 2 of
-- the plane, axis=middle the middle.
local function axis(net, proj)
  local want = net.opt.axis
  if want == 'middle' then return 0 end
  if tonumber(want or '') then return proj({ 0, net.V == 2 and tonumber(want) or 0, net.V == 3 and tonumber(want) or 0 })[2] end
  if want then return (N.named(net, want) or S.fail('axis: there is no tensor  %s', want)).y end
  local lo, hi = math.huge, -math.huge
  for _, l in ipairs(net.open) do if l.side == 'left' or l.side == 'right' then lo, hi = min(lo, l.e[2]), max(hi, l.e[2]) end end
  return lo <= hi and (lo + hi) / 2 or 0
end

function L.layout(w, net, M)
  local st = net.st
  local size = sizes(net, M, st)
  local U = net.V                                  -- the axis of the rows
  local O = 5 - U                                  -- the axis out of the plane
  local opt = net.opt
  local gap = st.gap
  if (net.crossings or 0) > 0 then gap = max(gap, .65) + .75 * net.crossings end
  local lo, hi, free = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }, { false, false, false }
  for _, n in ipairs(net.nodes) do if not n.string then for a = 1, 3 do
    lo[a], hi[a] = min(lo[a], n.lo[a]), max(hi[a], n.hi[a])
    if not integer(n.lo[a]) then free[a] = true end
  end end end
  if #net.nodes == 0 then lo, hi = { 1, 1, 1 }, { 1, 1, 1 } end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if abs(l.dir[O]) > EPS and not l.string then net.deep = true end end end
  if hi[O] - lo[O] > EPS then net.deep = true end
  local layered = net.deep and hi[O] - lo[O] > EPS
  st.solid = net.deep
  -- with several layers the rows are staggered so that no vertical wire crosses a tensor
  local stagger = layered and U == 2 and not opt.flat and max(2, min(4, hi[2] - lo[2] + 1))
  if stagger then gap = max(gap, stagger * (size / 2 + .15) - size) end
  st.gap, st.size = gap, size

  -- rows
  local heights, rowgap = {}, tonumber(opt.rowgap or '') or .95 * gap
  local shear = tonumber(opt.shear or '') or 0
  if stagger then rowgap, shear = .1 * size, (size + gap) / stagger end
  if opt.rowgap and (net.crossings or 0) > 0 then rowgap = rowgap + .75 * net.crossings end
  for _, n in ipairs(net.nodes) do if not n.string then
    for v = floor(n.lo[U] + .5), floor(n.hi[U] + .5) do
      heights[v] = max(heights[v] or 0, n.lo[U] == n.hi[U] and (n.class and n.class ~= 'label' and opt.empty and size or n.h) or size)
    end
  end end
  local metric = not opt.map and not layered and not (tonumber(opt.shear or '') or stagger)
  for _, n in ipairs(net.nodes) do if n.matrix then metric = false end end
  if (free[1] or free[U]) and not opt.rowgap or metric then   -- without matrix rows both axes have one scale
    free[1], free[U] = true, true
    rowgap = gap
  end
  local common = 0
  for _, n in ipairs(net.nodes) do if not n.string then common = max(common, n.lo[1] == n.hi[1] and n.w or 0, n.lo[U] == n.hi[U] and n.h or 0) end end
  local function lines(a, widths, gaps, g)
    if free[a] then
      local top = 0; for _, x in pairs(widths) do top = max(top, x) end
      if free[1] and free[U] and a ~= O then top = common end
      local r = { first = lo[a], last = hi[a], w = setmetatable({}, { __index = function() return top end }) }
      function r.at(t) return (t - (lo[a] + hi[a]) / 2) * (top + g) end
      return r
    end
    return ruler(floor(lo[a] + .5), floor(hi[a] + .5), widths, gaps, g)
  end
  local R = {}
  if free[U] then for _, n in ipairs(net.nodes) do heights[0] = max(heights[0] or 0, n.h) end end
  R[U] = lines(U, heights, {}, rowgap)

  -- cups are half circles over their rows
  for _, n in ipairs(net.nodes) do if n.bend == 'left' or n.bend == 'right' then
    n.rad = (R[U].at(n.hi[U]) - R[U].at(n.lo[U])) / 2
    n.lw = n.kind == 'tensor' and max(size, (M['T' .. n.text] or { w = 0 }).w + .6) or 0
    n.arc = min(n.rad, 1.7)
    n.w = n.arc + n.lw / 2
  end end

  -- columns
  local widths, gaps = {}, {}
  for _, n in ipairs(net.nodes) do if not n.string then
    local x = free[1] and 0 or floor(n.lo[1] + .5)
    if n.lo[1] == n.hi[1] or free[1] then widths[x] = max(widths[x] or 0, n.w) end
  end end
  if not opt.empty then for x = lo[1], hi[1] do if (widths[x] or 0) == 0 then widths[x] = .7 end end end
  for _, n in ipairs(net.nodes) do if not n.string and not free[1] then
    if n.bend == 'left' then gaps[n.hi[1]] = .3 elseif n.bend == 'right' then gaps[n.lo[1] - 1] = .3 end
    for _, l in ipairs(n.legs) do
      if l.word == 'right' and l.to and not l.wrap then
        local m = M['S' .. (l.label or l.to.label or '')]
        if m then gaps[n.hi[1]] = max(gaps[n.hi[1]] or gap, m.w + .5) end
      end
    end
  end end
  for _, n in ipairs(net.nodes) do if not free[1] and n.hi[1] > n.lo[1] and n.class == 'label' then
    local room = 0
    for x = n.lo[1], n.hi[1] do room = room + (widths[x] or 0) + (x < n.hi[1] and (gaps[x] or gap) or 0) end
    if n.w > room then for x = n.lo[1], n.hi[1] do widths[x] = (widths[x] or 0) + (n.w - room) / (n.hi[1] - n.lo[1] + 1) end end
  end end
  R[1] = lines(1, widths, gaps, gap)
  local depth = tonumber(opt.layer or '') or 0
  if depth == 0 then                               -- layers are lifted clear of each other
    depth = O ~= 3 and .9 * gap or layered and (hi[2] - lo[2]) * (size + rowgap) + .5 * gap + st.leg or 1.35 * gap
  end
  if free[O] then depth = depth + size end         -- room for tensors between the layers
  R[O] = { first = lo[O], last = hi[O], at = function(t) return (t - (lo[O] + hi[O]) / 2) * (size + depth) end }

  -- the three axes on paper
  local E = { { 1, 0 }, { 0, 1 }, { 0, 1 } }
  if U == 2 then
    if shear > 0 then
      E[2] = { shear / (size + rowgap), 1 }
    else E[3] = { .5, .5 } end
  else E[2] = { .5, .5 } end
  if opt.view then
    for a, v in ipairs(S.list(opt.view)) do E[a] = S.point(v) end
  end
  local map
  if opt.map then
    local f = S.list(opt.map)
    map = function(p)
      local env = { x = p[1], y = p[U], z = p[O], X = hi[1], Y = hi[U], u = size + gap, size = size, gap = gap }
      return { S.value(f[1], env), S.value(f[2], env) }
    end
  end
  local function proj(p)
    if map then return map(p) end
    local q = { 0, 0 }
    for a = 1, 3 do local r = R[a].at(p[a]); q[1] = q[1] + r * E[a][1]; q[2] = q[2] + r * E[a][2] end
    return q
  end
  local flat = not map and abs(E[1][2]) < EPS and abs(E[U][1]) < EPS
  local function toward(p, d)
    local h = 1e-4
    local a, b = proj { p[1] - h * d[1], p[2] - h * d[2], p[3] - h * d[3] }, proj { p[1] + h * d[1], p[2] + h * d[2], p[3] + h * d[3] }
    return unit { b[1] - a[1], b[2] - a[2] }
  end

  -- tensors; one that is not a rectangle of the grid is drawn by its outline
  local grid = flat and not free[1] and not free[U]
  for _, n in ipairs(net.nodes) do if not n.string then
    local a, b = proj(n.lo), proj(n.hi)
    n.outline = n.class == 'label' and not n.look.fan and not n.bend and (n.boxes and #n.boxes > 1 or not grid and (n.lo[1] ~= n.hi[1] or n.lo[U] ~= n.hi[U]))
    if flat and not free[1] then
      local l, r = R[1].at(n.lo[1]) - (widths[n.lo[1]] or 0) / 2, R[1].at(n.hi[1]) + (widths[n.hi[1]] or 0) / 2
      local shift = a[1] - R[1].at(n.lo[1])
      n.x = (l + r) / 2 + shift
      if n.hi[1] > n.lo[1] and not n.look.fan then n.w = r - l end
    else n.x = (a[1] + b[1]) / 2 end
    n.y = (a[2] + b[2]) / 2
    if flat and n.hi[U] > n.lo[U] and not n.centred and not n.look.fan and not (n.bend and n.kind == 'tensor') then n.h = b[2] - a[2] + size end
    if map and opt.turn then local d = toward(n.mid_site, { 1, 0, 0 }); n.angle = math.deg(math.atan(d[2], d[1])) end
    if n.lo[1] ~= n.hi[1] and n.class and n.class ~= 'label' then local c = n.class == 'dot' and st.dot or nil; if c then n.w = c end end
  end end
  for _, n in ipairs(net.nodes) do if n.def and not n.string and not n.outline then
    if n.def.points then n.points = G.polygon(n.def, n.w, n.h); n.tx, n.ty = G.middle(n.points) end
    local r = math.rad((n.angle or 0) + (tonumber(n.look.rotate) or 0))
    if r ~= 0 then n.turn = { math.cos(r), math.sin(r), -math.sin(r), math.cos(r) } end
    if n.look.lying then n.turn = { 1, 0, E[U][1], E[U][2] } end
  end end
  local function exit(n, p, d)                     -- where the ray from p along d leaves the tensor
    if n.w == 0 and n.h == 0 or d[1] == 0 and d[2] == 0 then return p end
    return G.leave({ p, { p[1] + d[1] * (n.w + n.h), p[2] + d[2] * (n.w + n.h) } }, n, st.corner)[1]
  end
  local function reach(n, d) if not n.def then return 0 end; local q = exit(n, { n.x, n.y }, d); return sqrt((q[1] - n.x) ^ 2 + (q[2] - n.y) ^ 2) end
  -- a leg slides along its side to where its partner is, if that makes the wire straight
  local function slack(l) return l.across and l.hi[l.across] - l.lo[l.across] or 0 end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local m = l.to
    if m and l.across and slack(l) > 0 and not n.centred and (slack(l) > slack(m) + EPS
      or slack(l) > slack(m) - EPS and n.hi[l.across] - n.lo[l.across] > m.node.hi[l.across] - m.node.lo[l.across] + EPS) then
      l.at = m.at or N.centre(m)[l.across]
    end
  end end
  local function foot(l)
    local n = l.node
    local c = N.centre(l); if l.at then c[l.across] = l.at end
    if l.port == 'wire' then l.p = { n.x, n.y }; l.d = { 0, 0 }; l.inside = true; return end
    l.d = l.string and l.dir[1] == 0 and l.dir[2] == 0 and l.dir[3] == 0 and { 0, 0 } or toward(c, l.dir)
    if n.string then l.p = { n.x, n.y }; return end
    if n.look.fan then l.p = { n.x, n.y }; l.fan = true; l.at_line = proj(c)
      if #n.legs > 0 and abs(l.lo[1] - n.lo[1]) < EPS and abs(l.hi[1] - n.hi[1]) < EPS then l.at_line[1] = n.x end
      return end
    if n.outline and grid then                      -- on the outline
      local q = proj(c)
      l.p = abs(l.dir[1]) > EPS and { R[1].at(c[1]) + l.d[1] * (widths[floor(c[1] + .5)] or size) / 2, q[2] }
        or { q[1], R[U].at(c[U]) + l.d[2] * (heights[floor(c[U] + .5)] or size) / 2 }
      return
    end
    if flat and not free[1] and l.dir[O] == 0 and not l.string and not l.link then
      local q = proj(c)
      if abs(l.dir[1]) > EPS and abs(l.dir[U]) < EPS then
        l.p = { n.x + l.d[1] * n.w / 2, n.hi[U] > n.lo[U] and q[2] or n.y + (l.across and l.at and l.at - n.mid_site[U] or 0) * n.h }
        if n.centred then l.p[2] = n.y end
        if n.def and n.class ~= 'dot' and not n.bend then l.p = exit(n, { n.x, l.p[2] }, l.d) end
        return
      elseif abs(l.dir[U]) > EPS and abs(l.dir[1]) < EPS then
        l.p = { n.hi[1] > n.lo[1] and q[1] or n.x + (l.across and l.at and l.at - n.mid_site[1] or 0) * n.w, n.y + l.d[2] * n.h / 2 }
        if n.def and n.class ~= 'dot' and not n.bend then l.p = exit(n, { l.p[1], n.y }, l.d) end
        return
      end
    end
    l.p = { n.x, n.y }; l.inside = true
    if n.kind == 'wire' or l.link or l.string then return end
    if n.hi[1] > n.lo[1] or n.hi[U] > n.lo[U] then l.p = proj(c) end
  end
  local function open_end(l)
    local n = l.node
    local len = st.leg
    if l.crossed then len = max(len, gap) end
    if l.fan then
      local q = { l.at_line[1], l.at_line[2] }
      local d = toward(n.mid_site, l.dir)
      local e = n.h / 2 + size * .6 + len
      l.e = abs(d[2]) > abs(d[1]) and { q[1], n.y + d[2] * e } or { n.x + d[1] * e, q[2] }
      l.d = unit { l.e[1] - l.p[1], l.e[2] - l.p[2] }
    elseif l.inside or n.string or map then
      local r = (n.string and 0 or reach(n, l.d)) + len
      l.e = { l.p[1] + l.d[1] * r, l.p[2] + l.d[2] * r }
    elseif abs(l.dir[1]) > EPS then
      local x = l.dir[1] > 0 and n.hi[1] or n.lo[1]
      l.e = { max(R[1].at(x) * l.d[1] + (widths[x] or 0) / 2, l.p[1] * l.d[1]) * l.d[1] + l.d[1] * len, l.p[2] }
    else
      local y = l.dir[U] > 0 and n.hi[U] or n.lo[U]
      if n.centred then l.e = { l.p[1], l.p[2] + l.d[2] * len }; return end
      l.e = { l.p[1], max(R[U].at(y) * l.d[2] + (heights[floor(y + .5)] or 0) / 2, l.p[2] * l.d[2]) * l.d[2] + l.d[2] * len }
    end
  end
  for _, n in ipairs(net.nodes) do if n.crossing then
    n.crossing.leg.crossed = true
    if n.crossing.far then n.crossing.far.crossed = true end
  end end
  for _, n in ipairs(net.nodes) do if not n.string then for _, l in ipairs(n.legs) do foot(l) end end end
  for _, n in ipairs(net.nodes) do if n.string then
    local L, F = n.crossing.leg, n.crossing.far
    if not F then open_end(L) end
    local b, t = F and F.p or L.e, n.crossing.t
    local a = L.p
    if L.inside and F then a = { L.p[1] + L.d[1] * reach(L.node, L.d), L.p[2] + L.d[2] * reach(L.node, L.d) }
      b = { F.p[1] + F.d[1] * reach(F.node, F.d), F.p[2] + F.d[2] * reach(F.node, F.d) }
    elseif L.inside then a = { L.p[1] + L.d[1] * reach(L.node, L.d), L.p[2] + L.d[2] * reach(L.node, L.d) } end
    n.x, n.y = a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]); n.w, n.h = st.dot * .9, st.dot * .9
    for _, l in ipairs(n.legs) do foot(l); if l.word == L.word and not l.to then l.tip = L.e end end
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if not l.to and not l.e then
      if l.tip then l.e = l.tip
      elseif type(l.outer) == 'string' then
        if l.end_at then l.e = proj(l.end_at) else l.e = { l.p[1] + .8 * l.d[1], l.p[2] + .8 * l.d[2] } end
      else open_end(l) end
    end
  end end
  net.axis = axis(net, proj)
  net.grid = grid
  net.R, net.proj, net.st, net.flat, net.lo, net.hi, net.widths, net.heights, net.U, net.O, net.map = R, proj, st, flat, lo, hi, widths, heights, U, O, map
  net.free = free
  net.lean = E[U]
  return net
end

return L
