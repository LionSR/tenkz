-- tenkz2, the network: the text of a picture becomes tensors with contracted legs.
--
--   net   .nodes .remarks    tensors and wire cells; remarks and faces       (see cell)
--         .lines             lines of the text that a module has to read
--         .drawn             wires and strings that were drawn on purpose         (see line)
--         .crossings         where one wire passes over another                   (see cross)
--         .veiled            a tensor over which a line passes, if there is one
--         .divided           wires with tensors on them, { .from .to and stops .tensor .near .far }
--         .traced            the axes along which the picture is closed by loops
--         .periodic          the axes along which its ends are neighbours, these and others
--         .opt .st           options of the picture; numbers and styles of its theme
--         .V                 the axis of the rows: 3 seen from the side, 2 from above
--         .names .wires      tensors, and legs of wires, with a name of their own
--         .labelled          legs of the wires with a label
--         .open .signature   the open legs in order, and what a proof compares
--
-- Modules take part at four stages, through  N.hook(stage, f)  with  f(net) :
--   read   the text is a list of cells, the second argument of f: put others in their place
--   join   tensors have their legs, nothing is contracted: add legs and wires
--   cross  everything is contracted: put tensors on wires
--   done   everything is contracted: read off a meaning
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local Read = require_tenkz 'read'
local W = require_tenkz 'world'
local Spell = require_tenkz 'spell'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local Way = require_tenkz 'way'
local Line = require_tenkz 'line'
local Cross = require_tenkz 'cross'
local Language = require_tenkz 'language'
local N = {}

local hooks = { read = {}, join = {}, cross = {}, done = {} }
function N.hook(stage, f)
  table.insert(hooks[stage] or S.fail('there is no stage  %s', stage), f)
end
local function run(stage, net, cells)
  for _, f in ipairs(hooks[stage]) do f(net, cells) end
end

-- ---------------------------------------------------------------- options of a picture
local PICTURE = {}
for word in ([[plane type shape scope empty trace periodic closed flat rowgap shear axis layer
  view map turn unit draw theme title caption let
  change coarse]]):gmatch('%a+') do PICTURE[word] = true end
N.PICTURE = PICTURE

