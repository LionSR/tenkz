-- tenkz2, changes: which part of a picture does the next step of a proof replace?
--
-- A derivation from src to dst goes some steps forward from src, and some backward from dst.
-- What takes part in none of them is the same in both; all else of src is what changes.
--
--   change   .tensors[id]   the tensor from the cell with this id                     (see cell)
--            .wires[id][k]  the wire at its k-th leg, on which the step puts something
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Graph = require_tenkz 'meaning'
local is_open, split = Graph.is_open, Graph.split
local Change = {}

-- ---------------------------------------------------------------- following a derivation
-- an end of one graph as an end of another;  to[v]  is the tensor v there
local function carry(e, to)
  if not e or is_open(e) then return e end
  local v, port = split(e)
  return to[v] and to[v] .. '.' .. port
end

local function carry_wires(wires, to)
  local out = {}
  for _, w in ipairs(wires) do
    local a, b = carry(w[1], to), carry(w[2], to)
    if a or b then out[#out + 1] = { a or b, b or a } end
  end
  return out
end

-- Follow the tensors of a graph through some steps.  Returns
--   origin   tensor of the last graph -> the tensor of the first one it is, if it was there
--   cut      wires of the first graph on which a step has put something
--   laid     wires of the last graph that a step has put in the place of something
local function follow(first, steps)
  local origin, cut, laid = {}, {}, {}
  for v = 1, first.n do origin[v] = v end
  for _, step in ipairs(steps) do
    local wires, moved = {}, {}
    for i, c in ipairs(step.cuts) do wires[i] = { c[3], c[4] } end
    for _, w in ipairs(carry_wires(wires, origin)) do cut[#cut + 1] = w end
    laid = carry_wires(laid, step.old)
    for _, w in ipairs(step.laid) do laid[#laid + 1] = w end
    for old, new in pairs(step.old) do moved[new] = origin[old] end
    origin = moved
  end
  return origin, cut, laid
end

-- the tensors that stay until a law makes the picture zero
local function before_zero(derivation)
  local last = derivation.there[#derivation.there]
  local origin, wires = follow(derivation.src, { table.unpack(derivation.there, 1, #derivation.there - 1) })
  local stays, goes = {}, {}
  for _, v in pairs(last.map) do goes[v] = true end
  for v, first in pairs(origin) do if not goes[v] then stays[first] = v end end
  return stays, wires
end

-- the tensors of src that stay, each with the one of dst that it is, and the wires on which
-- something new will stand
local function compare(derivation)
  if not derivation.dst then return before_zero(derivation) end
  local M, N = derivation.meet[1], derivation.meet[2]
  local origin, wires = follow(derivation.src, derivation.there)
  local kept, _, laid = follow(derivation.dst, derivation.back)
  local stays, back = {}, {}
  M:key()
  N:key()
  for i, v in ipairs(M.order) do
    local w = N.order[i]
    back[w] = origin[v]
    if origin[v] then stays[origin[v]] = kept[w] end
  end
  for _, w in ipairs(carry_wires(laid, back)) do wires[#wires + 1] = w end
  return stays, wires
end

-- ---------------------------------------------------------------- cells
local function number_of(l)
  for k, m in ipairs(l.node.legs) do if m == l then return k end end
end

local function note_wire(change, l)
  local id = l and l.node.id
  if not id then return end
  change.wires[id] = change.wires[id] or {}
  change.wires[id][number_of(l)] = true
end

-- the change that some derivations, for different numbers of copies, make in one picture
function Change.of(derivations)
  local change = { tensors = {}, wires = {} }
  for _, d in pairs(derivations) do
    local stays, wires = compare(d)
    for v = 1, d.src.n do
      if not stays[v] then change.tensors[d.src.node[v].id or ''] = true end
    end
    for _, w in ipairs(wires) do
      note_wire(change, d.src.leg[w[1]])
      if is_open(w[1]) then note_wire(change, d.src.leg[w[2]]) end        -- both halves of a wire cell
    end
  end
  return change
end

-- the tensors of a graph by their names, without some, from left to right
local function by_name(G, without)
  local out = {}
  for v = 1, G.n do if not without[v] and G.node[v] then
    local name = G:tensor(v)
    out[name] = out[name] or {}
    table.insert(out[name], v)
  end end
  for _, list in pairs(out) do
    table.sort(list, function(v, w) return G.node[v].lo[1] < G.node[w].lo[1] end)
  end
  return out
end

-- the tensors at the open legs that go up or down, which are the sites of a state
local function sites(src, dst, add)
  for _, e in ipairs(src:open_ends()) do
    local side = Graph.side(e)
    local l, m = src.leg[e], dst.leg[e]
    if (side == 'up' or side == 'down') and l and m then add(l.node, m.node) end
  end
end

-- What a reader finds again after the step, as pairs of the ids of cells: the sites, if there are
-- any, or else the tensors that stay, and those that are replaced by as many with the same name.
function Change.kept(derivation)
  local out, src, dst = {}, derivation.src, derivation.dst
  local function add_cells(n, m) if n.id and m.id then out[#out + 1] = { n.id, m.id } end end
  local function add(v, w) add_cells(src.node[v], dst.node[w]) end
  sites(src, dst, add_cells)
  if #out > 0 then return out end
  local stays, taken = compare(derivation), {}
  for v, w in pairs(stays) do
    add(v, w)
    taken[w] = true
  end
  local after = by_name(dst, taken)
  for name, list in pairs(by_name(src, stays)) do
    if after[name] and #after[name] == #list then
      for i, v in ipairs(list) do add(v, after[name][i]) end
    end
  end
  return out
end

-- ---------------------------------------------------------------- showing it
-- dots between two tensors that change stand for more of them
local function goes_through(net, change, n)
  local function neighbour(step)
    for _, m in ipairs(net.nodes) do
      if m.matrix and m.lo[net.V] == n.lo[net.V] and (step < 0 and m.hi[1] or m.lo[1]) == n.lo[1] + step then
        return change.tensors[m.id]
      end
    end
  end
  return neighbour(-1) and neighbour(1)
end

local function remark(net, mark, boxes)
  local n = Cell.read(net, { text = '', mods = { { key = 'change' } } })
  local all = Space.hull(boxes)
  n.look.remark, n.boxes, n.lo, n.hi = mark, boxes, all.lo, all.hi
  table.insert(net.remarks, 1, n)
  return n
end

-- Put a coloured ground behind what changes, unless the picture has one already.
function Change.show(net, change)
  if net.opt.change then return end
  for _, m in ipairs(net.remarks) do if m.look.remark == 'region' then return end end
  local boxes = {}
  for _, n in ipairs(net.nodes) do
    if change.tensors[n.id] or n.dots and goes_through(net, change, n) then
      boxes[#boxes + 1] = { lo = n.lo, hi = n.hi }
    end
    for k in pairs(change.wires[n.id] or {}) do
      local l = n.legs[k]
      local at = Space.place(l)
      remark(net, 'band', { Space.box(at, at) }).on = { { leg = l } }
    end
  end
  if #boxes > 0 then remark(net, 'region', boxes) end
end

-- ---------------------------------------------------------------- the rows of a proof
-- how far the row b must move to the right so that its tensors move least on the whole: by the
-- median of what each of them wants, and the tensor further left decides between two of these
local function move(a, b, pairs)
  local want = {}
  for i, p in ipairs(pairs) do want[i] = { by = a[p[1]] - b[p[2]], x = a[p[1]] } end
  table.sort(want, function(p, q) return p.by < q.by or p.by == q.by and p.x < q.x end)
  local low, high = want[(#want + 1) // 2], want[#want // 2 + 1]
  return not low and 0 or low.x <= high.x and low.by or high.by
end

-- The shift of every row of a proof, so that a step moves the tensors on its two sides as little as it can;
-- the least one is 0.
--   row    .x[id]   how far the tensor from the cell with this id stands behind the left end of
--                   the row; no .x if the row is not a single picture
--   kept   for every step the pairs of  Change.kept , or false
function Change.shifts(rows, kept)
  local shifts, least = { 0 }, 0
  for k = 2, #rows do
    local a, b, pairs = rows[k - 1].x, rows[k].x, kept[k - 1]
    shifts[k] = shifts[k - 1] + (a and b and pairs and move(a, b, pairs) or 0)
    least = math.min(least, shifts[k])
  end
  for k, x in ipairs(shifts) do shifts[k] = x - least end
  return shifts
end

return Change
