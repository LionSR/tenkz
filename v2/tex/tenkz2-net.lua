-- tenkz2, the network: cells become tensors with typed legs, legs that meet contract.
--
-- A picture lives in the lattice Z^3 with axes x (right), y (back), z (up).  A tensor
-- occupies a box of sites.  A leg is a direction vector that starts on a face of the box.
-- Two legs contract when one reaches the other along opposite directions; the nearest
-- pair wins.  Nothing else is needed for chains, planes and stacks of planes.
local S = require_tenkz 'syntax'
local N = {}
local EPS = 1e-6

local DIR = {
  left = { -1, 0, 0 }, right = { 1, 0, 0 }, back = { 0, 1, 0 }, front = { 0, -1, 0 }, up = { 0, 0, 1 }, down = { 0, 0, -1 },
}
local DIAGONAL = { upleft = { -1, 1 }, upright = { 1, 1 }, downleft = { -1, -1 }, downright = { 1, -1 } }
N.DIR = DIR

-- ---------------------------------------------------------------- declarations
-- A world holds everything a document declares; layouts may have names of their own.
function N.world()
  return { types = {}, names = { [''] = {} }, shapes = {}, layouts = {}, themes = {}, colours = {}, variables = {}, options = {} }
end

-- legs:  left|up, right|down, up*2, up!, out>  -- alternatives (poses) and multiplicity
local function read_port(s)
  local p = { alt = {}, count = '*' }
  s = S.trim(s)
  local body, mark = s:match('^(.-)%s*([<>])$')
  if body then s, p.arrow = body, mark end
  local a, n = s:match('^(.-)%s*%*%s*(%d+)$')
  if a then s, p.count = a, tonumber(n) end
  if s:sub(-1) == '!' then s, p.count = S.trim(s:sub(1, -2)), 1 end
  for _, d in ipairs(S.split(s, '|')) do p.alt[#p.alt + 1] = S.trim(d) end
  p.name = p.alt[1]
  return p
end
function N.declare_type(w, name, legs, look)
  local t = { name = name, ports = {}, poses = 1, look = S.options(look) }
  for _, s in ipairs(S.list(legs)) do
    local p = read_port(s); t.ports[#t.ports + 1] = p; t.poses = math.max(t.poses, #p.alt)
  end
  w.types[name] = t
end
function N.declare_names(w, scope, names, options)
  w.names[scope] = w.names[scope] or {}
  for _, x in ipairs(S.list(names)) do w.names[scope][S.key(S.label(x))] = S.options(options) end
end

-- ---------------------------------------------------------------- options
-- One reading of options for tensors, wires, strings and remarks, at every level:
--   a type, a shape or a colour of the theme           mpo, round, red
--   a word of the list below, or a direction, with a value    wide=2, right=i
--   a part with a style                                bond[red], label[scale=.8]=below
--   everything else is an option of TikZ               dashed, opacity=.5
local PART = { tensor = true, label = true, note = true, wire = true, bond = true, site = true, string = true, mark = true }
local LOOK = { tint = true, shape = true, label = true, note = true, name = true, pose = true, size = true, rotate = true, auto = true, fan = true,
  lying = true, mark = true, pad = true, extend = true, arrow = true, classical = true, reach = true, flow = true }
local NUMBER = { wide = true, tall = true, link = true }
local function chain(a, b) return a and a ~= '' and (b and b ~= '' and a .. ',' .. b or a) or b end
N.chain = chain
local function apply(w, n, list, own)
  for _, o in ipairs(list) do
    local k, v = o.key, o.value
    local word = k:match('^(%a+)')
    local way = DIR[word] or DIAGONAL[word] or k:sub(1, 1) == '('
    if o.style then n.sty[k] = chain(n.sty[k], o.style) end
    if way and (own or not o.style) then n.asked[#n.asked + 1] = { dir = k, value = v }
    elseif way then -- the style of a leg the tensor may have
    elseif NUMBER[k] then n[k] = tonumber(v or 1) or S.fail('%s=%s is not a number', k, v)
    elseif k == 'mid' then n.tall = 2; n.centred = true
    elseif k == 'trace' then n.trace = true
    elseif k == 'loop' then n.loop = v
    elseif LOOK[k] then if v or not o.style then n.look[k] = v or true end
    elseif PART[k] then if v then n.sty[k] = chain(n.sty[k], v) end
    elseif not v and w.types[k] then -- read before
    elseif not v and w.shapes[k] then n.look.shape = k
    elseif not v and (w.colours[k] or k:find('!')) then n.look.tint = k
    else n.sty.tensor = chain(n.sty.tensor, k .. (v and '={' .. v .. '}' or '')) end
  end
end

-- ---------------------------------------------------------------- themes
-- numbers and texts, styles of parts, and options of types
function N.theme(w, name, into)
  into = into or { sty = {}, of = {} }
  for _, o in ipairs(w.themes[name] or S.fail('the theme  %s  is not declared', name)) do
    if o.key == 'theme' then N.theme(w, o.value, into) else N.setting(w, into, o) end
  end
  return into
end
function N.setting(w, st, o)
  if o.style and w.types[o.key] then
    local list = {}
    for _, x in ipairs(st.of[o.key] or {}) do list[#list + 1] = x end
    for _, x in ipairs(S.options(o.style)) do list[#list + 1] = x end
    st.of[o.key] = list
  elseif o.style then st.sty[o.key] = chain(st.sty[o.key], o.style)
  else st[o.key] = tonumber(o.value or '') or o.value or true end
end

-- ---------------------------------------------------------------- wire cells
-- A wire cell is a pairing of its own legs; it has no meaning besides.  `rows' is the
-- direction of the rows of the picture, so the same signs serve side and top views.
local WIRE = {
  ['-']     = { { 'left', 'right' } },
  ['|']     = { { 'above', 'below' } },
  ['+']     = { { 'left', 'right' }, { 'above', 'below' } },
  ['\\ulcorner'] = { { 'right', 'below' }, corner = true }, ['\\urcorner'] = { { 'left', 'below' }, corner = true },
  ['\\llcorner'] = { { 'right', 'above' }, corner = true }, ['\\lrcorner'] = { { 'left', 'above' }, corner = true },
  ['\\cap'] = { { 'below', 'below' }, wide = 2 },
  ['\\cup'] = { { 'above', 'above' }, wide = 2 },
  ['\\cdots'] = { { 'left', 'right' }, dots = true }, ['\\dots'] = { { 'left', 'right' }, dots = true },
  ['\\vdots'] = { { 'above', 'below' }, dots = true },
}

-- ---------------------------------------------------------------- geometry of legs
local function neg(v) return { -v[1], -v[2], -v[3] } end
local function norm(v) return math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) end
local function dirkey(v)
  local n = norm(v)
  return string.format('%.4f %.4f %.4f', v[1] / n + 0.0, v[2] / n + 0.0, v[3] / n + 0.0):gsub('%-0%.0000', '0.0000')
end
local function axis(v)            -- the only nonzero axis, if there is one
  local a
  for k = 1, 3 do if math.abs(v[k]) > EPS then if a then return nil end; a = k end end
  return a
end
local function centre(l) return { (l.lo[1] + l.hi[1]) / 2, (l.lo[2] + l.hi[2]) / 2, (l.lo[3] + l.hi[3]) / 2 } end
N.centre = centre

local function new_leg(node, port, index, dir, lo, hi)
  return { node = node, port = port, index = index, dir = dir, lo = lo, hi = hi or lo, reach = 1 }
end

-- the legs of one port: `count' legs spread over the lines of the face
local function face(node, port, dir, count, ends)
  local out, a = {}, axis(dir)
  if not a then return { new_leg(node, port, 1, dir, node.mid_site) } end
  local across = a == 1 and node.V or 1          -- rows for sides, columns otherwise
  local first, last = node.lo[across], node.hi[across]
  local n = math.floor(last - first + 1.5)
  if node.centred and across == node.V then count = count == '*' and 1 or count end
  local k = count == '*' and (ends and 2 or n) or count
  for i = 1, k do
    local lo, hi = { node.lo[1], node.lo[2], node.lo[3] }, { node.hi[1], node.hi[2], node.hi[3] }
    lo[a] = dir[a] > 0 and node.hi[a] or node.lo[a]; hi[a] = lo[a]
    local u, v
    if ends then u = i == 1 and 0 or n - 1; v = u
    else u = math.floor((i - 1) * n / k + EPS); v = math.ceil(i * n / k - EPS) - 1 end
    local l = new_leg(node, port, i, dir, lo, hi)
    if n > 1 or k > 1 then
      local t = ends and u or (i - .5) * n / k - .5             -- where it is drawn
      if across == node.V then lo[across], hi[across] = last - v, last - u; l.at = last - t   -- top to bottom
      else lo[across], hi[across] = first + u, first + v; l.at = first + t end
      l.across = across
    end
    out[#out + 1] = l
  end
  return out
end

-- t with foot(M) = foot(L) + t dir(L), if the two legs face each other
local function meets(L, M)
  local t
  if L.node == M.node then return end
  for a = 1, 3 do
    if math.abs(L.dir[a]) > EPS then
      local s = (M.lo[a] - L.lo[a]) / L.dir[a]
      if t and math.abs(s - t) > EPS then return end
      t = s
    else
      local p, q, r, s = L.lo[a], L.hi[a], M.lo[a], M.hi[a]
      if not ((p <= r + EPS and s <= q + EPS) or (r <= p + EPS and q <= s + EPS)) then return end
    end
  end
  if t > EPS then return t end
end

-- ---------------------------------------------------------------- reading cells
local function site_box(node, cell, V)
  local w, h = node.wide, node.tall
  if cell.site then
    local p = cell.site
    local q = { p[1], 0, 0 }
    if #p == 3 then q[2], q[3] = p[2], p[3] else q[V] = p[2] end
    node.lo = q; node.hi = { q[1], q[2], q[3] }
    node.hi[1] = q[1] + (w - 1); node.hi[V] = q[V] + (h - 1)
    if cell.boxes then                     -- the least box around all boxes; .boxes has the parts
      node.boxes = {}
      for i, b in ipairs(cell.boxes) do
        local lo, hi = { b[1][1], 0, 0 }, { b[2][1], 0, 0 }
        if #b[1] == 3 then lo[2], lo[3], hi[2], hi[3] = b[1][2], b[1][3], b[2][2], b[2][3] else lo[V], hi[V] = b[1][2], b[2][2] end
        node.boxes[i] = { lo = lo, hi = hi }
        if i == 1 then node.lo, node.hi = { lo[1], lo[2], lo[3] }, { hi[1], hi[2], hi[3] }
        else for a = 1, 3 do node.lo[a] = math.min(node.lo[a], lo[a]); node.hi[a] = math.max(node.hi[a], hi[a]) end end
      end
    end
  else
    node.lo, node.hi = { cell.col, 0, 0 }, { cell.col + w - 1, 0, 0 }
    node.lo[V], node.hi[V] = -(cell.row + h - 1), -cell.row
    node.matrix = true
  end
end

local function cup(text)           -- ( without ) opens, ) without ( closes
  local t = S.split(text, '(')
  local opens, closes = text:sub(1, 1) == '(', text:sub(-1) == ')'
  if opens and not text:find(')', 1, true) then return 'left', S.trim(text:sub(2)) end
  if closes and #t == 1 then return 'right', S.trim(text:sub(1, -2)) end
end

-- the type of a cell and the options of its name
local function kind_of(w, net, cell)
  local text = cell.text
  local names = w.names[net.scope] or {}
  local own = names[S.key(S.label(text))] or names[S.key(S.label(S.nucleus(text)))] or {}
  local kind = net.type or 'matrix'
  if text:sub(1, 1) == '|' or text:match('^\\langle') then own = w.names[''][S.key({ 'end' })] or own; kind = 'end'
  elseif text:match('^\\text%s*{') then kind = 'text' end
  for _, list in ipairs { own, cell.mods } do
    for _, o in ipairs(list) do if not o.value and not o.style and w.types[o.key] then kind = o.key end end
  end
  return kind, own
end

-- ( and ) reach down to the next row in which the cell beside them can have a leg to them
local function span(w, net, grid, row, col, side)
  local toward, beside = side == 'left' and 'left' or 'right', col + (side == 'left' and 1 or -1)
  for k = row + 1, #grid do
    if grid[k][col] and grid[k][col].text ~= '' then break end
    local cell = grid[k][beside]
    if cell and cell.text ~= '' then
      local found
      if WIRE[cell.text] then for _, p in ipairs(WIRE[cell.text]) do found = found or p[1] == toward or p[2] == toward end
      elseif cup(cell.text) then found = cup(cell.text) ~= side
      else
        local t = w.types[kind_of(w, net, cell)]
        for _, p in ipairs(t and t.ports or {}) do for _, d in ipairs(p.alt) do found = found or d == toward end end
        for _, o in ipairs(cell.mods) do if o.key == toward then found = o.value ~= 'none' end end
      end
      if found then return k - row + 1 end
    end
  end
  return 2
end

local function resolve(w, net, node, cell)
  local kind, own = kind_of(w, net, cell)
  local t = w.types[kind] or S.fail('the type  %s  is not declared', kind)
  node.type = t
  -- options of the type, of the type in this theme, of the name, of the cell: the later wins
  apply(w, node, t.look); apply(w, node, net.st.of[kind] or {}); apply(w, node, own); apply(w, node, cell.mods, true)
  if node.loop then net.around[#net.around + 1] = { text = node.loop, node = node } end
end

local function vector(net, name)
  if DIR[name] then return DIR[name] end
  if DIAGONAL[name] then local d = DIAGONAL[name]; local v = { d[1], 0, 0 }; v[net.V] = d[2]; return v end
  local p = S.point(name)
  if #p == 3 then return p end
  local v = { p[1], 0, 0 }; v[net.V] = p[2]; return v
end

local function legs_of(net, node, pose)
  local out = {}
  for _, p in ipairs(node.type.ports) do
    local d = p.alt[math.min(pose, #p.alt)]
    for _, l in ipairs(face(node, p.name, vector(net, d), p.count)) do l.word = d; l.arrow = p.arrow; out[#out + 1] = l end
  end
  return out
end

-- up=i names a leg, up adds one, up*3 makes it three, up=none removes it, up=@x ties it to
-- the other @x
local function ask(net, node)
  for _, q in ipairs(node.asked) do
    local dir, count = q.dir:match('^(.-)%s*%*%s*(%d*)$')
    if dir then
      for i = #node.legs, 1, -1 do if node.legs[i].word == dir then table.remove(node.legs, i) end end
      for _, l in ipairs(face(node, dir, vector(net, dir), tonumber(count) or '*')) do l.word = dir; node.legs[#node.legs + 1] = l end
      q.dir = dir
    end
    local found = {}
    for _, l in ipairs(node.legs) do if l.word == q.dir then found[#found + 1] = l end end
    if q.value == 'none' then
      for i = #node.legs, 1, -1 do if node.legs[i].word == q.dir then table.remove(node.legs, i) end end
    else
      if #found == 0 then
        found = face(node, q.dir, vector(net, q.dir), '*')
        for _, l in ipairs(found) do l.word = q.dir; node.legs[#node.legs + 1] = l end
      end
      for i, name in ipairs(S.list(q.value or '')) do
        local l = found[i]
        if l then
          if name:sub(1, 1) == '@' then l.tie = name
          else
            local mark, rest = name:match('^([<>/])%s*(.*)$')
            if mark then l.arrow, name = mark, rest end
            l.label = name ~= '' and name or nil
          end
        end
      end
    end
  end
end

-- ---------------------------------------------------------------- poses
-- A tensor whose type allows several poses takes the one in which most legs find a
-- partner; the first pose wins a tie.
local function choose_poses(net)
  local candidates = {}
  for _, n in ipairs(net.nodes) do
    if n.type then
      n.poses = {}
      for p = 1, n.type.poses do n.poses[p] = legs_of(net, n, p) end
      local forced                         -- up=i on a tensor that can point up or down
      for p = 1, n.type.poses do
        local ok = false
        for _, q in ipairs(n.asked) do for _, l in ipairs(n.poses[p]) do ok = ok or (l.word == q.dir:match('^[^*]*') and q.value ~= 'none') end end
        if ok and not forced then forced = p end
      end
      if n.look.pose then forced = tonumber(n.look.pose) end
      if n.type.poses == 1 then forced = 1 end
      n.pose = forced; if not forced then candidates[#candidates + 1] = n end
    end
  end
  if #candidates == 0 then goto done end
  do
    local bucket = {}                      -- all legs that could be there, by direction
    local function put(n, legs, p) for _, l in ipairs(legs) do
      local k = dirkey(l.dir); bucket[k] = bucket[k] or {}; table.insert(bucket[k], { l = l, n = n, p = p }) end end
    for _, n in ipairs(net.nodes) do
      if n.type then for p, legs in ipairs(n.poses) do if not n.pose or n.pose == p then put(n, legs, p) end end
      else put(n, n.legs) end
    end
    for _, n in ipairs(candidates) do
      local best, score = 1, 0
      for p, legs in ipairs(n.poses) do
        local s = 0
        for _, l in ipairs(legs) do
          local top = 0
          for _, c in ipairs(bucket[dirkey(neg(l.dir))] or {}) do
            if not (c.p and c.n.pose and c.n.pose ~= c.p) then
              local t = meets(l, c.l)
              if t and t <= 1 + EPS then top = math.max(top, (c.n.pose or not c.n.type) and 1 or .9) end
            end
          end
          s = s + top
        end
        if s > score + EPS then best, score = p, s end
      end
      n.pose = best
    end
  end
  ::done::
  for _, n in ipairs(net.nodes) do if n.type then n.legs = n.poses[n.pose]; n.poses = nil; ask(net, n) end end
end

-- ---------------------------------------------------------------- contraction
local function join(L, M) L.to, M.to = M, L end
local function contract(net)
  local bucket, pairs_, order = {}, {}, 0
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    order = order + 1; l.order = order
    if not l.to and not l.tie and not l.outer then
      local k = dirkey(l.dir); bucket[k] = bucket[k] or {}; table.insert(bucket[k], l)
    end
  end end
  for k, list in pairs(bucket) do
    for _, L in ipairs(list) do
      for _, M in ipairs(bucket[dirkey(neg(L.dir))] or {}) do
        local t = meets(L, M)
        if t and t <= L.reach + EPS then
          local a, b = centre(L), centre(M)
          local off = 0
          for i = 1, 3 do if math.abs(L.dir[i]) < EPS then off = off + math.abs(a[i] - b[i]) end end
          pairs_[#pairs_ + 1] = { L, M, t * norm(L.dir), off }
        end
      end
    end
  end
  table.sort(pairs_, function(a, b)
    if math.abs(a[3] - b[3]) > EPS then return a[3] < b[3] end
    if math.abs(a[4] - b[4]) > EPS then return a[4] < b[4] end
    if a[1].order ~= b[1].order then return a[1].order < b[1].order end
    return a[2].order < b[2].order
  end)
  for _, p in ipairs(pairs_) do if not p[1].to and not p[2].to then join(p[1], p[2]) end end
end

local function ties(net)
  local seen = {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.tie then
      local m = seen[l.tie]
      if not m then seen[l.tie] = l
      elseif m == true then S.fail('the wire  %s  has more than two ends', l.tie)
      else join(l, m); l.routed = true; m.routed = true; seen[l.tie] = true end
    end
  end end
  for name, l in pairs(seen) do if l ~= true then S.fail('the wire  %s  has only one end', name) end end
end

-- the ends of a periodic direction are neighbours
local function wrap(net, a)
  local lo, hi = math.huge, -math.huge
  for _, n in ipairs(net.nodes) do lo = math.min(lo, n.lo[a]); hi = math.max(hi, n.hi[a]) end
  local first, last = {}, {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if not l.to and axis(l.dir) == a then
      if l.dir[a] < 0 and l.lo[a] < lo + EPS then first[#first + 1] = l
      elseif l.dir[a] > 0 and l.hi[a] > hi - EPS then last[#last + 1] = l end
    end
  end end
  for _, L in ipairs(last) do for _, M in ipairs(first) do
    if not L.to and not M.to then
      local shifted = { node = {}, dir = M.dir, lo = { M.lo[1], M.lo[2], M.lo[3] }, hi = { M.hi[1], M.hi[2], M.hi[3] } }
      shifted.lo[a] = hi + 1; shifted.hi[a] = hi + 1
      if meets(L, shifted) then join(L, M); L.wrap = a; M.wrap = a end
    end
  end end
end

local touch, wires, brackets

-- ---------------------------------------------------------------- strings
-- A string is a wire with a tensor on every leg it crosses.  The tensors sit between the
-- lattice sites, so the ordinary rule contracts them with the leg.
local function find_node(net, s)
  if net.named[s] then return net.named[s] end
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

local function add_strings(net)
  if #net.strings == 0 then return end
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

-- ---------------------------------------------------------------- remarks of matrix rows
-- [ ... ] in consecutive rows and equal columns is one region
function brackets(w, net, shift)
  local list, merged = net.brackets, {}
  table.sort(list, function(a, b) return a.x1 < b.x1 or a.x1 == b.x1 and (a.x2 < b.x2 or a.x2 == b.x2 and a.v2 > b.v2) end)
  for _, r in ipairs(list) do
    local m = merged[#merged]
    if m and m.type == r.type and m.x1 == r.x1 and m.x2 == r.x2 and m.v1 == r.v2 + 1 then m.v1 = r.v1; if r.note ~= '' then m.note = r.note end
    else merged[#merged + 1] = r end
  end
  for _, r in ipairs(merged) do
    local up = r.note:sub(1, 1) == '^'
    local n = { kind = 'mark', text = S.unbrace(r.note:sub(2)), look = {}, sty = {}, asked = {}, lo = { r.x1, 0, 0 }, hi = { r.x2, 0, 0 }, legs = {} }
    n.lo[net.V], n.hi[net.V] = r.v1 + shift, r.v2 + shift
    local t = w.types[r.type] or S.fail('the type  %s  is not declared', r.type)
    apply(w, n, t.look); apply(w, n, net.st.of[r.type] or {})
    n.look.label = up and 'above' or 'below'
    net.marks[#net.marks + 1] = n
  end
end

-- ---------------------------------------------------------------- blocks and drawn wires
-- A block has a leg wherever a neighbour points at it.
local WORD = { [1] = { [-1] = 'left', [1] = 'right' }, [2] = { [-1] = 'front', [1] = 'back' }, [3] = { [-1] = 'down', [1] = 'up' } }
local function covers(n, p)
  for _, b in ipairs(n.boxes or { n }) do
    local ok = true
    for a = 1, 3 do ok = ok and b.lo[a] - EPS <= p[a] and p[a] <= b.hi[a] + EPS end
    if ok then return true end
  end
end
N.covers = covers
function touch(net)
  local auto = {}
  for _, n in ipairs(net.nodes) do if n.look.auto then auto[#auto + 1] = n end end
  for _, b in ipairs(auto) do
    if b.boxes and #b.boxes > 1 then       -- a side of a union is where it is outermost
      for i = #b.legs, 1, -1 do
        local c = centre(b.legs[i]); if b.legs[i].at then c[b.legs[i].across] = b.legs[i].at end
        if not covers(b, c) then table.remove(b.legs, i) end
      end
    end
    local found = {}
    for _, n in ipairs(net.nodes) do if n ~= b then for _, l in ipairs(n.legs) do
      local a, c = axis(l.dir), centre(l)
      if a and not (l.across and l.hi[l.across] - l.lo[l.across] > EPS) then
        local p = { c[1], c[2], c[3] }; p[a] = p[a] + (l.dir[a] > 0 and 1 or -1)
        if covers(b, p) then
          local there
          for _, m in ipairs(b.legs) do
            local q = centre(m); if m.at then q[m.across] = m.at end
            there = there or m.dir[a] * l.dir[a] < 0 and math.abs(q[1] - p[1]) + math.abs(q[2] - p[2]) + math.abs(q[3] - p[3]) < EPS
          end
          if not there then found[#found + 1] = { p = p, dir = neg(l.dir), word = WORD[a][l.dir[a] > 0 and -1 or 1] } end
        end
      end
    end end end
    for _, f in ipairs(found) do
      local l = new_leg(b, f.word, 1, f.dir, f.p); l.word = f.word; b.legs[#b.legs + 1] = l
    end
    local V, number = net.V, {}
    table.sort(b.legs, function(x, y)
      if x.word ~= y.word then return x.word < y.word end
      local p, q = centre(x), centre(y); if x.at then p[x.across] = x.at end; if y.at then q[y.across] = y.at end
      if math.abs(p[1] - q[1]) > EPS then return p[1] < q[1] end
      return p[V] > q[V] + EPS
    end)
    for _, l in ipairs(b.legs) do number[l.word] = (number[l.word] or 0) + 1; l.port, l.index = l.word, number[l.word] end
  end
end

-- \wire A, B.left, (3,2)  draws wires between tensors wherever they are
function wires(net, list)
  if #list == 0 then return end
  for _, n in ipairs(net.nodes) do local k = S.key(n.label or {}); if n.kind == 'tensor' and not net.named[k] then net.named[k] = n end end
  local count = {}
  local function stop(item)
    local who, word = item:match('^(.-)%.(%a+)$')
    if not who or tonumber(word) then who, word = item, nil end
    who = S.trim(who)
    local n = net.named[who] or net.named[S.key(S.label(who))]
    local p
    if not n then
      if who:sub(1, 1) ~= '(' then S.fail('there is no tensor  %s  for the wire', who) end
      local q = S.point(who); p = { q[1], 0, 0 }
      if #q == 3 then p[2], p[3] = q[2], q[3] else p[net.V] = q[2] end
      for _, m in ipairs(net.nodes) do if m.type and covers(m, p) then n = m end end
    end
    return { node = n, word = word, p = n and n.mid_site or p }
  end
  for _, w in ipairs(list) do
    local sty, name, label = {}, nil, nil
    for _, o in ipairs(w.options) do
      if o.key == 'label' then name = o.value; label = o.style else sty[#sty + 1] = o.key .. (o.value and '={' .. o.value .. '}' or '') end
    end
    sty = #sty > 0 and table.concat(sty, ',') or nil
    local ends = {}
    for i, x in ipairs(w.path) do ends[i] = stop(x) end
    for i = 1, #ends - 1 do
      local A, B = ends[i], ends[i + 1]
      local function leg(P, Q)
        if not P.node then return end
        local l
        if P.word then
          for _, m in ipairs(P.node.legs) do if not l and m.word == P.word and not m.to then l = m end end
          if not l then l = face(P.node, P.word, vector(net, P.word), 1)[1]; l.word = P.word; P.node.legs[#P.node.legs + 1] = l end
        else
          count[P.node] = (count[P.node] or 0) + 1
          l = new_leg(P.node, 'wire', count[P.node], { Q.p[1] - P.p[1], Q.p[2] - P.p[2], Q.p[3] - P.p[3] }, P.node.mid_site); l.word = 'wire'
          P.node.legs[#P.node.legs + 1] = l
        end
        l.sty = sty; l.label = name or l.label; l.label_style = label
        return l
      end
      local a, b = leg(A, B), leg(B, A)
      if a and b then join(a, b); a.routed, b.routed = true, true
      elseif a or b then local l, e = a or b, a and B or A; l.outer = l.word; l.end_at = e.p
      else S.fail('a wire needs a tensor at one of its ends') end
    end
  end
end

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

-- ---------------------------------------------------------------- the network
local PICTURE = { plane = true, type = true, shape = true, scope = true, empty = true, trace = true, periodic = true, closed = true, flat = true,
  rowgap = true, shear = true, layer = true, view = true, map = true, turn = true, cut = true, draw = true, theme = true, reach = true }
local SIDE = { left = 1, right = 2, up = 3, down = 4, back = 5, front = 6, start = 7, ['end'] = 8 }
function N.elaborate(w, options, body, copies)
  local net = { nodes = {}, marks = {}, brackets = {}, strings = {}, around = {}, named = {}, opt = {}, scope = '', V = 3 }
  local all = {}
  local function set(list)
    for _, o in ipairs(list) do
      local L = not o.value and w.layouts[o.key]
      if L then net.layout = o.key; set(L)
      elseif o.style then all[#all + 1] = o
      elseif not (PICTURE[o.key] or net.theme[o.key] or DIR[o.key]) then S.fail('a picture has no option  %s', o.key)
      else net.opt[o.key] = o.value or true; all[#all + 1] = o end
    end
  end
  local given = S.options(options)
  for _, o in ipairs(given) do if o.key == 'theme' then net.opt.theme = o.value end end
  net.theme = N.theme(w, net.opt.theme or w.theme or 'soft')
  set(w.options); set(given)
  net.st = net.theme                       -- a picture may change every number and style of the theme
  for _, o in ipairs(all) do if o.style or net.st[o.key] then N.setting(w, net.st, o) end end
  local opt = net.opt
  if opt.plane == 'xy' then net.V = 2 end
  net.type = opt.type; net.scope = opt.scope or ''
  local cells = S.cells(body, copies)
  local V = net.V
  local above, below = V == 2 and 'back' or 'up', V == 2 and 'front' or 'down'
  local taken, bottom, grid = {}, 0, {}
  for r = 1, cells.rows do grid[r] = {} end
  for _, c in ipairs(cells) do if not c.site then grid[c.row][c.col] = c end end
  local function cover(n)
    if n.matrix then
      for x = n.lo[1], n.hi[1] do for y = n.lo[V], n.hi[V] do
        local k = x .. ',' .. y
        if taken[k] then S.fail('cell (row %d, column %d) is covered twice', -y, x) end
        taken[k] = n
      end end
      bottom = math.min(bottom, n.lo[V])
    end
  end
  local function add(cell)
    if cell.region and cell.close then
      net.brackets[#net.brackets + 1] = { x1 = cell.region, x2 = cell.col, v1 = -cell.row, v2 = -cell.row, note = cell.close, type = cell.mark }
    end
    local text = cell.text
    if text == '' and not cell.site and #cell.mods == 0 then
      if not opt.empty or taken[cell.col .. ',' .. -cell.row] then return end
      text = opt.empty; cell = { text = text, mods = {}, row = cell.row, col = cell.col }
    end
    local n = { kind = 'tensor', text = text, legs = {}, asked = {}, look = {}, sty = {}, wide = 1, tall = 1, V = V, copied = cell.copied }
    local wire = WIRE[text]
    if text == '\\times' and net.scope == '' then wire = { perm = { 2, 1 }, wide = 2 } end
    for _, o in ipairs(cell.mods) do
      if o.key == 'perm' then wire = { perm = {} }; for _, x in ipairs(S.list(o.value)) do table.insert(wire.perm, tonumber(x)) end; wire.wide = #wire.perm end
    end
    local side, inner = cup(text)
    if wire or side then
      n.kind, n.wide = 'wire', wire and wire.wide or 1
      if side then n.tall = not cell.site and span(w, net, grid, cell.row, cell.col, side) or 2 end
      local mods = {}
      for _, o in ipairs(cell.mods) do if o.key ~= 'perm' then mods[#mods + 1] = o end end
      apply(w, n, mods, true)
      n.sty.wire = chain(chain(n.look.tint, n.sty.tensor), n.sty.wire); n.sty.tensor = nil
      site_box(n, cell, V)
      local word = { left = 'left', right = 'right', above = above, below = below }
      local function legs(name, count, ends)
        local list = face(n, name, DIR[word[name]], count or '*', ends)
        for _, l in ipairs(list) do l.word = word[name]; n.legs[#n.legs + 1] = l end
        return list
      end
      n.pairs = {}
      if side then
        n.bend = side
        local l = legs(side == 'left' and 'right' or 'left', '*', true)
        if inner ~= '' then                -- a matrix, read along the upper row
          n.kind, n.text = 'tensor', inner
          l[1].index, l[2].index = 1, 1
          l[1].port, l[2].port = side == 'left' and 'right' or 'left', side == 'left' and 'left' or 'right'
        else n.pairs[1] = { l[1], l[2] } end
      elseif wire.perm then
        n.perm = true
        local a, b = legs('above'), legs('below')
        for i, j in ipairs(wire.perm) do n.pairs[i] = { a[i], b[j] } end
      else
        n.dots = wire.dots
        for _, p in ipairs(wire) do
          if p[1] == p[2] then local l = legs(p[1]); n.pairs[#n.pairs + 1] = { l[1], l[2] }; n.bend = p[1]
          else local a, b = legs(p[1]), legs(p[2]); for i = 1, #a do n.pairs[#n.pairs + 1] = { a[i], b[i] } end end
        end
        n.crossing_wires = #n.pairs > 1 and text == '+'
      end
      ask(net, n)
    else
      resolve(w, net, n, cell)
      site_box(n, cell, V)
      if n.look.mark then                  -- a remark: it has a place and a text but no legs
        n.kind = 'mark'; n.back = cell.back; net.marks[#net.marks + 1] = n
        if n.matrix then n.rowed = true end
        return
      end
      if text:sub(1, 1) == '|' or text:match('^\\langle') then n.look.shape = n.look.shape or 'plain' end
    end
    n.mid_site = { (n.lo[1] + n.hi[1]) / 2, (n.lo[2] + n.hi[2]) / 2, (n.lo[3] + n.hi[3]) / 2 }
    if n.kind == 'tensor' then n.label = S.label(n.text) end
    cover(n)
    net.nodes[#net.nodes + 1] = n
  end
  for _, c in ipairs(cells) do if c.text ~= '' or c.region or c.site or #c.mods > 0 then add(c) end end
  if opt.empty then                        -- cells that say nothing carry the empty cell
    local rows = math.max(cells.rows, -bottom)
    for r = 1, rows do for c = 1, cells.cols do
      if not taken[c .. ',' .. -r] then add { text = opt.empty, mods = {}, row = r, col = c } end
    end end
  end
  -- rows count upwards from 1, like coordinates
  local rows = math.max(cells.rows, -bottom)
  for _, n in ipairs(net.nodes) do
    if n.matrix then
      n.lo[V] = n.lo[V] + rows + 1; n.hi[V] = n.hi[V] + rows + 1; n.mid_site[V] = n.mid_site[V] + rows + 1
      for _, l in ipairs(n.legs) do
        l.lo[V] = l.lo[V] + rows + 1; if l.hi ~= l.lo then l.hi[V] = l.hi[V] + rows + 1 end
        if l.at and l.across == V then l.at = l.at + rows + 1 end
      end
    end
  end
  for _, m in ipairs(net.marks) do if m.rowed then m.lo[V] = m.lo[V] + rows + 1; m.hi[V] = m.hi[V] + rows + 1 end end
  brackets(w, net, rows + 1)
  for _, n in ipairs(net.nodes) do if n.look.name then net.named[n.look.name] = n end end
  choose_poses(net)
  touch(net); wires(net, cells.wires)
  for _, n in ipairs(net.nodes) do          -- a control line joins a cell with one below it
    if n.link then
      local target
      for _, m in ipairs(net.nodes) do
        if m.lo[1] <= n.lo[1] and n.lo[1] <= m.hi[1] and m.lo[V] <= n.lo[V] - n.link and n.lo[V] - n.link <= m.hi[V] and m.type then target = m end
      end
      if not target then S.fail('link=%d leads to no gate', n.link) end
      local d = { 0, 0, 0 }; d[V] = n.link > 0 and -1 or 1
      local a, b = new_leg(n, 'link', 1, d, n.lo), new_leg(target, 'link', 1, neg(d), target.hi)
      n.links = (n.links or 0) + 1; target.links = (target.links or 0) + 1
      a.index, b.index = n.links, target.links; a.link, b.link = true, true
      n.legs[#n.legs + 1] = a; target.legs[#target.legs + 1] = b; join(a, b)
    end
  end
  for _, s in ipairs(cells.strings) do
    s.label = S.label(s.text); s.look, s.sty = {}, {}
    s.asked = {}
    apply(w, s, (w.names[net.scope] or {})[S.key(s.label)] or {}); apply(w, s, s.mods)
    net.strings[#net.strings + 1] = s
  end
  for _, s in ipairs(net.around) do
    net.strings[#net.strings + 1] = { text = s.text, label = S.label(s.text), look = {}, sty = {}, around = '', box = s.node }
  end
  if #net.strings > 0 then
    contract(net); add_strings(net)
    for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.to and not l.routed and not l.link then l.to = nil end end end
  end
  for _, n in ipairs(net.nodes) do if n.trace then
    local by = {}; for _, l in ipairs(n.legs) do by[l.word] = by[l.word] or l end
    local a, b = by.up, by.down; if not (a and b) then a, b = by.left, by.right end
    if a and b then join(a, b); a.routed, b.routed = true, true end
  end end
  ties(net); contract(net)
  if opt.trace then wrap(net, 1) end
  if opt.periodic then
    for a in opt.periodic:gmatch('[xyz]') do wrap(net, ({ x = 1, y = 2, z = 3 })[a]) end
  end
  flow(net)
  N.boundary(net)
  return net
end

-- Open legs are numbered side by side, from top to bottom and from left to right.
function N.boundary(net)
  local open, count, dots = {}, {}, {}
  for _, n in ipairs(net.nodes) do if n.dots then dots[#dots + 1] = n end end
  local function toward_dots(l)            -- what continues at the dots is not an end
    local c = centre(l); if l.at then c[l.across] = l.at end
    for a = 1, 3 do c[a] = c[a] + l.dir[a] end
    for _, n in ipairs(dots) do if N.covers(n, c) then return true end end
  end
  for _, n in ipairs(net.nodes) do if not n.dots then for _, l in ipairs(n.legs) do
    if not l.to and l.outer ~= true then
      if #dots > 0 and toward_dots(l) then l.hidden = true else open[#open + 1] = l end
    end
  end end end
  local V = net.V
  for _, l in ipairs(open) do
    l.side = type(l.outer) == 'string' and l.outer or l.word or 'other'
    local c = centre(l); if l.at then c[l.across] = l.at end
    local sideways = l.side == 'left' or l.side == 'right'
    l.rank = sideways and { -c[V], -c[5 - V], c[1] } or { V == 2 and -c[2] or -c[3] * (l.side == 'up' and 1 or -1) * 0, c[1], c[2], c[3] }
  end
  table.sort(open, function(a, b)
    if a.side ~= b.side then
      local p, q = SIDE[a.side] or 9, SIDE[b.side] or 9
      if p ~= q then return p < q end
      return a.side < b.side
    end
    for i = 1, #a.rank do if math.abs(a.rank[i] - b.rank[i]) > EPS then return a.rank[i] < b.rank[i] end end
    return a.order and b.order and a.order < b.order or false
  end)
  net.open = {}
  for _, l in ipairs(open) do
    if net.opt.closed and (l.side == 'left' or l.side == 'right' or l.side == 'back' or l.side == 'front') then l.hidden = true
    else
      count[l.side] = (count[l.side] or 0) + 1; l.number = count[l.side]
      if not l.label and type(net.opt[l.side]) == 'string' then
        local name = S.list(net.opt[l.side])[l.number]
        if name then
          local mark, rest = name:match('^([<>/])%s*(.*)$')
          if mark then l.arrow, name = mark, rest end
          l.label = name ~= '' and name or nil
        end
      end
      net.open[#net.open + 1] = l
    end
  end
  local sig = {}
  for side, n in pairs(count) do sig[#sig + 1] = side .. ' ' .. n end
  table.sort(sig); net.signature = table.concat(sig, ', ')
end

return N