local function new(world, options)
  local net = { world = world, opt = {}, nodes = {}, remarks = {}, drawn = {}, divided = {} }
  net.names, net.wires, net.labelled = {}, {}, {}
  local given, all = S.options(options), {}
  for _, o in ipairs(given) do if o.key == 'theme' then net.opt.theme = o.value end end
  net.st = W.theme(world, net.opt.theme or world.theme or 'soft')
  local function set(list)
    for _, o in ipairs(list) do
      local layout = not o.value and world.layouts[o.key]
      if layout then set(layout)
      else
        local known = o.style or PICTURE[o.key] or net.st[o.key] or W.DIR[o.key]
        if not known then Spell.fail('option of a picture', o.key, world.layouts, PICTURE, net.st, W.DIR) end
        if not o.style then net.opt[o.key] = o.value or true end
        all[#all + 1] = o
      end
    end
  end
  set(world.options)
  set(given)
  for _, o in ipairs(all) do if o.style or net.st[o.key] then W.setting(world, net.st, o) end end
  net.V = net.opt.plane == 'xy' and 2 or 3
  net.traced, net.periodic = {}, {}
  local axis, trace = { x = 1, y = net.V, z = 3 }, net.opt.trace
  for a in (trace == true and 'x' or trace or ''):gmatch '[xyz]' do
    net.traced[axis[a]], net.periodic[axis[a]] = true, true
  end
  for a in (net.opt.periodic or ''):gmatch '[xyz]' do net.periodic[axis[a]] = true end
  net.type, net.scope = net.opt.type, net.opt.scope or ''
  if net.opt.let then net.env = Number.define(net.opt.let) end
  return net
end

-- ---------------------------------------------------------------- cells
local function says_something(cell)
  return cell.text ~= '' or cell.free or #cell.mods > 0
end

-- On one place stands one tensor or text: rather one that is written for that place than one of a
-- \for or of an area, and of two repeated ones the later one.
local function one_on_each_place(list)
  local on, gone, out = {}, {}, {}
  for _, n in ipairs(list) do
    if n.lo and (n.kind ~= 'remark' and #(n.boxes or {}) < 2 or n.look.remark == 'text') then
      local p, q = n.lo, n.hi
      local key = ('%.3f %.3f %.3f %.3f %.3f %.3f'):format(p[1], p[2], p[3], q[1], q[2], q[3])
      local other = on[key]
      if other and not n.cell.repeated and not other.cell.repeated and n.kind == other.kind then
        S.fail('%s  and  %s  stand on the same place', other.text, n.text)
      elseif other and n.cell.repeated and not other.cell.repeated then gone[n] = true
      else
        if other and other.cell.repeated then gone[other] = true end
        on[key] = n
      end
    end
  end
  for _, n in ipairs(list) do if not gone[n] then out[#out + 1] = n end end
  return out
end

local function settle(net, n, rows, taken)
  if n.kind == 'remark' then net.remarks[#net.remarks + 1] = n; return end
  n.middle = Space.middle(n)
  if n.wire or n.cup then
    Cell.wire_legs(net, n)
    Ports.ask(n)
  end
  net.nodes[#net.nodes + 1] = n
  if n.look.name then net.names[Refer.key(n.look.name)] = n end
  if not n.matrix then return end
  for x = n.lo[1], n.hi[1] do for v = n.lo[net.V], n.hi[net.V] do
    if taken[x .. ',' .. v] then S.fail('cell (row %d, column %d) is covered twice', rows + 1 - v, x) end
    taken[x .. ',' .. v] = n
  end end
end

-- the matrix as rows of cells, for those that look at their neighbours
local function grid_of(cells)
  local grid = {}
  for r = 1, cells.rows do grid[r] = {} end
  for _, c in ipairs(cells) do if not c.free then
    local wide, tall = table.unpack(c.grain or Space.SITE)
    for r = c.row, c.row + tall - 1 do for x = c.col, c.col + wide - 1 do grid[r][x] = c end end
  end end
  return grid
end

-- [ ... ]_{text}  in consecutive rows and equal columns is one remark
local function brackets(net, cells, rows)
  local list, merged = {}, {}
  for _, c in ipairs(cells) do
    local b = c.bracket
    if b and b.close then
      local wide, tall = table.unpack(c.grain or Space.SITE)
      local top = rows + 1 - c.row
      list[#list + 1] = { type = b.type, note = b.close, top = top, low = top - tall + 1,
                          x1 = wide * (b.first - 1) + 1, x2 = c.col + wide - 1 }
    end
  end
  table.sort(list, function(a, b) return Space.precedes({ a.x1, a.x2, -a.top }, { b.x1, b.x2, -b.top }) end)
  for _, b in ipairs(list) do
    local above = merged[#merged] or {}
    local goes_on = above.type == b.type and above.x1 == b.x1 and above.x2 == b.x2
    if goes_on and above.low == b.top + 1 then
      above.low = b.low
      if b.note ~= '' then above.note = b.note end
    else merged[#merged + 1] = b end
  end
  for _, b in ipairs(merged) do
    local n = Cell.read(net, { text = S.unbrace(b.note:sub(2)), mods = { { key = b.type } } })
    n.lo, n.hi = Space.site({ b.x1, b.low }, net.V), Space.site({ b.x2, b.top }, net.V)
    n.look.label = b.note:sub(1, 1) == '^' and 'above' or 'below'
    net.remarks[#net.remarks + 1] = n
  end
end

-- With  empty=-  the wires of a row run on through cells that say nothing: from a cell with a
-- leg to the right, and toward the first one if it has a leg to the left.  A vector between
-- other cells begins a wire if it is a ket and ends one if it is a bra.
local function runs_on(net, taken, x, v, cols)
  local function nearest(from, to, step, side)
    for k = from, to, step do
      local n = taken[k .. ',' .. v]
      if n and S.is_vector(n.text) and not n.look[side] then
        return k == 1 or k == cols or (n.text:find '\\rangle' and 'right' or 'left') == side
      elseif n then return Cell.has_side(net, n.cell, side) end
    end
  end
  local left = nearest(x - 1, 1, -1, 'right')
  if left ~= nil then return left end
  return nearest(x + 1, cols, 1, 'left') ~= false
end

local function fill_empty(net, taken, rows, cols)
  local list = {}
  for r = 1, rows do for x = 1, cols do
    local v = rows + 1 - r
    if not taken[x .. ',' .. v] and runs_on(net, taken, x, v, cols) then
      list[#list + 1] = Cell.read(net, { text = net.opt.empty, mods = {}, row = r, col = x })
    end
  end end
  for _, n in ipairs(list) do
    Cell.place(net, n, rows)
    settle(net, n, rows, taken)
  end
end

local function read_cells(net, cells)
  net.grid = grid_of(cells)
  local list, taken, rows = {}, {}, cells.rows
  for _, c in ipairs(cells) do if says_something(c) then
    local n = Cell.read(net, c)
    list[#list + 1] = n
    if not c.free then rows = math.max(rows, c.row + n.tall - 1) end
  end end
  for _, n in ipairs(list) do Cell.place(net, n, rows) end
  for _, n in ipairs(one_on_each_place(list)) do settle(net, n, rows, taken) end
  if net.opt.empty then fill_empty(net, taken, rows, cells.cols) end
  brackets(net, cells, rows)
end

-- ---------------------------------------------------------------- contraction
-- a tensor with  trace  is joined to itself
local function loops(net)
  for _, n in ipairs(net.nodes) do if n.trace then
    local by = {}
    for _, l in ipairs(n.legs) do by[l.word] = by[l.word] or l end
    local l, m = by.up, by.down
    if not (l and m) then l, m = by.left, by.right end
    if l and m then Space.join(l, m); l.routed, m.routed = true, true end
  end end
end

-- the two ends  @x  are one wire
local function ties(net)
  local seen = {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.tie then
    local m = seen[l.tie]
    if m == 'closed' then S.fail('the wire  %s  has more than two ends', l.tie)
    elseif m then
      Space.join(l, m)
      l.routed, m.routed, seen[l.tie] = true, true, 'closed'
    else seen[l.tie] = l end
  end end end
  for name, l in pairs(seen) do if l ~= 'closed' then S.fail('the wire  %s  has only one end', name) end end
end

-- trace, trace=y, periodic=xy:  the last tensors are joined to the first ones; y is the axis of
-- the rows.  A trace is drawn as a loop, a periodic wire as two ends.
local function periodic(net)
  if #net.nodes == 0 then return end
  for a = 1, 3 do if net.periodic[a] then Space.wrap(net, a) end end
end

-- ---------------------------------------------------------------- open legs
-- What continues at the dots is not an end.
local function goes_on(dots, l)
  for _, n in ipairs(dots) do if Space.covers(n, Space.ahead(l)) then return true end end
  return false
end

local function open_legs(net)
  local open, dots = {}, {}
  for _, n in ipairs(net.nodes) do if n.dots then dots[#dots + 1] = n end end
  for _, n in ipairs(net.nodes) do if not n.dots then for _, l in ipairs(n.legs) do
    if not l.to and l.outer ~= true then
      l.hidden = goes_on(dots, l) or nil
      if not l.hidden then open[#open + 1] = l end
    end
  end end end
  return open
end

local SIDE = { left = 1, right = 2, up = 3, down = 4, back = 5, front = 6, start = 7, ['end'] = 8 }
local CLOSED = { left = true, right = true, back = true, front = true }

-- side by side; on the left and right from top to bottom, elsewhere from left to right
local function rank(net, l)
  local whole, V = l.on and l.on.from or l, net.V  -- whatever stands on the wire
  local p = whole.way and Way.far(whole) or Space.place(whole)
  if l.side == 'left' or l.side == 'right' then return { -p[V], -p[5 - V], p[1], l.order or 0 } end
  return { V == 2 and -p[2] or 0, p[1], p[2], p[3], l.order or 0 }
end

function N.boundary(net)
  local open, count, signature = open_legs(net), {}, {}
  for _, l in ipairs(open) do
    l.side = type(l.outer) == 'string' and l.outer or l.word or 'other'
    l.rank = rank(net, l)
  end
  table.sort(open, function(l, m)
    if l.side == m.side then return Space.precedes(l.rank, m.rank) end
    local p, q = SIDE[l.side] or 9, SIDE[m.side] or 9
    if p ~= q then return p < q end
    return l.side < m.side
  end)
  net.open = {}
  for _, l in ipairs(open) do
    local bare = net.opt.closed and CLOSED[l.side] or net.opt[l.side] == 'none'
    if bare and not l.outer then l.hidden = true
    else
      count[l.side] = (count[l.side] or 0) + 1
      l.number = count[l.side]
      local texts = net.opt[l.side]                -- left={i,j} names the open legs of a side
      local text = type(texts) == 'string' and S.list(texts)[l.number]
      if text and not l.label then Ports.write(l, text) end
      net.open[#net.open + 1] = l
    end
  end
  for side, n in pairs(count) do signature[#signature + 1] = side .. ' ' .. n end
  table.sort(signature)
  net.signature = table.concat(signature, ', ')
end

-- ---------------------------------------------------------------- the passes in order
-- a picture is what stands in the source, see source
function N.elaborate(world, picture, copies)
  local options, body = Language.translate(world, picture)
  local net = new(world, options)
  local cells = Read.cells(body, { copies = copies, words = world.words, env = net.env,
                                   coarse = net.opt.coarse, plane = net.V == 2 })
  run('read', net, cells)
  read_cells(net, cells)
  Ports.choose(net)
  Ports.touch(net)
  Refer.faces(net)
  Line.wires(net, cells.wires)
  net.lines = cells.lines
  run('join', net)
  loops(net)
  ties(net)
  Space.contract(net)
  run('cross', net)
  periodic(net)
  Cross.find(net)
  Refer.targets(net)
  Line.name_ends(net)
  run('done', net)
  N.boundary(net)
  net.unanswered = Ports.unanswered(net)
  return net
end

return N
