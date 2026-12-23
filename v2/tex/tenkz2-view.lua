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

-- ---------------------------------------------------------------- themes
function V.theme(w, name, into)
  into = into or {}
  for _, o in ipairs(w.themes[name] or S.fail('the theme  %s  is not declared', name)) do
    if o.key == 'theme' then V.theme(w, o.value, into)
    else into[o.key] = tonumber(o.value or '') or o.value end
  end
  return into
end
local function style_of(w, net)
  local st = V.theme(w, net.opt.theme or w.theme or 'soft')
  for _, k in ipairs { 'size', 'gap', 'leg', 'dot', 'stroke', 'corner' } do if net.opt[k] then st[k] = tonumber(net.opt[k]) end end
  return st
end

-- ---------------------------------------------------------------- texts to measure
local function add_text(list, seen, style, text)
  if text and text ~= '' and not seen[style .. text] then seen[style .. text] = true; list[#list + 1] = { style = style, text = text } end
end
local function shape_of(w, net, n)
  local s = n.look.shape
  if not s then
    local vertical = false
    for _, l in ipairs(n.legs) do vertical = vertical or l.word == 'up' or l.word == 'down' or l.word:match('^up') or l.word:match('^down') end
    s = n.string and 'bead' or (n.bend or n.look.fan) and 'round' or type(net.opt.shape) == 'string' and net.opt.shape or vertical and 'box' or 'round'
  end
  return s, w.shapes[s] or S.fail('the shape  %s  is not declared', s)
end
function V.texts(w, net)
  local list, seen = {}, {}
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' and not n.string then
      n.shape, n.class = shape_of(w, net, n)
      if n.class == 'label' then add_text(list, seen, 'T', n.text); add_text(list, seen, 'T', S.nucleus(n.text)) end
    elseif n.string then n.shape, n.class = shape_of(w, net, n)
    elseif n.dots then add_text(list, seen, 'T', n.text) end
    for _, l in ipairs(n.legs) do add_text(list, seen, 'S', l.label) end
  end
  for _, s in ipairs(net.strings) do add_text(list, seen, 'S', s.text) end
  for _, r in ipairs(net.regions) do if r.note ~= '' then add_text(list, seen, 'S', S.unbrace(r.note:sub(2))) end end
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
    if n.class == 'label' then
      local m, k = M['T' .. n.text], M['T' .. S.nucleus(n.text)]
      if m and k then
        n.rise = (k.h - k.d) / 2
        size = max(size, 2 * (max(m.h - n.rise, m.d + n.rise) + .1))
      end
    end
  end
  for _, n in ipairs(net.nodes) do
    if n.class == 'label' then
      local m = M['T' .. n.text] or { w = 0 }
      if n.shape == 'plain' then n.w = m.w + .3
      else n.w = m.w + .72; if n.w < 1.2 * size then n.w = size end end
      n.h = size
    elseif n.class == 'dot' then n.w, n.h = st.dot, st.dot
    elseif n.class then
      local a, b = n.class:match('^(.-)x(.*)$'); n.w, n.h = tonumber(a) * size / 1.5, tonumber(b) * size / 1.5
    elseif n.dots then
      local m = M['T' .. n.text] or { w = 1, h = .5 }
      n.w, n.h = m.w + .2, .45
      if n.text == '\\vdots' then n.h = 1.2 end
    elseif n.perm then n.w, n.h = 1, .9 * size
    else n.w, n.h = 0, 0 end
  end
  return size
end

function V.layout(w, net, M)
  local st = style_of(w, net)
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
  local solid = net.V == 2 and not opt.flat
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
      heights[v] = max(heights[v] or 0, n.lo[U] == n.hi[U] and n.h or size)
    end
  end end
  local function lines(a, widths, gaps, g)
    if free[a] then                                 -- sites off the lattice: a uniform scale
      local top = 0; for _, x in pairs(widths) do top = max(top, x) end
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
    else E[3] = { -.5, .5 } end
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

  -- tensors
  for _, n in ipairs(net.nodes) do if not n.string then
    local a, b = proj(n.lo), proj(n.hi)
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
  local function reach(n, d)                       -- half the size of a tensor in a direction
    if n.w == 0 and n.h == 0 then return 0 end
    if abs(n.w - n.h) < .02 and n.shape ~= 'box' then return n.h / 2 end
    return min(abs(d[1]) > EPS and n.w / 2 / abs(d[1]) or 1e9, abs(d[2]) > EPS and n.h / 2 / abs(d[2]) or 1e9)
  end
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
    l.d = l.string and l.dir[1] == 0 and l.dir[2] == 0 and l.dir[3] == 0 and { 0, 0 } or toward(c, l.dir)
    if n.string then l.p = { n.x, n.y }; return end
    if n.look.fan then l.p = { n.x, n.y }; l.fan = true; l.at_line = proj(c)
      if #n.legs > 0 and abs(l.lo[1] - n.lo[1]) < EPS and abs(l.hi[1] - n.hi[1]) < EPS then l.at_line[1] = n.x end
      return end
    if flat and not free[1] and l.dir[O] == 0 and not l.string and not l.link then
      local q = proj(c)
      if abs(l.dir[1]) > EPS and abs(l.dir[U]) < EPS then
        l.p = { n.x + l.d[1] * n.w / 2, q[2] }
        if #n.legs > 0 and n.centred then l.p[2] = n.y end
        return
      elseif abs(l.dir[U]) > EPS and abs(l.dir[1]) < EPS then
        l.p = { (n.hi[1] > n.lo[1]) and q[1] or n.x, n.y + l.d[2] * n.h / 2 }; return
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
  net.R, net.proj, net.st, net.flat, net.lo, net.hi, net.widths, net.heights, net.U, net.O, net.map = R, proj, st, flat, lo, hi, widths, heights, U, O, map
  net.free = free
  return net
end

-- ---------------------------------------------------------------- drawing
-- the wire from p (leaving along d) to q (leaving along e); near an arc of a circle
local function connect(p, d, q, e, plain)
  local dx, dy = q[1] - p[1], q[2] - p[2]
  local dist = sqrt(dx * dx + dy * dy)
  if dist < 1e-3 then return end
  local u = { dx / dist, dy / dist }
  local straight = plain or ((abs(d[1] * u[2] - d[2] * u[1]) < .02 or d[1] == 0 and d[2] == 0) and (abs(e[1] * u[2] - e[2] * u[1]) < .02 or e[1] == 0 and e[2] == 0)
    and d[1] * u[1] + d[2] * u[2] > -.5 and e[1] * u[1] + e[2] * u[2] < .5)
  if straight then return pt(p) .. '--' .. pt(q) end
  if d[1] == 0 and d[2] == 0 then d = { u[1], u[2] } end
  if e[1] == 0 and e[2] == 0 then e = { -u[1], -u[2] } end
  local h
  if d[1] * e[1] + d[2] * e[2] < -.999 and d[1] * u[1] + d[2] * u[2] > .05 then h = max(dist * .5 * (d[1] * u[1] + d[2] * u[2]), .25 * dist)
  else
    local c = -(d[1] * e[1] + d[2] * e[2])
    local th = math.acos(max(-1, min(1, c)))        -- the angle through which the wire turns
    h = dist / (3 * math.cos(th / 4) ^ 2)
  end
  return pt(p) .. '..controls' .. pt { p[1] + h * d[1], p[2] + h * d[2] } .. 'and' .. pt { q[1] + h * e[1], q[2] + h * e[2] } .. '..' .. pt(q)
end

function V.draw(w, net, M)
  V.layout(w, net, M)
  local st, size = net.st, net.st.size
  local layers = {}                                 -- { key, order, code }
  local function put(key, code) layers[#layers + 1] = { key, #layers, code } end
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
  local function wire(kind, path, color) if path then return '\\tnwire' .. kind .. '{' .. (color or '') .. '}{' .. path .. '}' end; return '' end

  -- script labels
  local function note(p, side, text, off)
    if not text or text == '' then return '' end
    local m = M['S' .. text] or { w = .5, h = .5, d = 0 }
    off = off or 0
    local x, y, a = p[1], p[2], 'c'
    if side == 'u' then y = y + .15 + m.d + off
    elseif side == 'd' then y = y - .17 - max(m.h, .46) - off
    elseif side == 'l' then x, y, a = x - .14, y - .16, 'r'
    elseif side == 'r' then x, y, a = x + .14, y - .16, 'l'
    else                                            -- a direction
      local ht = m.h + m.d
      x = x + side[1] * (m.w / 2 + .16 + off); y = y + side[2] * (ht / 2 + .18 + off) - (m.h - m.d) / 2
    end
    return '\\tnnote{' .. num(x) .. '}{' .. num(y) .. '}{' .. a .. '}{' .. text .. '}'
  end
  local function side_of(d)
    if d[2] > .99 then return 'u' elseif d[2] < -.99 then return 'd' elseif d[1] < -.99 then return 'l' elseif d[1] > .99 then return 'r' end
    return d
  end
  local function arrow(p, d, mark) if not mark then return '' end
    local a = math.deg(math.atan(d[2], d[1])) + (mark == '<' and 180 or 0)
    return '\\tnarrow{' .. num(p[1]) .. '}{' .. num(p[2]) .. '}{' .. num(a) .. '}'
  end

  -- what a tensor says about its legs holds along the whole wire, through wire cells
  local function along(l, key, value) while l and not l[key] do
    l[key] = value; if not l.to then return end
    l.to[key] = value
    local n, nxt = l.to.node, nil
    if n.kind == 'wire' then for _, p in ipairs(n.pairs) do if p[1] == l.to then nxt = p[2] elseif p[2] == l.to then nxt = p[1] end end end
    l = nxt
  end end
  local SITE = { up = true, down = true }
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if n.look.classical and l.word == 'right' then along(l, 'double', true) end
    local c = SITE[l.word] and n.look.site or not SITE[l.word] and n.look.bond
    if c and l.word then along(l, 'color', 'tnstring' .. c) end
    if l.string then l.color = 'tnstring' .. ((l.string - 1) % 4 + 1) end
  end end
  local function kind_of(l, over)            -- which stroke draws this wire
    if l.double then return 'D' end
    return l.color and (st.solid and 'HS' or 'S') or over and 'H' or ''
  end

  -- regions and cuts
  local merged = {}
  table.sort(net.regions, function(a, b) return a.x1 < b.x1 or a.x1 == b.x1 and (a.x2 < b.x2 or a.x2 == b.x2 and a.v2 > b.v2) end)
  for _, r in ipairs(net.regions) do
    local m = merged[#merged]
    if m and m.x1 == r.x1 and m.x2 == r.x2 and m.v1 == r.v2 + 1 then m.v1 = r.v1; if r.note ~= '' then m.note = r.note end
    else merged[#merged + 1] = { x1 = r.x1, x2 = r.x2, v1 = r.v1, v2 = r.v2, note = r.note } end
  end
  for _, r in ipairs(merged) do
    local R, U = net.R, net.U
    local function h(v) return max(net.heights[v] or 0, .7 * size) / 2 + .28 end
    local x1, x2 = R[1].at(r.x1) - (net.widths[r.x1] or 0) / 2 - .28, R[1].at(r.x2) + (net.widths[r.x2] or 0) / 2 + .28
    local y1, y2 = R[U].at(r.v1) - h(r.v1), R[U].at(r.v2) + h(r.v2)
    if net.flat then put(BACK, '\\tnregion{' .. pt { x1, y1 } .. '--' .. pt { x2, y1 } .. '--' .. pt { x2, y2 } .. '--' .. pt { x1, y2 } .. '--cycle}')
    else
      local shift = function(x, y) local a = { 0, 0, 0 }; a[1] = r.x1; a[U] = r.v1; local s = net.proj(a); return s end
      local c = {}
      for _, q in ipairs { { r.x1, r.v1, -1, -1 }, { r.x2, r.v1, 1, -1 }, { r.x2, r.v2, 1, 1 }, { r.x1, r.v2, -1, 1 } } do
        local a = { 0, 0, 0 }; a[1], a[U] = q[1] + q[3] * .42, q[2] + q[4] * .36; c[#c + 1] = pt(net.proj(a))
      end
      put(BACK, '\\tnregion{' .. table.concat(c, '--') .. '--cycle}')
    end
    if r.note ~= '' then
      local up = r.note:sub(1, 1) == '^'
      put(FRONT, note({ (x1 + x2) / 2, up and y2 or y1 }, up and 'u' or 'd', S.unbrace(r.note:sub(2))))
    end
  end

  -- traces: a rounded loop, above the first of several rows and below the others
  local top, bottom = net.R[net.U].last, net.R[net.U].first
  local loops = {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.wrap == 1 and l.dir[1] > 0 and not net.map and net.flat then
      loops[#loops + 1] = l; l.loop = true; l.to.loop = true
      local v = floor((l.at and l.across == net.U and l.at or n.mid_site[net.U]) + .5)
      local s = (v == top and top > bottom) and 1 or -1
      local y = net.R[net.U].at(v) + s * ((net.heights[v] or size) / 2 + ((v == top or v == bottom) and .55 or .38))
      local xr = net.R[1].at(net.R[1].last) + (net.widths[net.R[1].last] or 0) / 2 + .75
      local xl = net.R[1].at(net.R[1].first) - (net.widths[net.R[1].first] or 0) / 2 - .75
      put(WIRE - .5, '\\tnwireR{' .. (l.color or 'tnink') .. '}{' .. pt(l.p) .. '--' .. pt { xr, l.p[2] } .. '--' .. pt { xr, y } .. '--' .. pt { xl, y } .. '--' .. pt { xl, l.to.p[2] } .. '--' .. pt(l.to.p) .. '}')
      net.looped = true
    end
  end end

  -- wires
  local done = {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local m = l.to
    if m and not done[l] and not l.loop then
      done[l], done[m] = true, true
      local plain = l.fan or m.fan or l.link or (st.solid and not l.string and not l.routed)
      local path
      if l.wrap and not net.map then                -- the far neighbour: two stubs
        for _, x in ipairs { l, m } do
          local e = { x.p[1] + x.d[1] * (size / 2 + st.leg), x.p[2] + x.d[2] * (size / 2 + st.leg) }
          put(key_wire(n, x.node, WIRE), wire('', pt(x.p) .. '--' .. pt(e)) .. '\\tnstub{' .. pt(e) .. '}{' .. num(math.deg(math.atan(x.d[2], x.d[1]))) .. '}')
        end
      else path = connect(l.p, l.d, m.p, m.d, plain) end
      local code = wire(kind_of(l, st.solid or net.looped and abs(l.d[2]) > .9 and top - bottom > 1), path, l.color)
      local text = l.label or m.label
      local mid = { (l.p[1] + m.p[1]) / 2, (l.p[2] + m.p[2]) / 2 }
      local a = l.arrow and { l.d, l.arrow } or m.arrow and { m.d, m.arrow }
      if a and path then code = code .. arrow(mid, unit(a[1] == l.d and { m.p[1] - l.p[1], m.p[2] - l.p[2] } or { l.p[1] - m.p[1], l.p[2] - m.p[2] }), a[2]) end
      put(key_wire(n, m.node, l.string and STRING or WIRE), code)
      if text then
        local side = abs(m.p[1] - l.p[1]) > abs(m.p[2] - l.p[2]) and 'u' or 'r'
        put(FRONT, note(mid, side, text, a and .06 or 0))
      end
    elseif not m and not l.hidden and not l.tie and not (n.dots) and l.e then
      local e = l.e
      if net.looped and abs(l.d[2]) > .9 and (l.d[2] < 0 or top > bottom) then e = { e[1], e[2] + l.d[2] * .35 } end
      put(key_wire(n, nil, l.string and STRING or WIRE), wire(kind_of(l, st.solid or net.looped and abs(l.d[2]) > .9), connect(l.p, l.d, e, { -l.d[1], -l.d[2] }, l.fan), l.color)
        .. arrow({ (l.p[1] + e[1]) / 2, (l.p[2] + e[2]) / 2 }, l.d, l.arrow))
      put(FRONT, note(e, side_of(l.fan and (abs(l.d[2]) > .5 and { 0, l.d[2] > 0 and 1 or -1 }) or l.d), l.label))
    end
  end end

  -- wire cells
  for _, n in ipairs(net.nodes) do if n.kind == 'wire' and not n.dots then
    for i, p in ipairs(n.pairs) do
      local a, b = p[1], p[2]
      local inward = function(l) return { -l.d[1], -l.d[2] } end
      if n.bend == 'left' or n.bend == 'right' then -- drawn below
      elseif n.perm then put(WIRE + .1, wire(a.color and 'HS' or 'H', connect(a.p, inward(a), b.p, inward(b)), a.color))
      elseif n.bend then put(WIRE, wire(kind_of(a), connect(a.p, inward(a), b.p, inward(b)), a.color))
      elseif n.crossing_wires and i == 2 then put(WIRE + .1, wire(a.color and 'HS' or 'H', pt { n.x, n.y + .32 } .. '--' .. pt { n.x, n.y - .32 }, a.color)) end
    end
  end end
  for _, n in ipairs(net.nodes) do if n.bend == 'left' or n.bend == 'right' then
    local a, b = n.legs[1].p, n.legs[2].p
    local s = n.bend == 'left' and -1 or 1
    local r = n.arc
    local x = a[1] + s * r
    local k = r * .5523
    local c = n.legs[1].color
    put(WIRE, wire(c and 'S' or '', pt(a) .. '..controls' .. pt { a[1] + s * k, a[2] } .. 'and' .. pt { x, a[2] - r + k } .. '..' .. pt { x, a[2] - r }
      .. '--' .. pt { x, b[2] + r } .. '..controls' .. pt { x, b[2] + r - k } .. 'and' .. pt { b[1] + s * k, b[2] } .. '..' .. pt(b), c))
    n.x, n.w = x, n.lw
  end end

  -- tensors
  for _, n in ipairs(net.nodes) do
    if n.dots then
      put(NODE, '\\tnlabel{' .. num(n.x) .. '}{' .. num(n.y - (n.text == '\\vdots' and .45 or .25)) .. '}{tnink}{' .. n.text .. '}')
    elseif n.kind == 'tensor' then
      local tint = n.look.tint
      if n.string then tint = 'string' .. ((n.string - 1) % 4 + 1) end
      if n.bend then tint = tint or 'sand' end
      local code = '\\tnshapeat{' .. n.shape .. '}{' .. num(n.x) .. '}{' .. num(n.y) .. '}{' .. num(n.w) .. '}{' .. num(n.h) .. '}{' .. (tint or 'white') .. '}{' .. num(n.angle or 0) .. '}'
      if n.class == 'label' then
        code = code .. '\\tnlabel{' .. num(n.x) .. '}{' .. num(n.y - n.rise) .. '}{' .. (n.shape == 'plain' and 'tnink' or 'tnlabel') .. '}{' .. n.text .. '}'
      elseif n.look.note then code = code .. note({ n.x, n.y + n.h / 2 }, 'u', n.look.note) end
      put(key_node(n), code)
    end
  end

  -- the name of a string stands at its beginning, or outside a closed one
  for k, s in ipairs(net.strings) do
    local first = s.path[1]
    local color = 'tnstring' .. ((k - 1) % 4 + 1)
    local text = '\\color{' .. color .. '}' .. s.text
    M['S' .. text] = M['S' .. s.text]
    if first and first.enter and first.enter.outer == 'start' and first.enter.e then put(FRONT, note(first.enter.e, side_of(first.enter.d), text))
    elseif #s.path > 1 then
      local a, b = s.path[1].leave, s.path[2].enter
      if a and b and a.p and b.p then
        local mid = { (a.p[1] + b.p[1]) / 2, (a.p[2] + b.p[2]) / 2 }
        local d = unit { a.d[1] + b.d[1], a.d[2] + b.d[2] }
        if d[1] == 0 and d[2] == 0 then d = { -a.d[2], a.d[1] } end
        local q = .2 * sqrt((a.p[1] - b.p[1]) ^ 2 + (a.p[2] - b.p[2]) ^ 2)
        put(FRONT, note({ mid[1] + d[1] * q, mid[2] + d[2] * q }, side_of(d), text))
      end
    end
  end
  for _, c in ipairs(S.list(net.opt.cut or '')) do
    local kv = S.split(c, ':', 2)
    local t = S.value(kv[1], {})
    local x = net.R[1].at(t)
    local i = floor(t)
    if net.widths[i] and net.widths[i + 1] then x = (net.R[1].at(i) + net.widths[i] / 2 + net.R[1].at(i + 1) - net.widths[i + 1] / 2) / 2 end
    local y1, y2 = net.R[net.U].at(bottom) - size / 2 - st.leg, net.R[net.U].at(top) + size / 2 + st.leg
    put(FRONT, '\\tncut{' .. pt { x, y2 } .. '--' .. pt { x, y1 } .. '}' .. note({ x, y1 }, 'd', S.trim(kv[2] or '')))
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
  for _, l in ipairs(layers) do if l[3] ~= '' then out[#out + 1] = l[3] end end
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.corner) .. '}{' .. num(st.dot) .. '}' .. table.concat(out, '%\n') .. '\\end{tnpicture}'
end

return V
