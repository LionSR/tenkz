-- tenkz2, tensor networks: strings of operators across the legs of a network, and the
-- reading of conjugate layers.  The types are declared in tenkz2-tn.tex.
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local N = require_tenkz 'net'
local EPS = 1e-6
local centre, new_leg, neg, join = N.centre, N.leg, N.neg, N.join
W.word('flow', 'loop')

-- ---------------------------------------------------------------- strings
-- A string is a wire with a tensor on every leg it crosses.  The tensors sit between the
-- lattice sites, so the ordinary rule contracts them with the leg.
local function find_node(net, s)
  if N.named(net, s) then return N.named(net, s) end
  local p = S.point(s)
  local q = { p[1], 0, 0 }
  if #p == 3 then q[2], q[3] = p[2], p[3] else q[net.V] = p[2] end
  for _, n in ipairs(net.nodes) do
    local ok = n.type
    for a = 1, 3 do ok = ok and n.lo[a] - EPS <= q[a] and q[a] <= n.hi[a] + EPS end
    if ok then return n end
  end
  return nil, q
end
local function planar(net, v) return v[1], v[net.V] end

local function cross_legs(net)
  local crossed = {}                       -- leg -> number of strings, seen from that leg
  for k, s in ipairs(net.strings) do
    s.path = {}
    local function cross(l)
      crossed[l] = (crossed[l] or 0) + 1
      s.path[#s.path + 1] = { leg = l, count = crossed[l] }
    end
    if s.around then
      s.cyclic = true
      local lo, hi
      if s.box then lo, hi = s.box.lo, s.box.hi
      else
        local ends = {}
        for part in (s.around:gsub('%.%.', '\0')):gmatch('%Z+') do
          ends[#ends + 1] = find_node(net, S.trim(part)) or S.fail('there is no tensor at  %s', part)
        end
        local A, B = ends[1], ends[2] or ends[1]
        lo, hi = {}, {}
        for a = 1, 3 do lo[a] = math.min(A.lo[a], B.lo[a]); hi[a] = math.max(A.hi[a], B.hi[a]) end
      end
      local function inside(n) for a = 1, 3 do if n.lo[a] < lo[a] - EPS or n.hi[a] > hi[a] + EPS then return false end end; return true end
      local list = {}
      for _, n in ipairs(net.nodes) do
        if inside(n) then for _, l in ipairs(n.legs) do
          local x, y = planar(net, l.dir)
          if (math.abs(x) > EPS or math.abs(y) > EPS) and not (l.to and inside(l.to.node)) then
            local c = centre(l); if l.at then c[l.across] = l.at end
            local px, py = planar(net, c)
            local dx = px + .5 * x - (lo[1] + hi[1]) / 2
            local dy = py + .5 * y - (lo[net.V] + hi[net.V]) / 2
            list[#list + 1] = { l, (224.9 - math.deg(math.atan(dy, dx))) % 360 }
          end
        end end
      end
      table.sort(list, function(a, b) return a[2] < b[2] end)
      for _, x in ipairs(list) do cross(x[1]) end
    else
      for _, item in ipairs(s.along) do
        local site, word = item:match('^(.-)%.(%a+)$')
        if item == 'cycle' then s.cyclic = true
        elseif site and not tonumber(word) then
          local n = find_node(net, S.trim(site)) or S.fail('there is no tensor at  %s', site)
          local hit = 0
          if net.V == 2 then                       -- seen from above, up on paper is back
            local has = false
            for _, l in ipairs(n.legs) do has = has or l.word == word end
            if not has then word = ({ up = 'back', down = 'front' })[word] or word end
          end
          for _, l in ipairs(n.legs) do if l.word == word or l.port == word then cross(l); hit = hit + 1 end end
          if hit == 0 then S.fail('the tensor at  %s  has no leg  %s', site, word) end
        else
          local n, p = find_node(net, item)
          s.path[#s.path + 1] = n and { node = n } or { point = p }
        end
      end
    end
  end
  -- all crossings of one wire share it evenly
  net.crossings = 0
  for k, s in ipairs(net.strings) do
    for _, c in ipairs(s.path) do
      if c.leg then
        local l = c.leg
        local n = crossed[l] + (l.to and crossed[l.to] or 0)
        net.crossings = math.max(net.crossings, n)
        local a, b = centre(l), nil
        if l.at then a[l.across] = l.at end
        if l.to and not l.wrap then b = centre(l.to); if l.to.at then b[l.to.across] = l.to.at end
        else b = { a[1] + l.dir[1], a[2] + l.dir[2], a[3] + l.dir[3] } end
        c.t, c.total = c.count, n
        local f = c.count / (n + 1)
        c.p = { a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2]), a[3] + f * (b[3] - a[3]) }
        c.v = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
      else c.p = c.point or { (c.node.lo[1] + c.node.hi[1]) / 2, (c.node.lo[2] + c.node.hi[2]) / 2, (c.node.lo[3] + c.node.hi[3]) / 2 } end
    end
  end
  for k, s in ipairs(net.strings) do
    local m, prev = #s.path, nil
    local V = net.V
    for i, c in ipairs(s.path) do
      local before = s.path[i > 1 and i - 1 or (s.cyclic and m or 1)]
      local after = s.path[i < m and i + 1 or (s.cyclic and 1 or m)]
      local dx, dy = after.p[1] - before.p[1], after.p[V] - before.p[V]
      if c.leg then
        local vx, vy = c.v[1], c.v[V]
        local len = math.sqrt(vx * vx + vy * vy)
        local sign = (-vy * dx + vx * dy >= 0) and 1 or -1       -- along the left normal of the leg?
        local tau = { 0, 0, 0 }; tau[1] = -vy / len * sign; tau[V] = vx / len * sign
        local n = { kind = 'tensor', label = s.label, text = s.text, string = k, look = s.look, sty = s.sty, lo = c.p, hi = c.p, legs = {},
          crossing = { leg = c.leg, far = not c.leg.wrap and c.leg.to, t = c.count / (c.total + 1) }, asked = {} }
        local function leg(port, dir, word) local l = new_leg(n, port, 1, dir, c.p); l.word = word; n.legs[#n.legs + 1] = l; return l end
        leg(sign > 0 and 'down' or 'up', c.v, c.leg.word); leg(sign > 0 and 'up' or 'down', neg(c.v), 'inner')
        c.enter, c.leave = leg('left', neg(tau), 'start'), leg('right', tau, 'end')
        c.enter.string, c.leave.string = k, k
        net.nodes[#net.nodes + 1] = n
      elseif c.node then
        local l = new_leg(c.node, 'string', 1, { 0, 0, 0 }, c.p); l.string = k; l.outer = true
        c.node.legs[#c.node.legs + 1] = l; c.enter, c.leave = l, l
      end
    end
    -- the wire between consecutive crossings
    local pts = {}
    for _, c in ipairs(s.path) do pts[#pts + 1] = c end
    for i = 1, #pts - (s.cyclic and 0 or 1) do
      local a, b = pts[i], pts[i % #pts + 1]
      if a.point then b.enter.outer = 'start'; b.enter.end_at = a.point
      elseif b.point then a.leave.outer = 'end'; a.leave.end_at = b.point
      else join(a.leave, b.enter); a.leave.routed = true; b.enter.routed = true end
    end
    if not s.cyclic then
      local a, b = pts[1], pts[#pts]
      if a.enter and a.leg and not a.enter.to then a.enter.outer = 'start' end
      if b.leave and b.leg and not b.leave.to then b.leave.outer = 'end' end
    end
  end
end

-- O \along (1,1).up, (2,1).up   and   O \around (1,1)..(2,1)
S.clause('along', function(line, arg) line.along = S.list(arg) end)
S.clause('around', function(line, arg) line.around = arg end)
local COLOURS = { 'red', 'blue', 'green', 'violet', 'orange' }
N.hook('cross', function(net, w)
  for _, s in ipairs(net.lines) do if s.along or s.around then
    s.label = S.label(s.text); s.look, s.sty, s.asked = {}, {}, {}
    W.apply(w, s, (w.names[net.scope] or {})[S.key(s.label)] or {}); W.apply(w, s, s.mods)
    net.strings[#net.strings + 1] = s
  end end
  for _, n in ipairs(net.nodes) do if n.look.loop then     -- loop=O  is a string around one tensor
    net.strings[#net.strings + 1] = { text = n.look.loop, label = S.label(n.look.loop), look = {}, sty = {}, around = '', box = n }
  end end
  if #net.strings == 0 then return end
  for k, s in ipairs(net.strings) do s.look.tint = s.look.tint or COLOURS[(k - 1) % #COLOURS + 1] end
  N.contract(net); cross_legs(net)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.to and not l.routed and not l.link then l.to = nil end end end
end)

-- ---------------------------------------------------------------- flow
-- `up' is an output and `down' an input; for a conjugate tensor it is the other way round.
-- An operator between a ket and a bra is read so that outputs meet inputs, whichever of the
-- two is drawn on top, and a matrix in a cup likewise.  Only port names change, not legs.
local OUT = { up = 1, right = 1, down = -1, left = -1 }
local TURN = { up = 'down', down = 'up', left = 'right', right = 'left' }
local function flow(net)
  local free, fixed = {}, {}
  local through = {}
  for _, n in ipairs(net.nodes) do
    for _, p in ipairs(n.pairs or {}) do through[p[1]] = p[2]; through[p[2]] = p[1] end
    if n.kind == 'tensor' then
      if n.bend then free[#free + 1] = n; n.axis = { left = true, right = true }
      elseif n.type and n.look.flow then free[#free + 1] = n; n.axis = { up = true, down = true }
      else fixed[n] = true end
      n.bar = n.text:match('^\\bar%A') or n.text:match('^\\overline%A')
    end
  end
  local function partner(l)
    local steps = 0
    while l.to and steps < 1000 do
      l = l.to; steps = steps + 1
      if l.node.kind == 'tensor' then return l end
      l = through[l]; if not l then return end
    end
  end
  local again = true
  while again do
    again = false
    for i = #free, 1, -1 do
      local n, score = free[i], 0
      for _, l in ipairs(n.legs) do if n.axis[l.port] then
        local m = partner(l)
        if m and fixed[m.node] and OUT[m.port] then
          score = score - OUT[l.port] * (n.bar and -1 or 1) * OUT[m.port] * (m.node.bar and -1 or 1)
        end
      end end
      if score ~= 0 then
        if score < 0 then for _, l in ipairs(n.legs) do if n.axis[l.port] then l.port = TURN[l.port] end end end
        fixed[n] = true; table.remove(free, i); again = true
      end
    end
  end
end

N.hook('done', flow)
