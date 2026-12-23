-- tenkz2, the checker.  A picture denotes an open graph: tensors with named ports, wires,
-- and numbered ends on the outside.  A labelled picture equation is a rewrite rule; a step
--   P \by{\eqref{a}, \eqref{b}} Q
-- holds when the rules a and b lead from P to Q.  Lengths and places play no part.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local C = {}

-- ---------------------------------------------------------------- open graphs
-- An end is the string  v.port  or  !side.number ; mate joins the two ends of a wire.
local Graph = {}; Graph.__index = Graph
local function graph() return setmetatable({ label = {}, ports = {}, mate = {}, name = {}, loops = 0, n = 0 }, Graph) end
local function is_out(e) return e:byte(1) == 33 end
local function split_end(e) local v, p = e:match('^(%d+)%.(.*)$'); return tonumber(v), p end
function Graph:add(label, ports) self.n = self.n + 1; self.label[self.n] = label; self.ports[self.n] = ports; return self.n end
function Graph:join(a, b) self.mate[a] = b; self.mate[b] = a end

function C.graph(net)
  local G, id = graph(), {}
  -- V^\dagger is the conjugate of V with its two ends exchanged, and so on
  local OTHER = { left = 'right', right = 'left', up = 'down', down = 'up' }
  local function port(l)
    local p = l.port
    if l.node.turned then p = OTHER[p] or p end
    return p .. (l.index > 1 and l.index or '')
  end
  for _, n in ipairs(net.nodes) do
    if n.dots then S.fail('the dots do not repeat a column') end
    if n.kind == 'tensor' then
      local base, conj, turned = S.star(n.label)
      if turned then                       -- only for tensors with one kind of input and output
        local seen = {}
        for _, l in ipairs(n.legs) do seen[l.port] = true end
        local flat, tall = seen.left or seen.right, seen.up or seen.down
        if flat and tall or not (flat or tall) then base, conj, turned = n.label, false, false end
      end
      n.turned = turned
      if conj then base = { '\\bar', table.unpack(base) } end
      local ports = {}
      for _, l in ipairs(n.legs) do if not l.hidden and not (l.string and l.port == 'string') then ports[#ports + 1] = port(l) end end
      table.sort(ports); id[n] = G:add(base, ports)
    end
  end
  local through = {}
  for _, n in ipairs(net.nodes) do for _, p in ipairs(n.pairs or {}) do through[p[1]] = p[2]; through[p[2]] = p[1] end end
  local function outer(l) local e = '!' .. l.side .. '.' .. l.number; G.name[e] = l.label; return e end
  local function follow(l)                 -- from a leg to what is at the far end of its wire
    local seen = {}
    while true do
      if not l.to then if l.hidden then return end; return outer(l) end
      l = l.to
      if id[l.node] then return id[l.node] .. '.' .. port(l) end
      l = through[l]
      if not l or seen[l] then return end
      seen[l] = true
    end
  end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if id[n] then
      local far = follow(l); if far then G:join(id[n] .. '.' .. port(l), far) end
    elseif not l.to and through[l] and not l.hidden then
      local far = follow(through[l]); if far and is_out(far) then G:join(outer(l), far) end
    end
  end end
  local done = {}                          -- circles of bare wire
  for l in pairs(through) do if not done[l] then
    local x, circle, path = l, true, {}
    repeat
      path[#path + 1] = x
      local y = through[x]; path[#path + 1] = y
      if not y.to or not through[y.to] then circle = false; break end
      x = y.to
    until x == l
    if circle then G.loops = G.loops + 1; for _, y in ipairs(path) do done[y] = true end end
  end end
  return G
end

-- A canonical name.  Seen from an open end the graph is rigid, because ports have names.
function Graph:key()
  if self.canon then return self.canon end
  local keys = {}
  for v = 1, self.n do keys[v] = S.key(self.label[v]) end
  local function walk(v0, number, count)
    local queue, code = { v0 }, {}
    number[v0] = count + 1; count = count + 1
    local i = 1
    while queue[i] do
      local v = queue[i]; i = i + 1
      local row = { keys[v] }
      for _, p in ipairs(self.ports[v]) do
        local far = self.mate[v .. '.' .. p]
        if not far then row[#row + 1] = p .. '-'
        elseif is_out(far) then row[#row + 1] = p .. far
        else
          local w, q = split_end(far)
          if not number[w] then count = count + 1; number[w] = count; queue[#queue + 1] = w end
          row[#row + 1] = p .. '>' .. number[w] .. '.' .. q
        end
      end
      code[#code + 1] = table.concat(row, ' ')
    end
    return table.concat(code, ';'), count
  end
  local outs = {}
  for e in pairs(self.mate) do if is_out(e) then outs[#outs + 1] = e end end
  table.sort(outs)
  local number, count, code = {}, 0, {}
  for _, e in ipairs(outs) do
    local far = self.mate[e]
    if is_out(far) then code[#code + 1] = e .. '=' .. far
    else
      local v, p = split_end(far)
      if number[v] then code[#code + 1] = e .. '>' .. number[v] .. '.' .. p
      else local s; s, count = walk(v, number, count); code[#code + 1] = e .. '>.' .. p .. '[' .. s .. ']' end
    end
  end
  local closed, orders = {}, {}
  for v = 1, self.n do if not number[v] then
    local comp, best, order = {}, nil, nil
    walk(v, comp, 0)
    for w = 1, self.n do if comp[w] then
      local num = {}; local s = walk(w, num, 0); if not best or s < best then best, order = s, num end; number[w] = 0
    end end
    closed[#closed + 1] = best; orders[best] = orders[best] or {}; table.insert(orders[best], order)
  end end
  table.sort(closed)
  self.order = {}                          -- equal networks have their tensors in the same order
  for v, k in pairs(number) do if k > 0 then self.order[k] = v end end
  for _, s in ipairs(closed) do
    local at = #self.order
    for v, k in pairs(table.remove(orders[s])) do self.order[at + k] = v end
  end
  self.canon = table.concat(code, '\n') .. '\n' .. table.concat(closed, '\n') .. '\n' .. self.loops
  return self.canon
end

-- The complex conjugate of an equation is again an equation.
local function conjugate(l)
  local base, conj = S.star(l)
  if conj then return base end
  local _, c = S.star { '\\bar', table.unpack(base) }
  return c and { '\\bar', table.unpack(base) } or base
end
function Graph:bar()
  local H = graph()
  H.ports, H.n, H.loops, H.mate, H.name = self.ports, self.n, self.loops, self.mate, self.name
  for v = 1, self.n do H.label[v] = conjugate(self.label[v]) end
  return H
end

function Graph:outside()
  local out = {}
  for e in pairs(self.mate) do if is_out(e) then out[#out + 1] = e end end
  table.sort(out); return table.concat(out, ' ')
end
-- outer ends known by their labels instead of their places
function Graph:by_name()
  local H, seen, new = graph(), {}, {}
  for e in pairs(self.mate) do if is_out(e) then
    local x = self.name[e]; x = x and S.key(S.label(x))
    if not x or seen[x] then return end
    seen[x] = true; new[e] = '!@' .. x
  end end
  H.label, H.ports, H.n, H.loops = self.label, self.ports, self.n, self.loops
  for a, b in pairs(self.mate) do H.mate[new[a] or a] = new[b] or b end
  return H
end

-- ---------------------------------------------------------------- matching
-- Index variables of rules stand for anything.  A binding maps a variable to tokens.
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= 'table' then return a == b end
  if #a ~= #b then return false end
  for i = 1, #a do if not same(a[i], b[i]) then return false end end
  return true
end
local function unify(pat, lab, vars, env)
  if type(pat) == 'table' and #pat == 1 and type(pat[1]) == 'string' and vars['{' .. pat[1] .. '}'] then
    if type(lab) ~= 'table' then lab = { lab } end
    local v = pat[1]
    if env[v] then return same(env[v], lab) and env or nil end
    local e = { [v] = lab }; for k, x in pairs(env) do e[k] = x end
    return e
  end
  if type(pat) == 'string' and vars['{' .. pat .. '}'] then return unify({ pat }, type(lab) == 'table' and { lab } or lab, vars, env) end
  if type(pat) ~= type(lab) then return end
  if type(pat) == 'string' then return pat == lab and env or nil end
  if #pat ~= #lab then return end
  for i = 1, #pat do env = unify(pat[i], lab[i], vars, env); if not env then return end end
  return env
end
local function substitute(lab, env)
  if type(lab) == 'string' then return lab end
  local out = {}
  for _, x in ipairs(lab) do
    if type(x) == 'string' and env[x] then for _, y in ipairs(env[x]) do out[#out + 1] = y end
    else out[#out + 1] = substitute(x, env) end
  end
  return out
end

local function components(P)
  local seen, out = {}, {}
  for v = 1, P.n do if not seen[v] then
    local comp, stack = {}, { v }; seen[v] = true
    while #stack > 0 do
      local x = table.remove(stack); comp[#comp + 1] = x
      for _, p in ipairs(P.ports[x]) do
        local f = P.mate[x .. '.' .. p]
        if f and not is_out(f) then local w = split_end(f); if not seen[w] then seen[w] = true; stack[#stack + 1] = w end end
      end
    end
    out[#out + 1] = comp
  end end
  return out
end
local SITE = { up = true, down = true }
local function sort_of(e)                  -- physical and virtual wires do not mix
  local p = is_out(e) and e:match('^!(%a+)') or e:match('%.(%a+)')
  if e:byte(2) == 64 then return end
  return (p == 'up' or p == 'down') and 'site' or (p == 'left' or p == 'right' or p == 'back' or p == 'front') and 'bond' or nil
end

-- calls visit(map, cuts, env) for every copy of P in G; visit returns true to stop
local function matches(P, G, vars, visit)
  if P.loops > G.loops then return end
  local comps = components(P)
  local bare, wires = {}, {}
  for a, b in pairs(P.mate) do if a < b and is_out(a) and is_out(b) then bare[#bare + 1] = { a, b } end end
  if #bare > 0 then for a, b in pairs(G.mate) do if a < b then wires[#wires + 1] = { a, b } end end end
  table.sort(bare, function(x, y) return x[1] < y[1] end); table.sort(wires, function(x, y) return x[1] < y[1] end)
  local function grow(v, w, map, used, env)
    local m, u = {}, {}
    for k, x in pairs(map) do m[k] = x end; for k in pairs(used) do u[k] = true end
    local stack = { { v, w } }
    while #stack > 0 do
      local x = table.remove(stack); v, w = x[1], x[2]
      if m[v] then if m[v] ~= w then return end
      else
        if u[w] or #P.ports[v] ~= #G.ports[w] then return end
        for i, p in ipairs(P.ports[v]) do if G.ports[w][i] ~= p then return end end
        env = unify(P.label[v], G.label[w], vars, env); if not env then return end
        m[v] = w; u[w] = true
        for _, p in ipairs(P.ports[v]) do
          local f = P.mate[v .. '.' .. p]
          if f and not is_out(f) then
            local g = G.mate[w .. '.' .. p]
            if not g or is_out(g) then return end
            local fv, fp = split_end(f); local gw, gp = split_end(g)
            if fp ~= gp then return end
            stack[#stack + 1] = { fv, gw }
          end
        end
      end
    end
    return m, u, env
  end
  local function cut(k, map, used, env, cuts, taken)
    if k > #bare then return visit(map, cuts, env) end
    local x, y = bare[k][1], bare[k][2]
    for i, w in ipairs(wires) do
      local a, b = w[1], w[2]
      local free = not taken[i]
      for _, e in ipairs { a, b } do if not is_out(e) and used[split_end(e)] then free = false end end
      local s = sort_of(x)
      for _, e in ipairs { a, b } do local t = sort_of(e); if s and t and s ~= t then free = false end end
      if free then
        taken[i] = true
        for flip = 1, 2 do
          cuts[k] = { x, y, flip == 1 and a or b, flip == 1 and b or a }
          if cut(k + 1, map, used, env, cuts, taken) then return true end
        end
        taken[i] = nil; cuts[k] = nil
      end
    end
  end
  local function place(k, map, used, env)
    if k > #comps then return cut(1, map, used, env, {}, {}) end
    for w = 1, G.n do if not used[w] then
      local m, u, e = grow(comps[k][1], w, map, used, env)
      if m and place(k + 1, m, u, e) then return true end
    end end
  end
  return place(1, {}, {}, {})
end

-- replace the copy of P in G by Q
local function rewrite(G, P, Q, map, cuts, env)
  local H = graph()
  H.name, H.loops = G.name, G.loops - P.loops + Q.loops
  local inv, old, new = {}, {}, {}
  for v, w in pairs(map) do inv[w] = v end
  for w = 1, G.n do if not inv[w] then old[w] = H:add(G.label[w], G.ports[w]) end end
  for v = 1, Q.n do new[v] = H:add(substitute(Q.label[v], env), Q.ports[v]) end
  local mate = {}                          -- c!x and q!x are the two sides of the seam at x
  local function half(a, b) mate[a] = b; mate[b] = a end
  local function host(e)
    if is_out(e) then return e end
    local w, p = split_end(e)
    if old[w] then return old[w] .. '.' .. p end
    local far = P.mate[inv[w] .. '.' .. p]
    return is_out(far) and 'c' .. far or nil
  end
  local cut_wire = {}
  for _, c in ipairs(cuts) do
    cut_wire[c[3]] = true; cut_wire[c[4]] = true
    half(host(c[3]), 'c' .. c[1]); half('c' .. c[2], host(c[4]))
  end
  for a, b in pairs(G.mate) do if a < b and not cut_wire[a] then
    local x, y = host(a), host(b)
    if x and y then half(x, y) end
  end end
  local function guest(e) if is_out(e) then return 'q' .. e end; local v, p = split_end(e); return new[v] .. '.' .. p end
  for a, b in pairs(Q.mate) do if a < b then half(guest(a), guest(b)) end end
  local function seam(e) local c = e:byte(1); return c == 99 or c == 113 end
  local function glue(e) return (e:byte(1) == 99 and 'q' or 'c') .. e:sub(2) end
  local seen = {}
  for a in pairs(mate) do if not seam(a) then
    local b = mate[a]
    while b and seam(b) do seen[b] = true; seen[glue(b)] = true; b = mate[glue(b)] end
    if b then H.mate[a] = b end
  end end
  for a in pairs(mate) do if seam(a) and not seen[a] then
    H.loops = H.loops + 1
    local b = a
    while b and not seen[b] do seen[b] = true; local c = mate[b]; if not c then break end; seen[c] = true; b = glue(c); end
  end end
  return H, old, new
end

-- ---------------------------------------------------------------- searching
-- Rules may be used in both directions; the search starts from both sides of the step.
-- The answer is the list of rewrites from one side and from the other, up to where they meet.
function C.search(src, dst, rules, vars, depth, limit)
  depth, limit = depth or 10, limit or 5000
  local A, B = { [src:key()] = { net = src } }, { [dst:key()] = { net = dst } }
  local function answer(k)
    local function path(M)
      local out, x = {}, M[k]
      while x.from do table.insert(out, 1, x); x = M[x.from] end
      return out
    end
    return { src = src, dst = dst, there = path(A), back = path(B), meet = { A[k].net, B[k].net } }
  end
  if A[dst:key()] then return answer(dst:key()) end
  local fa, fb, count, total = { src }, { dst }, 2, 0
  while (#fa > 0 or #fb > 0) and total < depth do
    local forward = #fa > 0 and (#fb == 0 or #fa <= #fb)
    local front, mine, other = forward and fa or fb, forward and A or B, forward and B or A
    local nxt, found = {}, nil
    total = total + 1
    for _, G in ipairs(front) do
      local here = G:key()
      for _, r in ipairs(rules) do
        matches(r[1], G, vars, function(map, cuts, env)
          local H, old, new = rewrite(G, r[1], r[2], map, cuts, env)
          local k = H:key()
          if mine[k] then return end
          mine[k] = { from = here, start = G, net = H, rule = r, map = map, cuts = { table.unpack(cuts) }, env = env, old = old, new = new }
          count = count + 1; nxt[#nxt + 1] = H
          if other[k] then found = k; return true end
          return count > limit
        end)
        if found then return answer(found) end
        if count > limit then return nil, 'no derivation among the first ' .. limit .. ' networks' end
      end
    end
    if forward then fa = nxt else fb = nxt end
  end
end

-- ---------------------------------------------------------------- reading a document
local function strip_comments(s)
  return (('\n' .. s):gsub('([^\\])%%[^\n]*', '%1'):sub(2))
end
local function argument(s, i, open)        -- [optional] or {mandatory} at i
  i = s:match('^%s*()', i)
  if open == '[' then
    if s:sub(i, i) ~= '[' then return nil, i end
    local depth, j = 0, i
    while j <= #s do
      local t, k = S.token(s, j)
      if t == '[' then depth = depth + 1 elseif t == ']' then depth = depth - 1; if depth == 0 then return s:sub(i + 1, j - 1), k end end
      j = k
    end
    S.fail('a [ is not closed')
  end
  if s:sub(i, i) ~= '{' then return nil, i end
  local t, j = S.token(s, i); return t:sub(2, -2), j
end
C.argument = argument

function C.load(T, path, seen)             -- a file with its \input files
  seen = seen or {}
  local f = io.open(path) or (kpse and kpse.find_file(path, 'tex') and io.open(kpse.find_file(path, 'tex'))) or io.open(path .. '.tex')
  if not f then return '' end
  local s = strip_comments(f:read('a')); f:close()
  local dir = path:match('^(.*/)') or ''
  return (s:gsub('\\input%s*{([^}]*)}', function(name)
    if seen[name] or name:match('^tenkz2') then return '' end
    seen[name] = true
    local full = name:match('%.%a+$') and name or name .. '.tex'
    return C.load(T, dir .. full, seen)
  end))
end
function C.declare(T, w, src)              -- run the declarations of a source text
  local i = 1
  while true do
    local a, b, name = src:find('\\(tn%a+)', i)
    if not a then return end
    i = b + 1
    local form = T.arguments[name]
    if form then
      local args, j, ok = {}, i, true
      for k = 1, #form do
        local v
        local f = form:sub(k, k)                 -- o optional, m mandatory, e optional at the end
        v, j = argument(src, j, f == 'm' and '{' or '[')
        ok = ok and (f ~= 'm' or v ~= nil)
        args[k] = v or f == 'e' and '' or false
      end
      for k = 1, #form do if args[k] == false then args[k] = nil end end
      if ok then T.declare[name](w, args[1], args[2], args[3], args[4]); i = j end
    end
  end
end

-- a formula as pictures and the text between them
local function pictures(s)
  local out, i, last = {}, 1, 1
  while true do
    local a, b = s:find('\\tn%f[%A]', i)
    if not a then break end
    out[#out + 1] = s:sub(last, a - 1)
    local opt, j = argument(s, b + 1, '['); local body; body, j = argument(s, j, '{')
    if not body then S.fail('\\tn without a body') end
    out[#out + 1] = { opt = opt or '', body = body, at = a }; i, last = j, j
  end
  out[#out + 1] = s:sub(last)
  return out
end
C.pictures = pictures
C.substitute = substitute
local MATH = { equation = true, align = true, gather = true, multline = true, alignat = true, flalign = true }
local function blank(t)
  return (t:gsub('\\quad', ''):gsub('\\qquad', ''):gsub('\\[;,! ]', ''):gsub('\\label%s*{[^}]*}', ''):gsub('\\tag%s*{[^}]*}', ''):gsub('\\notag', ''):gsub('\\nonumber', ''):gsub('[&{}%s%.]', ''))
end

function C.rules(src)
  local rules, order = {}, {}
  for a, env, b in src:gmatch('()\\begin%s*{(%a+)}()') do
    if MATH[env] then
      local stop = src:find('\\end{' .. env .. '}', b, true) or S.fail('\\begin{%s} is not closed', env)
      local body = src:sub(b, stop - 1)
      local parts = (env == 'equation' or env == 'multline') and { body } or S.split(body, '\\\\')
      for _, line in ipairs(parts) do
        local name = line:match('\\label%s*{([^}]*)}')
        if name then
          local seq, found = pictures((line:gsub('\\label%s*{[^}]*}', ''))), {}
          for k = 2, #seq - 2, 2 do
            local t = blank(seq[k + 1]); if t == '=' or t:match('^\\by') then found[#found + 1] = { seq[k], seq[k + 2] } end
          end
          if #found > 0 then rules[name] = found; order[#order + 1] = name end
        end
      end
    end
  end
  return rules, order
end

function C.proofs(src)
  local out = {}
  local function chain(body, at)
    local parts, i, last = {}, 1, 1
    while true do
      local a, b = body:find('\\by%f[%A]', i)
      if not a then break end
      parts[#parts + 1] = { body:sub(last, a - 1), last }; i, last = b + 1, b + 1
    end
    parts[#parts + 1] = { body:sub(last), last }
    if #parts < 2 then return end
    local function line(p) return select(2, src:sub(1, at + p - 1):gsub('\n', '')) + 1 end
    local steps, prev = {}, pictures(parts[1][1])
    for k = 2, #parts do
      local rel, j = argument(parts[k][1], 1, '['); local reason; reason, j = argument(parts[k][1], j, '{')
      local cur = pictures(parts[k][1]:sub(j))
      steps[#steps + 1] = { before = prev, rel = S.trim(rel or '='), reason = S.trim(reason or ''), after = cur, line = line(parts[k][2]) }
      prev = cur
    end
    out[#out + 1] = { line = line(0), steps = steps }
  end
  local i = 1
  while true do
    local a, b, env = src:find('\\begin%s*{(%a+%*?)}', i)
    local c, d = src:find('\\[', i, true)
    if not a and not c then break end
    if a and (not c or a < c) then
      if env == 'tnproof' or MATH[env:gsub('%*', '')] or MATH[(env:gsub('%*', ''))] then
        local stop = src:find('\\end{' .. env .. '}', b, true) or #src
        chain(src:sub(b + 1, stop - 1), b); i = stop + 1
      else i = b + 1 end
    else
      local stop = src:find('\\]', d, true) or #src
      chain(src:sub(d + 1, stop - 1), d); i = stop + 1
    end
  end
  return out
end

-- ---------------------------------------------------------------- checking
function C.pictures(src)                    -- every picture of a document with its line
  local out = {}
  for _, x in ipairs(pictures(src)) do if type(x) == 'table' then x.line = select(2, src:sub(1, x.at):gsub('\n', '')) + 1; out[#out + 1] = x end end
  return out
end
function C.build(w, p, copies)
  return C.graph(N.elaborate(w, p.opt, p.body, copies or 0))
end
local function align(G, H)                 -- compare open legs by place, else by name
  if G:outside() == H:outside() then return G, H end
  local g, h = G:by_name(), H:by_name()
  if g and h and g:outside() == h:outside() then return g, h end
end

function C.step(w, rules, s)
  local out = { line = s.line, reason = s.reason, status = 'unchecked', why = '' }
  local P, Q, words = {}, {}, ''
  for _, x in ipairs(s.before) do if type(x) == 'table' then P[#P + 1] = x else words = words .. blank(x) end end
  for _, x in ipairs(s.after) do if type(x) == 'table' then Q[#Q + 1] = x else words = words .. blank(x) end end
  if #P ~= 1 or #Q ~= 1 then out.why = 'a side is not a single picture'; return out end
  if s.rel ~= '=' then out.why = 'the relation is ' .. s.rel; return out end
  local cited, unknown = {}, {}
  for list in s.reason:gmatch('\\%a*ref%s*{([^}]*)}') do for _, l in ipairs(S.list(list)) do
    if rules[l] then for k, r in ipairs(rules[l]) do cited[#cited + 1] = { r[1], r[2], name = l, part = k } end else unknown[#unknown + 1] = l end
  end end
  if #cited == 0 and s.reason ~= '' then
    out.why = #unknown > 0 and table.concat(unknown, ', ') .. ' is not a picture equation' or 'no picture equation is cited'; return out
  end
  local ok, e = pcall(function()
    local dots = S.has_dots(P[1].body) or S.has_dots(Q[1].body)
    local counts = {}
    for n = 0, dots and 2 or 0 do
      local G, H = align(C.build(w, P[1], n), C.build(w, Q[1], n))
      if not G then out.status, out.why = 'wrong', 'the two sides have different open legs'; return end
      local both = {}
      for _, r in ipairs(cited) do
        local more = S.has_dots(r[1].body) or S.has_dots(r[2].body)
        for k = 0, more and 2 or 0 do
          local a, b = align(C.build(w, r[1], k), C.build(w, r[2], k))
          if not a then S.fail('a cited equation has different open legs on its two sides') end
          local function use(x, y, bar)
            both[#both + 1] = { x, y, law = r, copies = k, bar = bar }
            both[#both + 1] = { y, x, law = r, copies = k, bar = bar, flip = true }
          end
          use(a, b)
          local x, y = a:bar(), b:bar()
          if x:key() ~= a:key() or y:key() ~= b:key() then use(x, y, true) end
        end
      end
      local d, why = C.search(G, H, both, w.variables)
      if not d then
        out.status = why and 'unchecked' or 'wrong'
        out.why = (why or 'the cited equations do not lead from one side to the other') .. (dots and ' (' .. n .. ' extra copies for the dots)' or '')
        return
      end
      counts[#counts + 1] = #d.there + #d.back; out.paths = out.paths or {}; out.paths[n] = d
    end
    out.status, out.rewrites = 'ok', counts
    if words ~= '' then out.why = 'factors are not checked' end
  end)
  if not ok then out.why = type(e) == 'table' and e.tenkz or error(e, 0) end
  return out
end

function C.check(T, src)
  local w = T.fresh(src)
  local rules, order = C.rules(src)
  local report = {}
  for _, p in ipairs(C.proofs(src)) do
    local r = { line = p.line, steps = {} }
    for k, s in ipairs(p.steps) do r.steps[k] = C.step(w, rules, s) end
    report[#report + 1] = r
  end
  return report, order
end

return C
