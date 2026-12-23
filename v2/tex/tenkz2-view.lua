-- tenkz2, the view: a network, the sizes of its labels and a theme give TikZ code.
-- Positions are  p -> sum over the axes of  ruler(p_a) e_a ; a ruler keeps the gap between
-- neighbours constant instead of the distance of their centres.  All lengths are in em.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local V = {}
local EPS = 1e-6
local max, min, abs, sqrt, floor = math.max, math.min, math.abs, math.sqrt, math.floor

local function num(x) local s = string.format('%.3f', x):gsub('0+$', ''):gsub('%.$', ''); return s == '-0' and '0' or s end
local function pt(p) return '(' .. num(p[1]) .. ',' .. num(p[2]) .. ')' end

local function chain(...)                          -- styles from the general to the particular
  local out = {}
  for i = 1, select('#', ...) do local x = select(i, ...); if x and x ~= '' then out[#out + 1] = x end end
  return table.concat(out, ',')
end

-- ---------------------------------------------------------------- shapes
-- What the compiler knows about a shape: the size of its box and its outline, which is a
-- rectangle with round corners, an ellipse or a polygon.  Wires end on the outline.
function V.declare_shape(w, name, opt, code)
  local s = { class = 'label' }
  for _, o in ipairs(S.options(opt or '')) do
    if o.key == 'dot' then s.class = 'dot'; s.outline = 'round'
    elseif o.key:match('^[%d.*]+x[%d.*]+$') then s.class = o.key
    elseif o.key == 'round' or o.key == 'ellipse' then s.outline = o.key
    else S.fail('a shape has no option  %s', o.key) end
  end
  if code and code:match('^%s*%(') then s.points = S.list(code) end
  w.shapes[name] = s
end
local function polygon(def, w, h)
  local out = {}
  for i, p in ipairs(def.points) do out[i] = S.point(p, { w = w, h = h }) end
  return out
end
local function inside_polygon(q, x, y)
  local ins, j = false, #q
  for i = 1, #q do
    if (q[i][2] > y) ~= (q[j][2] > y) and x < (q[j][1] - q[i][1]) * (y - q[i][2]) / (q[j][2] - q[i][2]) + q[i][1] then ins = not ins end
    j = i
  end
  return ins
end
local function middle(q)                            -- the centre of mass of a polygon
  local a, x, y, j = 0, 0, 0, #q
  for i = 1, #q do
    local c = q[j][1] * q[i][2] - q[i][1] * q[j][2]
    a = a + c; x = x + c * (q[j][1] + q[i][1]); y = y + c * (q[j][2] + q[i][2]); j = i
  end
  return x / (3 * a), y / (3 * a)
end
-- is the point (x,y) of the paper inside the tensor?
local function contains(n, x, y, corner)
  if n.loops then
    local ins = false
    for _, q in ipairs(n.loops) do if inside_polygon(q, x, y) then ins = not ins end end
    return ins
  end
  x, y = x - n.x, y - n.y
  if n.turn then local a, b, c, d = table.unpack(n.turn); local det = a * d - b * c; x, y = (d * x - c * y) / det, (a * y - b * x) / det end
  if n.points then return inside_polygon(n.points, x, y) end
  local a, b = n.w / 2, n.h / 2
  if n.def.outline == 'ellipse' then return (x / a) ^ 2 + (y / b) ^ 2 <= 1 end
  local r = n.def.outline == 'round' and min(a, b) or min(a, b, n.class == 'label' and corner or 0)
  x, y = max(0, abs(x) - a + r), max(0, abs(y) - b + r)
  return x * x + y * y <= r * r + 1e-9
end
-- a curve is a line {p, q} or a cubic {p, c, d, q}
local function curve_at(c, t)
  local s = 1 - t
  if #c == 2 then return { s * c[1][1] + t * c[2][1], s * c[1][2] + t * c[2][2] } end
  local a, b, g, e = s ^ 3, 3 * s * s * t, 3 * s * t * t, t ^ 3
  return { a * c[1][1] + b * c[2][1] + g * c[3][1] + e * c[4][1], a * c[1][2] + b * c[2][2] + g * c[3][2] + e * c[4][2] }
end
local function mix(p, q, t) return { p[1] + t * (q[1] - p[1]), p[2] + t * (q[2] - p[2]) } end
local function head_of(c, t)                        -- the part of a curve from 0 to t
  if #c == 2 then return { c[1], mix(c[1], c[2], t) } end
  local a, b, g = mix(c[1], c[2], t), mix(c[2], c[3], t), mix(c[3], c[4], t)
  local d, e = mix(a, b, t), mix(b, g, t)
  return { c[1], a, d, mix(d, e, t) }
end
local function reversed(c) local out = {}; for i = #c, 1, -1 do out[#out + 1] = c[i] end; return out end
-- the part of a curve outside the tensor in which it begins
local function leave(c, n, corner)
  if not n or not n.def and not n.loops or n.bend or n.w == 0 then return c end
  local last
  for i = 0, 48 do local p = curve_at(c, i / 48); if contains(n, p[1], p[2], corner) then last = i / 48 end end
  if not last or last >= 1 then return c end
  local a, b = last, last + 1 / 48
  for _ = 1, 12 do local m = (a + b) / 2; local p = curve_at(c, m); if contains(n, p[1], p[2], corner) then a = m else b = m end end
  return reversed(head_of(reversed(c), 1 - a))
end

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
local SYMBOL = { ['\\bullet'] = true, ['\\circ'] = true, ['\\cdot'] = true, ['\\oplus'] = true, ['\\times'] = true, ['\\meter'] = true, [''] = true }
function V.texts(w, net)
  local list, seen = {}, {}
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and not n.string then
      n.shape, n.def = shape_of(w, net, n); n.class = n.def.class
      if n.class == 'label' then
        if n.look.label == 'none' then n.text = '' end
        if n.look.label and n.look.label ~= 'none' and n.look.label ~= 'inside' then n.beside = n.look.label end
      elseif not SYMBOL[n.text] and n.look.label ~= 'none' then n.beside = n.look.label or 'auto' end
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
local function unit(d) local n = sqrt(d[1] ^ 2 + d[2] ^ 2); if n < 1e-9 then return { 0, 0 } end; return { d[1] / n, d[2] / n } end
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
          local q = polygon(n.def, k * size, min(k, 1.35) * size)
          local x, y = middle(q)
          local fits = n.wide > 1 or n.tall > 1 or k > 4
          if not fits then fits = true; for _, c in ipairs { { a, b }, { -a, b }, { a, -b }, { -a, -b } } do fits = fits and inside_polygon(q, x + c[1], y + c[2]) end end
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

function V.layout(w, net, M)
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
    if n.def.points then n.points = polygon(n.def, n.w, n.h); n.tx, n.ty = middle(n.points) end
    local r = math.rad((n.angle or 0) + (tonumber(n.look.rotate) or 0))
    if r ~= 0 then n.turn = { math.cos(r), math.sin(r), -math.sin(r), math.cos(r) } end
    if n.look.lying then n.turn = { 1, 0, E[U][1], E[U][2] } end
  end end
  local function exit(n, p, d)                     -- where the ray from p along d leaves the tensor
    if n.w == 0 and n.h == 0 or d[1] == 0 and d[2] == 0 then return p end
    return leave({ p, { p[1] + d[1] * (n.w + n.h), p[2] + d[2] * (n.w + n.h) } }, n, st.corner)[1]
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
  net.grid = grid
  net.R, net.proj, net.st, net.flat, net.lo, net.hi, net.widths, net.heights, net.U, net.O, net.map = R, proj, st, flat, lo, hi, widths, heights, U, O, map
  net.free = free
  net.lean = E[U]
  return net
end

-- ---------------------------------------------------------------- drawing
-- the curve from p (leaving along d) to q (leaving along e); near an arc of a circle
local function connect(p, d, q, e, plain)
  local dx, dy = q[1] - p[1], q[2] - p[2]
  local dist = sqrt(dx * dx + dy * dy)
  if dist < 1e-3 then return end
  local u = { dx / dist, dy / dist }
  local function along(v, s) return v[1] == 0 and v[2] == 0 or abs(v[1] * u[2] - v[2] * u[1]) < .02 and s * (v[1] * u[1] + v[2] * u[2]) > -.5 end
  if plain or along(d, 1) and along(e, -1) then return { p, q } end
  if d[1] == 0 and d[2] == 0 then d = { u[1], u[2] } end
  if e[1] == 0 and e[2] == 0 then e = { -u[1], -u[2] } end
  local h
  if d[1] * e[1] + d[2] * e[2] < -.999 and d[1] * u[1] + d[2] * u[2] > .05 then h = max(dist * .5 * (d[1] * u[1] + d[2] * u[2]), .25 * dist)
  else
    local c = -(d[1] * e[1] + d[2] * e[2])
    local th = math.acos(max(-1, min(1, c)))        -- the angle through which the wire turns
    h = dist / (3 * math.cos(th / 4) ^ 2)
  end
  return { p, { p[1] + h * d[1], p[2] + h * d[2] }, { q[1] + h * e[1], q[2] + h * e[2] }, q }
end
local function path_of(c)
  if not c then return nil elseif type(c) == 'string' then return c
  elseif #c == 2 then return pt(c[1]) .. '--' .. pt(c[2]) end
  return pt(c[1]) .. '..controls' .. pt(c[2]) .. 'and' .. pt(c[3]) .. '..' .. pt(c[4])
end
local function tangent(c) local a, b = curve_at(c, .49), curve_at(c, .51); return unit { b[1] - a[1], b[2] - a[2] } end

-- the outline of a union of boxes: rectangles of cells and of the gaps between them, traced
-- with the inside on the left; edge(k, side) is the coordinate of a side of line k
local function outlines(covers, box, ex, ey, pad)
  local x1, x2, y1, y2 = box.lo[1], box.hi[1], box.lo[2], box.hi[2]
  local w, h = x2 - x1, y2 - y1
  local function full(i, j)                        -- even: a line, odd: the gap behind it
    if i < 0 or j < 0 or i > 2 * w or j > 2 * h then return false end
    for a = floor(i / 2), floor((i + 1) / 2) do for b = floor(j / 2), floor((j + 1) / 2) do
      if not covers(x1 + a, y1 + b) then return false end
    end end
    return true
  end
  local nextof = {}
  local function edge(a, b, c, d) nextof[a .. ',' .. b] = nextof[a .. ',' .. b] or {}; table.insert(nextof[a .. ',' .. b], { c, d }) end
  for i = 0, 2 * w do for j = 0, 2 * h do if full(i, j) then
    if not full(i, j - 1) then edge(i, j, i + 1, j) end
    if not full(i + 1, j) then edge(i + 1, j, i + 1, j + 1) end
    if not full(i, j + 1) then edge(i + 1, j + 1, i, j + 1) end
    if not full(i - 1, j) then edge(i, j + 1, i, j) end
  end end end
  local function X(i) return ex(x1 + floor(i / 2), i % 2 == 0 and -1 or 1) end
  local function Y(j) return ey(y1 + floor(j / 2), j % 2 == 0 and -1 or 1) end
  local loops = {}
  for i = 0, 2 * w + 1 do for j = 0, 2 * h + 1 do
    local start = nextof[i .. ',' .. j]
    while start and #start > 0 do
      local pts, p = {}, { i, j }
      repeat
        pts[#pts + 1] = p
        p = table.remove(nextof[p[1] .. ',' .. p[2]])
      until p[1] == i and p[2] == j
      local loop, n = {}, #pts
      for k = 1, n do
        local a, b, c = pts[(k - 2) % n + 1], pts[k], pts[k % n + 1]
        local ux, uy, vx, vy = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
        if ux ~= vx or uy ~= vy then loop[#loop + 1] = { X(b[1]) + pad * (uy + vy), Y(b[2]) - pad * (ux + vx) } end
      end
      loops[#loops + 1] = loop
    end
  end end
  return loops
end

function V.draw(w, net, M)
  V.layout(w, net, M)
  local st, size = net.st, net.st.size
  local R, U = net.R, net.U
  local layers = {}                                 -- { key, order, code }
  local function put(key, code) if code and code ~= '' then layers[#layers + 1] = { key, #layers, code } end end
  local BACK, WIRE, STRING, NODE, FRONT = -1e6, 0, 1, 2, 1e6

  -- in space, far things come first: back rows, then lower layers
  local rank = {}
  if st.solid then
    local list = {}
    for _, n in ipairs(net.nodes) do list[#list + 1] = n end
    table.sort(list, function(a, b)
      if abs(a.lo[2] - b.lo[2]) > EPS then return a.lo[2] > b.lo[2] end
      if abs(a.lo[3] - b.lo[3]) > EPS then return a.lo[3] < b.lo[3] end
      return a.lo[1] < b.lo[1]
    end)
    for i, n in ipairs(list) do rank[n] = i end
  end
  local function key_wire(a, b, base) if st.solid then return min(rank[a], rank[b or a]) - .5 end; return base end
  local function key_node(n) return st.solid and rank[n] or n.string and NODE + .5 or NODE end

  -- ------------------------------------------------------------ text
  -- a text near p on the side given by a letter or a direction
  local function text(p, side, body, how)
    if not body or body == '' then return '' end
    how = how or {}
    local kind, off = how.kind or 'S', how.off or 0
    local m = M[kind .. (how.measure or body)] or { w = .5, h = .5, d = 0 }
    local x, y, a = p[1], p[2], 'base'
    if side == 'u' then y = y + .15 + m.d + off
    elseif side == 'd' then y = y - .17 - max(m.h, .46) - off
    elseif side == 'l' then x, y, a = x - .14 - off, y - (m.h - m.d) / 2, 'base east'
    elseif side == 'r' then x, y, a = x + .14 + off, y - (m.h - m.d) / 2, 'base west'
    elseif side == 'c' then y = y - (m.h - m.d) / 2
    else                                            -- a direction
      x = x + side[1] * (m.w / 2 + .16 + off); y = y + side[2] * ((m.h + m.d) / 2 + .18 + off) - (m.h - m.d) / 2
    end
    return '\\tntext[' .. chain('anchor=' .. a, st.sty.note, how.style) .. ']{' .. num(x) .. '}{' .. num(y) .. '}{' .. (kind == 'T' and '\\textstyle ' or '\\scriptstyle ') .. body .. '}'
  end
  local function side_of(d)
    if d[2] > .99 then return 'u' elseif d[2] < -.99 then return 'd' elseif d[1] < -.99 then return 'l' elseif d[1] > .99 then return 'r' end
    return d
  end
  local SIDE = { above = 'u', below = 'd', left = 'l', right = 'r', inside = 'c', upleft = { -.72, .72 }, upright = { .72, .72 }, downleft = { -.72, -.72 }, downright = { .72, -.72 } }

  -- ------------------------------------------------------------ styles of wires
  -- what a tensor says about its legs holds along the whole wire, through wire cells
  local function along(l, key, value) while l do
    if l[key .. value] then return end
    l[key .. value] = true; l[key] = chain(l[key], value)
    if not l.to then return end
    l = l.to; l[key .. value] = true; l[key] = chain(l[key], value)
    local n, nxt = l.node, nil
    if n.kind == 'wire' then for _, p in ipairs(n.pairs) do if p[1] == l then nxt = p[2] elseif p[2] == l then nxt = p[1] end end end
    l = nxt
  end end
  local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
  local function string_color(k) return net.strings[k].look.tint or COLOURS[(k - 1) % #COLOURS + 1] end
  local function string_style(k) return chain(string_color(k), st.sty.string, net.strings[k].sty.string, net.strings[k].sty.bond) end
  local UPRIGHT = { up = true, down = true, inner = true }
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.word and not l.string then
    local class = UPRIGHT[l.word] and 'site' or 'bond'
    if n.string then class = nil end
    local s = chain(class and st.sty[class], n.sty.wire, class and n.sty[class], n.sty[l.word], l.sty, n.look.classical and l.word == 'right' and 'classical' or nil)
    if s ~= '' then along(l, 'line', s) end
  end end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.string then l.line = string_style(l.string) end end end
  local function wire(over, path, style, extra)
    path = path_of(path)
    if not path then return '' end
    return '\\tnwire' .. (over and 'over' or '') .. '[' .. chain(st.sty.wire, style, extra) .. ']{' .. path .. '}'
  end
  local function arrow(p, d, mark, style) if not mark then return '' end
    if mark == '/' then return '\\tnslash[' .. (style or '') .. ']{' .. num(p[1]) .. '}{' .. num(p[2]) .. '}' end
    local a = math.deg(math.atan(d[2], d[1])) + (mark == '<' and 180 or 0)
    return '\\tnarrow[' .. (style or '') .. ']{' .. num(p[1]) .. '}{' .. num(p[2]) .. '}{' .. num(a) .. '}'
  end

  -- a text clear of the open legs that leave the box b (x1,y1,x2,y2) near its middle
  local function clear(b, side, w)
    local far, cx, cy = 0, (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
    for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
      if l.e and not l.to and not l.hidden then
        local x, y = l.e[1], l.e[2]
        if (side == 'u' or side == 'd') and abs(x - cx) < w / 2 + .1 and l.p[2] >= b[2] - .1 and l.p[2] <= b[4] + .1 then far = max(far, side == 'u' and y - b[4] or b[2] - y)
        elseif (side == 'l' or side == 'r') and abs(y - cy) < .4 and l.p[1] >= b[1] - .1 and l.p[1] <= b[3] + .1 then far = max(far, side == 'r' and x - b[3] or b[1] - x) end
      end
    end end
    return far
  end

  -- ------------------------------------------------------------ remarks
  local bottom, top = R[U].first, R[U].last
  local function half(a, v)                         -- half the room of a line
    if net.free[a] then return R[a].w[0] / 2 end
    return a == U and max(net.heights[floor(v + .5)] or 0, .7 * size) / 2 or (net.widths[floor(v + .5)] or .7 * size) / 2
  end
  local function half_h(v) return half(U, v) end
  local function half_w(v) return half(1, v) end
  local grid = net.grid
  local function contour(n, pad)                    -- the outline of the sites of n on paper
    local lo, hi = { n.lo[1], n.lo[U] }, { n.hi[1], n.hi[U] }
    local whole = true
    for a = 1, 2 do whole = whole and integer(lo[a]) and integer(hi[a]) end
    local ex, ey, place
    if net.flat then
      ex = function(k, s) return R[1].at(k) + s * half_w(k) end; ey = function(k, s) return R[U].at(k) + s * half_h(k) end
      place = function(p) return p end
    else
      local e = (n.look.pad and 0 or .36); pad = 0
      ex = function(k, s) return k + s * e end; ey = ex
      place = function(p) local q = { n.lo[1], n.lo[2], n.lo[3] }; q[1], q[U] = p[1], p[2]; return net.proj(q) end
    end
    local loops
    if whole and #(n.boxes or {}) > 1 then
      loops = outlines(function(x, y) local q = { n.lo[1], n.lo[2], n.lo[3] }; q[1], q[U] = x, y; return N.covers(n, q) end, { lo = lo, hi = hi }, ex, ey, pad)
    else loops = {}
      for i, b in ipairs(n.boxes or { n }) do
        local x1, x2, y1, y2 = ex(b.lo[1], -1) - pad, ex(b.hi[1], 1) + pad, ey(b.lo[U], -1) - pad, ey(b.hi[U], 1) + pad
        loops[i] = { { x1, y1 }, { x2, y1 }, { x2, y2 }, { x1, y2 } }
      end
    end
    local code, box = {}, { 1e9, 1e9, -1e9, -1e9 }
    if n.kind == 'tensor' then n.loops = {} end
    for k, l in ipairs(loops) do
      local c, points = {}, {}
      for i, p in ipairs(l) do
        local q = place(p); c[i] = pt(q); points[i] = q
        box = { min(box[1], q[1]), min(box[2], q[2]), max(box[3], q[1]), max(box[4], q[2]) }
      end
      code[#code + 1] = table.concat(c, '--') .. '--cycle'
      if n.loops then n.loops[k] = points end
    end
    return table.concat(code, ' '), box
  end
  for _, n in ipairs(net.nodes) do if n.outline then n.contour = contour(n, 0) end end
  for _, n in ipairs(net.marks) do
    local kind, tint = n.look.mark, n.look.tint
    local style = chain(st.sty.mark, tint and (kind == 'region' and 'fill=' .. tint .. '!' .. num(min(st.tint, 25)) .. '!paper,draw=' .. tint .. '!60!paper' or 'color=' .. tint), n.sty.tensor)
    if n.look.label == 'none' then n.text = '' end
    local lstyle = chain(tint and 'text=' .. tint, n.sty.label)
    local where = n.look.label
    if kind == 'text' then
      local p = net.proj { (n.lo[1] + n.hi[1]) / 2, (n.lo[2] + n.hi[2]) / 2, (n.lo[3] + n.hi[3]) / 2 }
      put(FRONT, text(p, SIDE[where or 'inside'], n.text, { kind = 'T', style = chain('text=label', n.sty.tensor, lstyle) }))
    elseif kind == 'region' then
      local path, b = contour(n, tonumber(n.look.pad) or min(.28, .46 * st.gap))
      local cx, cy = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
      if n.look.shape == 'ellipse' then path = pt { cx, cy } .. ' ellipse[x radius=' .. num((b[3] - b[1]) * .62) .. ',y radius=' .. num((b[4] - b[2]) * .62) .. ']' end
      put(BACK - (b[3] - b[1]) * (b[4] - b[2]), '\\tnregion[' .. style .. ']{' .. path .. '}')
      local at = { above = { cx, b[4] }, below = { cx, b[2] }, left = { b[1], cy }, right = { b[3], cy }, inside = { cx, cy },
        upright = { b[3], b[4] }, upleft = { b[1], b[4] }, downright = { b[3], b[2] }, downleft = { b[1], b[2] } }
      where = where or 'below'
      if n.text ~= '' then put(FRONT, text(at[where], SIDE[where], n.text, { style = chain('tnhalo', lstyle), off = clear(b, SIDE[where], (M['S' .. n.text] or { w = 0 }).w) })) end
    else                                            -- brace, span, line: from one end to the other
      local a, b = net.proj(n.lo), net.proj(n.hi)
      if n.back and n.look.arrow then a, b = b, a end
      local wide = abs(b[1] - a[1]) >= abs(b[2] - a[2])
      local up = where == 'above' or where == 'left'
      local s = up and 1 or -1
      local e
      if kind == 'line' then
        local ext = (n.look.extend and tonumber(n.look.extend) or (size / 2 + st.leg))
        if n.look.arrow then ext = 0 end
        local d = unit { b[1] - a[1], b[2] - a[2] }
        if d[1] == 0 and d[2] == 0 then d = { 0, 1 } end
        a = { a[1] - ext * d[1], a[2] - ext * d[2] }; b = { b[1] + ext * d[1], b[2] + ext * d[2] }
        put(FRONT, '\\tnline[' .. style .. ']{' .. pt(a) .. '--' .. pt(b) .. '}')
        put(FRONT, text(wide and { (a[1] + b[1]) / 2, a[2] } or up and (a[2] > b[2] and a or b) or (a[2] > b[2] and b or a), wide and (up and 'u' or 'd') or (up and 'u' or 'd'), n.text, { style = lstyle }))
      else
        local far = size / 2 + .22                  -- clear of the legs that point this way
        for _, m in ipairs(net.nodes) do
          local inside = m.lo[1] >= n.lo[1] - EPS and m.hi[1] <= n.hi[1] + EPS and (not wide or m.lo[U] >= n.lo[U] - EPS and m.hi[U] <= n.hi[U] + EPS)
          if inside and wide then for _, l in ipairs(m.legs) do
            if not l.to and l.e and (l.e[2] - (up and b[2] or a[2])) * s > 0 then far = max(far, abs(l.e[2] - (up and b[2] or a[2])) + .15) end
          end end
        end
        if wide then a = { a[1] - half_w(n.lo[1]), a[2] + s * far }; b = { b[1] + half_w(n.hi[1]), b[2] + s * far }
        else a = { a[1] - s * far, a[2] - half_h(n.lo[U]) }; b = { b[1] - s * far, b[2] + half_h(n.hi[U]) } end
        if kind == 'span' then put(FRONT, '\\tnline[' .. style .. ']{' .. pt(a) .. '--' .. pt(b) .. '}')
          put(FRONT, text({ (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }, wide and (up and 'u' or 'd') or (up and 'l' or 'r'), n.text, { style = lstyle }))
        else
          local h = .3
          local L = wide and b[1] - a[1] or b[2] - a[2]
          local q = min(.45, L / 4)
          local function P(t, v) if wide then return pt { a[1] + t, a[2] + s * v } end; return pt { a[1] - s * v, a[2] + t } end
          put(FRONT, '\\tnline[' .. style .. ']{' .. P(0, 0) .. '..controls' .. P(.05, h) .. 'and' .. P(.1, h / 2) .. '..' .. P(q, h / 2) .. '--' .. P(L / 2 - q, h / 2)
            .. '..controls' .. P(L / 2 - .1, h / 2) .. 'and' .. P(L / 2 - .03, h / 2) .. '..' .. P(L / 2, h) .. '..controls' .. P(L / 2 + .03, h / 2) .. 'and' .. P(L / 2 + .1, h / 2) .. '..' .. P(L / 2 + q, h / 2)
            .. '--' .. P(L - q, h / 2) .. '..controls' .. P(L - .1, h / 2) .. 'and' .. P(L - .05, h) .. '..' .. P(L, 0) .. '}')
          local tip = wide and { a[1] + L / 2, a[2] + s * h } or { a[1] - s * h, a[2] + L / 2 }
          put(FRONT, text(tip, wide and (up and 'u' or 'd') or (up and 'l' or 'r'), n.text, { style = lstyle }))
        end
      end
    end
  end

  -- ------------------------------------------------------------ traces
  -- a rounded loop, above the first of several rows and below the others
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.wrap == 1 and l.dir[1] > 0 and not net.map and net.flat then
      l.loop = true; l.to.loop = true
      local v = floor((l.at and l.across == U and l.at or n.mid_site[U]) + .5)
      local s = (v == top and top > bottom) and 1 or -1
      local y = R[U].at(v) + s * ((net.heights[v] or size) / 2 + ((v == top or v == bottom) and .55 or .38))
      local xr = R[1].at(R[1].last) + (net.widths[R[1].last] or 0) / 2 + .75
      local xl = R[1].at(R[1].first) - (net.widths[R[1].first] or 0) / 2 - .75
      put(WIRE - .5, wire(false, pt(l.p) .. '--' .. pt { xr, l.p[2] } .. '--' .. pt { xr, y } .. '--' .. pt { xl, y } .. '--' .. pt { xl, l.to.p[2] } .. '--' .. pt(l.to.p), l.line, 'tnround'))
      net.looped = true
    end
  end end

  -- ------------------------------------------------------------ wires
  local function clip(c, l, m)                      -- the part of a curve between the outlines of its tensors
    if not c then return nil end
    c = leave(c, l.node, st.corner)
    return m and reversed(leave(reversed(c), m.node, st.corner)) or c
  end
  local done = {}
  local function facing_away(l, m)
    local x, y = m.p[1] - l.p[1], m.p[2] - l.p[2]
    return l.d[1] * m.d[1] + l.d[2] * m.d[2] < -.99 and l.d[1] * x + l.d[2] * y < 0 and abs(l.d[1] * y - l.d[2] * x) < .02
  end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local m = l.to
    if m and not done[l] and not l.loop then
      done[l], done[m] = true, true
      local plain = l.fan or m.fan or l.link or (st.solid and not l.string and not l.routed)
      local style, path, extra = chain(l.line, m.line ~= l.line and m.line or nil), nil, nil
      if l.wrap and not net.map then                -- the far neighbour: two stubs
        for _, x in ipairs { l, m } do
          local e = { x.p[1] + x.d[1] * (size / 2 + st.leg), x.p[2] + x.d[2] * (size / 2 + st.leg) }
          put(key_wire(n, x.node, WIRE), wire(false, pt(x.p) .. '--' .. pt(e), style) .. '\\tnstub[' .. style .. ']{' .. pt(e) .. '}{' .. num(math.deg(math.atan(x.d[2], x.d[1]))) .. '}')
        end
      elseif not l.link and facing_away(l, m) then                 -- once around the tensors in between
        local c, dx = .32, max(n.w, m.node.w) / 2 + .42
        local a, b = l, m
        local side = abs(a.d[2]) > .5 and { 1, 0 } or { 0, -1 }
        if side[2] ~= 0 then dx = max(n.h, m.node.h) / 2 + .42 end
        local function go(x, out, off) return pt { x.p[1] + x.d[1] * out + side[1] * off, x.p[2] + x.d[2] * out + side[2] * off } end
        path, extra = go(a, 0, 0) .. '--' .. go(a, c, 0) .. '--' .. go(a, c, dx) .. '--' .. go(b, c, dx) .. '--' .. go(b, c, 0) .. '--' .. go(b, 0, 0), 'rounded corners=.32em'
      else path = clip(connect(l.p, l.d, m.p, m.d, plain), l, m) end
      local code = wire(st.solid or (net.looped and abs(l.d[2]) > .9 and top - bottom > 1), path, style, extra)
      local label, mark = l.label or m.label, l.arrow or m.arrow
      if label or mark then                         -- at the middle of the visible part
        local mid, d = { (l.p[1] + m.p[1]) / 2, (l.p[2] + m.p[2]) / 2 }, unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
        if type(path) == 'table' then mid, d = curve_at(path, .5), tangent(path) end
        if mark and path then code = code .. arrow(mid, l.arrow and d or { -d[1], -d[2] }, mark, style) end
        if label then
          local side = abs(d[2]) < .05 and 'u' or abs(d[1]) < .05 and 'r' or d[1] * d[2] > 0 and { -abs(d[2]), abs(d[1]) } or { abs(d[2]), abs(d[1]) }
          put(FRONT, text(mid, side, label, { off = mark and .06 or 0, style = l.label_style or m.label_style }))
        end
      end
      put(key_wire(n, m.node, l.string and STRING or WIRE), code)
    elseif not m and not l.hidden and not l.tie and not n.dots and l.e then
      local e = l.e
      if net.looped and abs(l.d[2]) > .9 and (l.d[2] < 0 or top > bottom) then e = { e[1], e[2] + l.d[2] * .35 } end
      local style = l.line
      local path = clip(connect(l.p, l.d, e, { -l.d[1], -l.d[2] }, l.fan or l.port == 'wire'), l)
      put(key_wire(n, nil, l.string and STRING or WIRE), wire(st.solid or net.looped and abs(l.d[2]) > .9, path, style)
        .. (path and arrow(curve_at(path, .5), tangent(path), l.arrow, style) or ''))
      put(FRONT, text(e, side_of(l.fan and (abs(l.d[2]) > .5 and { 0, l.d[2] > 0 and 1 or -1 }) or l.port == 'wire' and unit { e[1] - l.p[1], e[2] - l.p[2] } or l.d), l.label, { style = l.label_style }))
    end
  end end

  -- wire cells
  for _, n in ipairs(net.nodes) do if n.kind == 'wire' and not n.dots then
    for i, p in ipairs(n.pairs) do
      local a, b = p[1], p[2]
      local function inward(l) return { -l.d[1], -l.d[2] } end
      if n.bend == 'left' or n.bend == 'right' then -- drawn below
      elseif n.corner then put(WIRE, wire(false, pt(a.p) .. '--' .. pt { a.d[1] == 0 and a.p[1] or b.p[1], a.d[1] == 0 and b.p[2] or a.p[2] } .. '--' .. pt(b.p), a.line, 'tnround'))
      elseif n.perm then put(WIRE + .1, wire(true, connect(a.p, inward(a), b.p, inward(b)), a.line))
      elseif n.bend then put(WIRE, wire(false, connect(a.p, inward(a), b.p, inward(b)), a.line))
      elseif abs(a.p[1] - b.p[1]) + abs(a.p[2] - b.p[2]) > .01 then put(WIRE + (i - 1) * .1, wire(i > 1, pt(a.p) .. '--' .. pt(b.p), a.line))
      elseif n.crossing_wires and i == 2 then put(WIRE + .1, wire(true, pt { n.x, n.y + .32 } .. '--' .. pt { n.x, n.y - .32 }, a.line)) end
    end
  end end
  for _, n in ipairs(net.nodes) do if n.bend == 'left' or n.bend == 'right' then
    local a, b = n.legs[1].p, n.legs[2].p
    local s = n.bend == 'left' and -1 or 1
    local r = n.arc
    local x = a[1] + s * r
    local k = r * .5523
    put(WIRE, wire(false, pt(a) .. '..controls' .. pt { a[1] + s * k, a[2] } .. 'and' .. pt { x, a[2] - r + k } .. '..' .. pt { x, a[2] - r }
      .. '--' .. pt { x, b[2] + r } .. '..controls' .. pt { x, b[2] + r - k } .. 'and' .. pt { b[1] + s * k, b[2] } .. '..' .. pt(b), n.legs[1].line))
    n.x, n.w = x, n.lw
  end end

  -- ------------------------------------------------------------ tensors
  local AROUND = { 'below', 'above', 'upright', 'upleft', 'downright', 'downleft', 'right', 'left' }
  local TOWARD = { above = { 0, 1 }, below = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 }, upright = { .7, .7 }, upleft = { -.7, .7 }, downright = { .7, -.7 }, downleft = { -.7, -.7 } }
  for _, n in ipairs(net.nodes) do
    if n.dots then
      put(NODE, '\\tnlabel[]{' .. num(n.x) .. '}{' .. num(n.y - (n.text == '\\vdots' and .45 or .25)) .. '}{' .. n.text .. '}')
    elseif n.kind == 'tensor' then
      local tint = n.look.tint or n.bend and 'orange' or 'gray'
      local fill = n.look.tint == 'none' and 'fill=none' or 'fill=' .. tint .. '!' .. num(st.tint) .. '!paper'
      if n.string then fill = (n.class == 'dot' and 'fill=' or 'draw=') .. string_color(n.string) .. (n.class == 'dot' and '' or ',fill=paper') end
      local style = chain(fill, st.sty.tensor, n.sty.tensor)
      local code
      local x, y = n.x, n.y
      if n.outline then                             -- the text stands in the largest box
        code = '\\tnoutline[' .. style .. ']{' .. n.contour .. '}'
        local best, area = n, 0
        for _, b in ipairs(n.boxes or {}) do local k = (b.hi[1] - b.lo[1] + 1) * (b.hi[U] - b.lo[U] + 1); if k > area then best, area = b, k end end
        local p = net.proj { (best.lo[1] + best.hi[1]) / 2, (best.lo[2] + best.hi[2]) / 2, (best.lo[3] + best.hi[3]) / 2 }; x, y = p[1], p[2]
      else
        local turn = 'rotate=' .. num((n.angle or 0) + (tonumber(n.look.rotate) or 0))
        if n.look.lying and net.lean then turn = 'cm={1,0,' .. num(net.lean[1]) .. ',' .. num(net.lean[2]) .. ',(0,0)}' end
        if n.points then
          local c = {}
          for i, q in ipairs(n.points) do local t = n.turn or { 1, 0, 0, 1 }; c[i] = pt { n.x + t[1] * q[1] + t[3] * q[2], n.y + t[2] * q[1] + t[4] * q[2] } end
          code = '\\tnoutline[' .. style .. ']{' .. table.concat(c, '--') .. '--cycle}'
          x, y = n.x + n.tx, n.y + n.ty
        else code = '\\tnshapeat[' .. style .. ']{' .. n.shape .. '}{' .. num(n.x) .. '}{' .. num(n.y) .. '}{' .. num(n.w) .. '}{' .. num(n.h) .. '}{' .. turn .. '}' end
      end
      local lstyle = chain(st.sty.label, n.sty.label)
      if n.beside then                              -- in the first direction that no leg takes
        local side = n.beside
        if side == 'auto' then
          for _, d in ipairs(AROUND) do
            local free, v = true, TOWARD[d]
            for _, l in ipairs(n.legs) do if not l.hidden then
              local e = l.d
              if e[1] == 0 and e[2] == 0 then local q = l.to and { l.to.node.x or 0, l.to.node.y or 0 } or l.e or { n.x, n.y }; e = unit { q[1] - n.x, q[2] - n.y } end
              if e[1] * v[1] + e[2] * v[2] > .8 * sqrt(v[1] ^ 2 + v[2] ^ 2) then free = false end
            end end
            if free then side = d; break end
          end
          if side == 'auto' then side = 'upright' end
        end
        local v = TOWARD[side] or { 0, 0 }
        put(FRONT, text({ n.x + v[1] * n.w / 2, n.y + v[2] * n.h / 2 }, SIDE[side], n.text, { kind = 'T', style = chain('text=label', lstyle), off = -.06 }))
      elseif n.class == 'label' then
        code = code .. '\\tnlabel[' .. (lstyle ~= '' and lstyle or '') .. ']{' .. num(x) .. '}{' .. num(y - n.rise) .. '}{' .. n.text .. '}'
      end
      if n.look.note then
        local b = { n.x - n.w / 2, n.y - n.h / 2, n.x + n.w / 2, n.y + n.h / 2 }
        put(FRONT, text({ n.x, b[4] }, 'u', n.look.note, { off = clear(b, 'u', M['S' .. n.look.note].w) }))
      end
      put(key_node(n), code)
    end
  end

  -- the name of a string stands at its beginning, or outside a closed one
  for k, s in ipairs(net.strings) do if s.look.label ~= 'none' then
    local first = s.path[1]
    local body = s.text
    local how = { style = 'text=' .. string_color(k) }
    if first and first.enter and first.enter.outer == 'start' and first.enter.e then put(FRONT, text(first.enter.e, side_of(first.enter.d), body, how))
    elseif #s.path > 1 then
      local a, b = s.path[1].leave, s.path[2].enter
      if a and b and a.p and b.p then
        local mid = { (a.p[1] + b.p[1]) / 2, (a.p[2] + b.p[2]) / 2 }
        local d = unit { a.d[1] + b.d[1], a.d[2] + b.d[2] }
        if d[1] == 0 and d[2] == 0 then d = { -a.d[2], a.d[1] } end
        local q = .2 * sqrt((a.p[1] - b.p[1]) ^ 2 + (a.p[2] - b.p[2]) ^ 2)
        put(FRONT, text({ mid[1] + d[1] * q, mid[2] + d[2] * q }, side_of(d), body, how))
      end
    end
  end end
  for _, c in ipairs(S.list(net.opt.cut or '')) do
    local kv = S.split(c, ':', 2)
    local t = S.value(kv[1], {})
    local x = R[1].at(t)
    local i = floor(t)
    if net.widths[i] and net.widths[i + 1] then x = (R[1].at(i) + net.widths[i] / 2 + R[1].at(i + 1) - net.widths[i + 1] / 2) / 2 end
    local y1, y2 = R[U].at(bottom) - size / 2 - st.leg, R[U].at(top) + size / 2 + st.leg
    put(FRONT, '\\tnline[red, dashes]{' .. pt { x, y2 } .. '--' .. pt { x, y1 } .. '}' .. text({ x, y1 }, 'd', S.trim(kv[2] or '')))
  end
  if type(net.opt.draw) == 'string' then
    local c = {}
    for _, n in ipairs(net.nodes) do
      local name = n.look.name or (not n.string and num(n.lo[1]) .. '-' .. num(n.hi[net.U]))
      if name then
        c[#c + 1] = '\\coordinate(' .. name .. ')at' .. pt { n.x, n.y } .. ';'
        for _, l in ipairs(n.legs) do if l.word then c[#c + 1] = '\\coordinate(' .. name .. ' ' .. l.word .. ')at' .. pt(l.e or l.p) .. ';' end end
      end
    end
    put(FRONT, table.concat(c) .. net.opt.draw)
  end

  table.sort(layers, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end; return a[2] < b[2] end)
  local out = {}
  for _, l in ipairs(layers) do out[#out + 1] = l[3] end
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.corner) .. '}{' .. (net.opt.theme and V.palette(w, net.opt.theme) or '') .. '}' .. table.concat(out, '%\n') .. '\\end{tnpicture}'
end

-- the colours of a theme, as TeX code
function V.palette(w, name)
  local out, seen, list = {}, {}, {}
  local function read(name)
    for _, o in ipairs(w.themes[name]) do
      if o.key == 'theme' then read(o.value)
      elseif o.key == 'palette' then for _, c in ipairs(S.options(o.value)) do if not seen[c.key] then list[#list + 1] = c.key end; seen[c.key] = c.value end end
    end
  end
  read(name)
  for _, k in ipairs(list) do out[#out + 1] = '\\definecolor{' .. k .. '}{HTML}{' .. seen[k] .. '}' end
  return table.concat(out)
end

return V
