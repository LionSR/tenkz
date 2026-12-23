-- tenkz2, the network: cells become tensors with typed legs, legs that meet contract.
--
-- A picture lives in the lattice Z^3 with axes x (right), y (back), z (up).  A tensor
-- occupies a box of sites.  A leg is a direction vector that starts on a face of the box.
-- Two legs contract when one reaches the other along opposite directions; the nearest
-- pair wins.  Nothing else is needed for chains, planes and stacks of planes.
--
-- Modules take part at three stages, through  N.hook(stage, f)  with  f(net, world) :
--   join   tensors have their legs, nothing is contracted: add legs and wires
--   cross  put tensors on the wires there will be
--   done   everything is contracted: read off a meaning
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local N = {}
local EPS = 1e-6
local DIR, DIAGONAL, chain, apply = W.DIR, W.DIAGONAL, W.chain, W.apply
local hooks = { join = {}, cross = {}, done = {} }
function N.hook(stage, f) table.insert(hooks[stage] or S.fail('there is no stage  %s', stage), f) end
local function run(stage, net, w) for _, f in ipairs(hooks[stage]) do f(net, w) end end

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
  apply(w, node, t.look)
  local tint = node.look.tint; node.look.tint = nil
  apply(w, node, net.st.of[kind] or {}); apply(w, node, own); apply(w, node, cell.mods, true)
  node.tinted, node.look.tint = node.look.tint ~= nil, node.look.tint or tint     -- was a colour asked for?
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

-- ---------------------------------------------------------------- remarks of matrix rows
-- [ ... ] in consecutive rows and equal columns is one region
local function brackets(w, net, shift)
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
local function touch(net)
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

-- the tensor called  name=q  or the first one with this label
function N.named(net, who)
  if net.names[who] then return net.names[who] end
  local k = S.key(S.label(who))
  if who:sub(1, 1) ~= '(' then for _, n in ipairs(net.nodes) do if n.kind == 'tensor' and S.key(n.label) == k then return n end end end
end

-- \wire A, B.left, (3,2)  draws wires between tensors wherever they are
local function wires(net, list)
  if #list == 0 then return end
  local count = {}
  local function stop(item)
    local who, word = item:match('^(.-)%.(%a+)$')
    if not who or tonumber(word) then who, word = item, nil end
    who = S.trim(who)
    local n = N.named(net, who)
    local p
    if not n then
      if who:sub(1, 1) ~= '(' then S.fail('there is no tensor  %s  for the wire', who) end
      local q = S.point(who); p = { q[1], 0, 0 }
      if #q == 3 then p[2], p[3] = q[2], q[3] else p[net.V] = q[2] end
      for _, m in ipairs(net.nodes) do if m.type and covers(m, p) then n = m end end
    end
    return { node = n, word = word, p = n and n.mid_site or p }
  end
  local parallel = {}
  for _, w in ipairs(list) do
    local sty, name, label, bend = {}, nil, nil, nil
    for _, o in ipairs(w.options) do
      if o.key == 'label' then name = o.value; label = o.style
      elseif o.key == 'bend' then bend = tonumber(o.value or 30) or S.fail('bend=%s is not a number', o.value)
      else sty[#sty + 1] = o.key .. (o.value and '={' .. o.value .. '}' or '') end
    end
    sty = #sty > 0 and table.concat(sty, ',') or nil
    local ends = {}
    for i, x in ipairs(w.path) do ends[i] = stop(x) end
    local free = true; for _, e in ipairs(ends) do free = free and not e.node end
    if free then                           -- no tensor at all: a line through the points
      local p = {}; for i, e in ipairs(ends) do p[i] = e.p end
      net.marks[#net.marks + 1] = { kind = 'mark', text = name or '', look = { mark = 'path', label = 'above' }, sty = { tensor = sty, label = label }, corners = p, at = {}, lo = p[1], hi = p[1] }
    end
    for i = 1, free and 0 or #ends - 1 do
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
        if not A.word and not B.word then          -- parallel wires bend apart
          a.bend = bend
          local list
          for _, g in ipairs(parallel) do if g[1] == A.node and g[2] == B.node or g[1] == B.node and g[2] == A.node then list = g end end
          if not list then list = { A.node, B.node, legs = {} }; parallel[#parallel + 1] = list end
          list.legs[#list.legs + 1] = a
        end
      elseif a or b then local l, e = a or b, a and B or A; l.outer = l.word; l.end_at = e.p end
    end
  end
  for _, g in ipairs(parallel) do if #g.legs > 1 then
    for i, l in ipairs(g.legs) do l.bend = l.bend or (l.node == g[1] and 1 or -1) * (i - (#g.legs + 1) / 2) * 60 / (#g.legs - 1) end
  end end
end

-- ---------------------------------------------------------------- faces
-- \face joins points of the plane or of space; .at are the tensors that stand there
local function corners(net)
  local there
  local function site(p) return string.format('%.3f %.3f %.3f', p[1] + 0.0, p[2] + 0.0, p[3] + 0.0):gsub('%-0%.000', '0.000') end
  for _, m in ipairs(net.marks) do if m.corners and not m.at then
    if not there then there = {}; for _, n in ipairs(net.nodes) do there[site(n.mid_site)] = n end end
    m.at, m.aim = {}, { 0, 0, 0 }
    for i, c in ipairs(m.corners) do
      local p
      if type(c) == 'string' then m.at[i] = N.named(net, c) or S.fail('there is no tensor  %s', c); p = m.at[i].mid_site
      else p = { c[1], 0, 0 }; if #c == 3 then p[2], p[3] = c[2], c[3] else p[net.V] = c[2] end; m.at[i] = there[site(p)] or false end
      m.corners[i] = p
      for a = 1, 3 do m.aim[a] = m.aim[a] + p[a] / #m.corners end
    end
    m.lo, m.hi = { table.unpack(m.corners[1]) }, { table.unpack(m.corners[1]) }
    for _, p in ipairs(m.corners) do for a = 1, 3 do m.lo[a] = math.min(m.lo[a], p[a]); m.hi[a] = math.max(m.hi[a], p[a]) end end
  end end
end

-- ---------------------------------------------------------------- the network
local PICTURE = { plane = true, type = true, shape = true, scope = true, empty = true, trace = true, periodic = true, closed = true, flat = true,
  rowgap = true, shear = true, axis = true, layer = true, view = true, map = true, turn = true, cut = true, draw = true, theme = true, reach = true }
local SIDE = { left = 1, right = 2, up = 3, down = 4, back = 5, front = 6, start = 7, ['end'] = 8 }
function N.elaborate(w, options, body, copies)
  local net = { nodes = {}, marks = {}, brackets = {}, strings = {}, names = {}, opt = {}, scope = '', V = 3 }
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
  net.theme = W.theme(w, net.opt.theme or w.theme or 'soft')
  set(w.options); set(given)
  net.st = net.theme                       -- a picture may change every number and style of the theme
  for _, o in ipairs(all) do if o.style or net.st[o.key] then W.setting(w, net.st, o) end end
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
        n.kind = 'mark'; n.back, n.corners = cell.back, cell.corners; net.marks[#net.marks + 1] = n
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
  for _, n in ipairs(net.nodes) do if n.look.name then net.names[n.look.name] = n end end
  choose_poses(net); corners(net)
  touch(net); wires(net, cells.wires)
  net.lines = cells.lines                  -- lines that only a module understands
  run('join', net, w)
  run('cross', net, w)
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
  run('done', net, w)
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

N.leg, N.join, N.neg, N.contract, N.face, N.vector = new_leg, join, neg, contract, face, vector
return N
