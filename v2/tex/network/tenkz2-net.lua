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
--         .world .env        what the document declares; the variables of  let=
--         .opt .looks        options of the picture; what they say about its looks    (see options)
--         .V                 the axis of the rows: 3 seen from the side, 2 from above
--         .time              which way it is read, see time
--         .names .wires      tensors, and legs of wires, with a name of their own
--         .labelled          legs of the wires with a label
--         .open .signature   the open legs in order, and what a proof compares
--         .grid              .grid[row][column]  is the cell that covers this place
--         .unanswered        a text about legs that found no partner, for a warning
--         .leveled           the tensor that  axis=A  puts on the axis of the formula
--
-- Modules take part at four stages, through  N.hook(stage, f)  with  f(net) :
--   read   the text is a list of cells, the second argument of f: put others in their place
--   join   tensors have their legs, nothing is contracted: add legs and wires
--   cross  everything is contracted: put tensors on wires
--   done   everything is contracted: read off a meaning
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Ports = require_tenkz 'ports'
local Pose = require_tenkz 'pose'
local Neighbour = require_tenkz 'neighbour'
local Empty = require_tenkz 'empty'
local Refer = require_tenkz 'refer'
local Line = require_tenkz 'line'
local Remark = require_tenkz 'remark'
local Rim = require_tenkz 'rim'
local Cross = require_tenkz 'cross'
local Language = require_tenkz 'language'
local N = {}

local hooks = { read = {}, join = {}, cross = {}, done = {} }
-- f(net, cells)  is called at this stage, after those that were there before
function N.hook(stage, f)
  table.insert(hooks[stage] or S.fail('there is no stage  %s', stage), f)
end
local function run(stage, net, cells)
  for _, f in ipairs(hooks[stage]) do f(net, cells) end
end

-- ---------------------------------------------------------------- a new network
-- the axes that an option names
local function axes(net, word)
  local given, out = net.opt[word] or '', {}
  for a in given:gmatch '.' do out[a == 'x' and 1 or a == 'y' and net.V or 3] = true end
  return out
end

-- one with the options of a picture and nothing in it
local function new(world, given)
  local net = { world = world, opt = given.opt, looks = given.looks, V = given.V, time = given.time,
                env = given.env, nodes = {}, remarks = {}, drawn = {}, divided = {} }
  net.names, net.wires, net.labelled = {}, {}, {}
  net.traced, net.periodic = axes(net, 'trace'), axes(net, 'periodic')
  for a in pairs(net.traced) do net.periodic[a] = true end
  net.type, net.scope = net.opt.type, net.opt.scope or ''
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
      local key = Space.key(p) .. ' ' .. Space.key(q)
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

local function read_cells(net, cells)
  net.grid = grid_of(cells)
  local list, taken, rows = {}, {}, cells.rows
  for _, c in ipairs(cells) do if says_something(c) then
    local n = Cell.read(net, c)
    list[#list + 1] = n
    if not c.free then rows = math.max(rows, c.row + n.tall - 1) end
  end end
  local function put(nodes) for _, n in ipairs(nodes) do settle(net, n, rows, taken) end end
  for _, n in ipairs(list) do Cell.place(net, n, rows) end
  put(one_on_each_place(list))
  if net.opt.empty then
    local size, wires = { cells.cols, rows }, {}
    local matrix = cells.rows > 0 and Space.box(Space.site({ 1, 1 }, net.V), Space.site(size, net.V)) or nil
    for i, c in ipairs(Empty.cells(net, matrix)) do
      wires[i] = Cell.read(net, c)
      Cell.place(net, wires[i], rows)
    end
    put(wires)
  end
  Remark.brackets(net, cells, rows)
end

-- ---------------------------------------------------------------- contraction
-- a tensor with  trace  is joined to itself
local function loops(net)
  for _, n in ipairs(net.nodes) do if n.trace then
    local by = {}
    for _, l in ipairs(n.legs) do by[l.word] = by[l.word] or l end
    local l, m = by.up, by.down
    if not (l and m) then l, m = by.left, by.right end
    if l and m then Space.join(l, m, true) end
  end end
end

-- the two ends  @x  are one wire
local function ties(net)
  local seen = {}
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do if l.tie then
    local m = seen[l.tie]
    if m == 'closed' then S.fail('the wire  %s  has more than two ends', l.tie)
    elseif m then
      Space.join(l, m, true)
      seen[l.tie] = 'closed'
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

-- axis=A  names a tensor,  axis=2  and  axis=middle  do not
local function level(net)
  local who = net.opt.axis
  if not who or who == 'middle' or tonumber(who) then return end
  net.leveled = Refer.named(net, who) or S.fail('axis: there is no tensor  %s', who)
end

-- ---------------------------------------------------------------- the passes in order
-- a picture is what stands in the source, with the world in which it stands, see source
function N.elaborate(picture, copies)
  local given = Language.parse(picture.world, picture, copies)
  local net, cells = new(picture.world, given), given.cells
  run('read', net, cells)
  read_cells(net, cells)
  Pose.choose(net)
  Neighbour.legs(net)
  Remark.faces(net)
  Line.wires(net, cells.wires)
  net.lines = cells.lines
  run('join', net)
  loops(net)
  ties(net)
  Space.contract(net)
  Rim.close(net, cells.caps)
  run('cross', net)
  periodic(net)
  Cross.find(net)
  Remark.targets(net)
  Line.name_ends(net)
  Line.paint(net)
  level(net)
  run('done', net)
  Rim.name(net)
  net.unanswered = Neighbour.unanswered(net)
  return net
end

return N
