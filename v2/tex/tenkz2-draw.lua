-- tenkz2, drawing: a network with its layout becomes a list of strokes, which are commands
-- of tenkz2.sty.  Nothing is decided here about places of tensors.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local G = require_tenkz 'geometry'
local L = require_tenkz 'layout'
local D = {}
local EPS = 1e-6
local max, min, abs, sqrt, floor = math.max, math.min, math.abs, math.sqrt, math.floor
local num, pt, unit = G.num, G.pt, G.unit
local function integer(x) return abs(x - floor(x + .5)) < EPS end

local function chain(...)                          -- styles from the general to the particular
  local out = {}
  for i = 1, select('#', ...) do local x = select(i, ...); if x and x ~= '' then out[#out + 1] = x end end
  return table.concat(out, ',')
end

function D.draw(w, net, M)
  local colour
  L.layout(w, net, M)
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

  -- a colour, or a number that chooses one:  tint=mod(x-y,3)
  local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
  function colour(t)
    if not t or not t:find('^[%d(]') and not t:find('%(') then return t end
    return COLOURS[floor(S.value(t, {})) % #COLOURS + 1]
  end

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
    if n.look.passes then for _, m in ipairs(n.legs) do if m.word == 'right' then nxt = m end end end
    l = nxt
  end end
  local function string_color(k) return net.strings[k].look.tint end
  local function string_style(k) return chain(string_color(k), st.sty.string, net.strings[k].sty.string, net.strings[k].sty.bond) end
  local UPRIGHT = { up = true, down = true, inner = true }
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.word and not l.string then
    local class = UPRIGHT[l.word] and 'site' or 'bond'
    if n.string then class = nil end
    local s = chain(class and st.sty[class], n.sty.wire, class and n.sty[class], n.sty[l.word], l.sty)
    if s ~= '' then along(l, 'line', s) end
  end end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.string then l.line = string_style(l.string) end end end
  local function wire(over, path, style, extra)
    path = G.path_of(path)
    if not path then return '' end
    return '\\tnwire' .. (over and 'over' or '') .. '[' .. chain(st.sty.wire, style, extra) .. ']{' .. path .. '}'
  end
  local function arrow(p, d, mark, style) if not mark then return '' end
    if mark == '/' then return '\\tnslash[' .. (style or '') .. ']{' .. num(p[1]) .. '}{' .. num(p[2]) .. '}' end
    local a = math.deg(math.atan(d[2], d[1])) + (mark == '<' and 180 or 0)
    return '\\tnarrow[' .. (style or '') .. ']{' .. num(p[1]) .. '}{' .. num(p[2]) .. '}{' .. num(a) .. '}'
  end

  -- how far a text must move outward from p until it meets no tensor and no wire
  local straight                                    -- the wires and the open legs
  local function clear(p, side, body)
    if not straight then
      straight = {}
      for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
        local e = not l.routed and not l.hidden and (l.to and l.to.p or not l.to and l.e)
        if e then straight[#straight + 1] = { l.p, e } end
      end end
    end
    local m = M['S' .. body] or { w = .5, h = .5, d = 0 }
    local d = ({ u = { 0, 1 }, d = { 0, -1 }, l = { -1, 0 }, r = { 1, 0 } })[side] or side
    local w, h = m.w / 2 + .08, (m.h + m.d) / 2 + .08
    if d == 'c' then return 0 end
    for step = 0, 400 do
      local off = step * .1
      local x, y = p[1] + d[1] * (w + .1 + off), p[2] + d[2] * (h + .1 + off)
      local free = true
      for _, n in ipairs(net.nodes) do free = free and not (abs(x - n.x) < w + n.w / 2 and abs(y - n.y) < h + n.h / 2) end
      for _, c in ipairs(straight) do free = free and not G.segment_meets(c[1], c[2], x - w, y - h, x + w, y + h) end
      if free then return off end
    end
    return 0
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
      loops = G.outlines(function(x, y) local q = { n.lo[1], n.lo[2], n.lo[3] }; q[1], q[U] = x, y; return N.covers(n, q) end, { lo = lo, hi = hi }, ex, ey, pad)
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
  local function face(q)                            -- a polygon; two points give a half disc on the right, or
                                                    -- toward the corners that were left out
    if #q > 2 then local c = {}; for i, p in ipairs(q) do c[i] = pt(p) end; return table.concat(c, '--') .. '--cycle' end
    local u = unit { q[2][1] - q[1][1], q[2][2] - q[1][2] }
    return G.path_of(G.connect(q[1], { u[2], -u[1] }, q[2], { u[2], -u[1] })) .. '--cycle'
  end
  for _, n in ipairs(net.marks) do
    local kind, tint = n.look.mark, colour(n.look.tint)
    local style = chain(st.sty.mark, tint and (kind == 'region' and 'fill=' .. tint .. '!' .. num(min(st.tint, 25)) .. '!paper,draw=' .. tint .. '!60!paper' or 'color=' .. tint), n.sty.tensor)
    if n.look.label == 'none' then n.text = '' end
    local lstyle = chain(tint and 'text=' .. tint, n.sty.label)
    local where = n.look.label
    if kind == 'text' then
      local p = net.proj { (n.lo[1] + n.hi[1]) / 2, (n.lo[2] + n.hi[2]) / 2, (n.lo[3] + n.hi[3]) / 2 }
      put(FRONT, text(p, SIDE[where or 'inside'], n.text, { kind = 'T', style = chain('text=label', n.sty.tensor, lstyle) }))
    elseif kind == 'path' then                      -- a wire that ends at no tensor
      local c, q = {}, {}
      for i, p in ipairs(n.corners) do q[i] = net.proj(p); c[i] = pt(q[i]) end
      put(WIRE, wire(false, table.concat(c, '--'), n.sty.tensor))
      local a, b = q[floor(#q / 2)], q[floor(#q / 2) + 1]
      local d = unit { b[1] - a[1], b[2] - a[2] }
      put(FRONT, text({ (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }, abs(d[2]) < .05 and 'u' or abs(d[1]) < .05 and 'r' or { -abs(d[2]), abs(d[1]) }, n.text, { style = n.sty.label }))
    elseif kind == 'face' then
      local q, x, y = {}, 0, 0
      for i, p in ipairs(n.corners) do q[i] = net.proj(p); x, y = x + q[i][1] / #n.corners, y + q[i][2] / #n.corners end
      if #q == 2 and n.bulge then
        local a = net.proj(n.aim)
        if (q[2][1] - q[1][1]) * (a[2] - q[1][2]) - (q[2][2] - q[1][2]) * (a[1] - q[1][1]) > 0 then q[1], q[2] = q[2], q[1] end
      end
      if #q == 2 then local u = { q[2][1] - q[1][1], q[2][2] - q[1][2] }; x, y = x + .21 * u[2], y - .21 * u[1] end
      put(BACK, '\\tnface[' .. chain(st.sty.mark, 'fill=' .. (tint or 'gray') .. '!' .. num(min(100, 2 * st.tint)) .. '!paper', n.sty.tensor) .. ']{' .. face(q) .. '}')
      put(FRONT, text({ x, y }, SIDE[where or 'inside'], n.text, { style = n.sty.label }))
    elseif kind == 'region' then
      local path, b = contour(n, tonumber(n.look.pad) or min(.28, .46 * st.gap))
      local cx, cy = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
      if n.look.shape == 'ellipse' then path = pt { cx, cy } .. ' ellipse[x radius=' .. num((b[3] - b[1]) * .62) .. ',y radius=' .. num((b[4] - b[2]) * .62) .. ']' end
      put(BACK - (b[3] - b[1]) * (b[4] - b[2]), '\\tnregion[' .. style .. ']{' .. path .. '}')
      local at = { above = { cx, b[4] }, below = { cx, b[2] }, left = { b[1], cy }, right = { b[3], cy }, inside = { cx, cy },
        upright = { b[3], b[4] }, upleft = { b[1], b[4] }, downright = { b[3], b[2] }, downleft = { b[1], b[2] } }
      where = where or 'below'
      if n.text ~= '' then put(FRONT, text(at[where], SIDE[where], n.text, { style = chain('tnhalo', lstyle), off = clear(at[where], SIDE[where], n.text) })) end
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
    c = G.leave(c, l.node, st.corner)
    return m and G.reversed(G.leave(G.reversed(c), m.node, st.corner)) or c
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
      else
        local d, e = l.d, m.d
        local bend = l.bend or m.bend and -m.bend
        if bend and bend ~= 0 then                  -- both ends turn away from the straight line
          local r, u = math.rad(bend), unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
          local c, s = math.cos(r), math.sin(r)
          d, e, plain = { c * u[1] - s * u[2], s * u[1] + c * u[2] }, { -c * u[1] - s * u[2], s * u[1] - c * u[2] }, false
        end
        if n == m.node then plain = false; e = { e[1], e[2], loop = true } end
        path = clip(G.connect(l.p, d, m.p, e, plain), l, m)
      end
      local code = wire(st.solid or (net.looped and abs(l.d[2]) > .9 and top - bottom > 1), path, style, extra)
      local label, mark = l.label or m.label, l.arrow or m.arrow
      if label or mark then                         -- at the middle of the visible part
        local mid, d = { (l.p[1] + m.p[1]) / 2, (l.p[2] + m.p[2]) / 2 }, unit { m.p[1] - l.p[1], m.p[2] - l.p[2] }
        if type(path) == 'table' then mid, d = G.curve_at(path, .5), G.tangent(path) end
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
      local path = clip(G.connect(l.p, l.d, e, { -l.d[1], -l.d[2] }, l.fan or l.port == 'wire'), l)
      put(key_wire(n, nil, l.string and STRING or WIRE), wire(st.solid or net.looped and abs(l.d[2]) > .9, path, style)
        .. (path and arrow(G.curve_at(path, .5), G.tangent(path), l.arrow, style) or ''))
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
      elseif n.perm then put(WIRE + .1, wire(true, G.connect(a.p, inward(a), b.p, inward(b)), a.line))
      elseif n.bend then put(WIRE, wire(false, G.connect(a.p, inward(a), b.p, inward(b)), a.line))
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
      local tint = colour(n.look.tint) or n.bend and 'orange' or 'gray'
      local fill = tint == 'none' and 'fill=none' or 'fill=' .. tint .. '!' .. num(st.tint) .. '!paper'
      -- a dot is black, or has the full colour that was asked for
      if n.class == 'dot' and not n.string then fill = n.tinted and tint ~= 'none' and 'fill=' .. tint .. ',draw=' .. tint or '' end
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
        put(FRONT, text({ n.x, b[4] }, 'u', n.look.note, { off = clear({ n.x, b[4] }, 'u', n.look.note) }))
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
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.corner) .. '}{' .. num(net.axis) .. '}{' .. (net.opt.theme and D.palette(w, net.opt.theme) or '') .. '}' .. table.concat(out, '%\n') .. '\\end{tnpicture}'
end

-- the colours of a theme, as TeX code
function D.palette(w, name)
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

return D
