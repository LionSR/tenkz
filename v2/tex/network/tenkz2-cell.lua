-- tenkz2, cells: one cell becomes one tensor, one piece of wire or one remark.
--
--   node   .kind             tensor, wire, text or mark
--          .text .label      what is written, and the same as a list of tokens
--          .type             its declaration, for tensors and remarks
--          .lo .hi .boxes    the sites it covers, and the parts of a union
--          .wide .tall       how many columns and rows
--          .grain            how many of them are one site of its own lattice
--          .single           it is one site of a coarser lattice
--          .legs             see space
--          .pairs .crossed   of a wire: the legs that are the two ends of one line; its lines cross
--          .dots .perm .curved   it is dots, a permutation, lines that are bent
--          .cup .bend        the side on which a cup is closed; a matrix that stands there has  .text
--          .centred .trace   words of its options:  mid  between two rows,  trace  joins up and down
--          .floating         it stands on a wire, and takes no room in a row
--          .time             of the picture, see time
--          .arches           on how many of its sides wires come back to where they came from
--          .look             words that are said about it, see world;  .said  who says them, see theme
--          .asked            legs named in the cell:  up=i  is  { dir = 'up', value = 'i' }
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Theme = require_tenkz 'theme'
local Time = require_tenkz 'time'
local Space = require_tenkz 'space'
local Read = require_tenkz 'read'
local Cell = {}

-- ---------------------------------------------------------------- wires
-- A wire cell is a pairing of its own legs and has no other meaning.  above and below are
-- directions of the rows, so the same signs serve side and top views.
local WIRE = {
  ['-'] = { { 'left', 'right' } },
  ['|'] = { { 'above', 'below' } },
  ['+'] = { { 'left', 'right' }, { 'above', 'below' } },
  ['\\ulcorner'] = { { 'right', 'below' } },
  ['\\urcorner'] = { { 'left', 'below' } },
  ['\\llcorner'] = { { 'right', 'above' } },
  ['\\lrcorner'] = { { 'left', 'above' } },
  ['\\cap'] = { { 'below', 'below' }, wide = 2 },
  ['\\cup'] = { { 'above', 'above' }, wide = 2 },
  ['\\asymp'] = { { 'above', 'above' }, { 'below', 'below' }, wide = 2 },
  ['\\cdots'] = { { 'left', 'right' }, dots = true },
  ['\\dots'] = { { 'left', 'right' }, dots = true },
  ['\\vdots'] = { { 'above', 'below' }, dots = true },
}

-- perm={2,3,1}  sends the first wire to the second place, ...;  in the plane of a row with  tall
local function permutation(text, sideways)
  local perm = {}
  for i, x in ipairs(S.list(text)) do
    perm[i] = tonumber(x) or S.fail('perm=%s is not a permutation', text)
  end
  return { perm = perm, sideways = sideways, wide = sideways and 1 or #perm, tall = sideways and #perm }
end

-- left-up, right-down  is a list of pairs of sides
function Cell.pairing(key, text)
  local out = {}
  for i, x in ipairs(S.list(text)) do
    local a, b = x:match '^%s*(%a+)%s*%-%s*(%a+)%s*$'
    if not a then S.fail('%s=%s is not a list of pairs like  left-up', key, text) end
    out[i] = { a, b }
  end
  return out
end

-- wires={left-up, right-down}  is any pairing of the sides, as curves that need not meet
local function wires(text)
  local wire = Cell.pairing('wires', text)
  wire.curved = true
  return wire
end

-- the options of a cell with those of its type in place of the name, and whether it names one
local function options_of(net, cell)
  local out, typed = {}, false
  for _, o in ipairs(cell.mods) do
    local type = not o.value and net.world.types[o.key]
    typed = typed or type
    for _, given in ipairs(type and type.look or { o }) do out[#out + 1] = given end
  end
  return out, typed
end

local function wire_of(net, cell)
  local options, typed = options_of(net, cell)
  local sideways
  for _, o in ipairs(options) do sideways = sideways or o.key == 'tall' end
  for _, o in ipairs(options) do
    if o.key == 'perm' then return permutation(o.value, sideways)
    elseif o.key == 'wires' then return wires(o.value) end
  end
  if typed then return end                         -- a tensor that is called  +
  if cell.text == '\\times' and net.scope == '' then return permutation('2,1', sideways) end
  return WIRE[cell.text]
end

-- A ( that is not closed bends the wire on the left, a ) that is not opened on the right.  A matrix may stand
-- there, and its name may have parentheses of its own:  (f(x)
local function cup_of(text)
  local _, opened = text:gsub('%(', '')
  local _, closed = text:gsub('%)', '')
  if opened == closed + 1 and text:sub(1, 1) == '(' then return 'left', S.trim(text:sub(2)) end
  if closed == opened + 1 and text:sub(-1) == ')' then return 'right', S.trim(text:sub(1, -2)) end
end

-- ---------------------------------------------------------------- types
-- Does a type only write its text, as a remark or beside a wire?
local function only_writes(w, kind)
  return W.value_of(w, kind, 'remark') ~= nil or W.value_of(w, kind, 'shape') == 'plain'
end

-- The type of a cell and the options that belong to its name;  false  if it is not the thing of this name:
-- with  \tndeclare{a}{mps, gray}  the text of  a : note  or  a : qubit  is no tensor.
function Cell.kind(net, cell)
  local w, text = net.world, cell.text
  local usual = cell.rim and 'end' or net.type or 'matrix'      -- what closes a leg has one
  local own = W.named(w, net.scope, text, usual) or {}
  if S.is_vector(text) then own = w.names[''][S.key { 'end' }] or own; usual = 'end'
  elseif S.is_words(text) then usual = cell.area and 'note' or 'text'
  elseif cell.corners then usual = 'face' end
  local declared = W.type_of(w, own)
  local writes = only_writes(w, declared)
  local kind = W.type_of(w, cell.mods) or (writes or not cell.corners) and declared or usual
  if only_writes(w, kind) and not writes then return kind, false end
  return kind, own
end

-- can the cell have a leg to the left (right)?
local function has_side(net, cell, side)
  local wire, found = WIRE[cell.text], false
  if wire then
    for _, p in ipairs(wire) do found = found or p[1] == side or p[2] == side end
    return found
  elseif cup_of(cell.text) then return cup_of(cell.text) ~= side end
  local t = net.world.types[Cell.kind(net, cell)]
  for _, p in ipairs(t and t.ports or {}) do for _, d in ipairs(p.alt) do
    found = found or net.time:word(d) == side
  end end
  for _, o in ipairs(cell.mods) do if net.time:word(o.key) == side then found = o.value ~= 'none' end end
  return found
end

-- a cup reaches down to the next row in which the cell beside it can have a leg to it
local function height_of_cup(net, cell, side)
  if cell.site then return 2 end
  local grid = net.grid
  local beside = side == 'left' and cell.col + (cell.grain or Space.SITE)[1] or cell.col - 1
  for row = cell.row + 1, #grid do
    if grid[row][cell.col] and grid[row][cell.col].text ~= '' then break end
    local c = grid[row][beside]
    if c and c.text ~= '' and has_side(net, c, side) then return row - cell.row + 1 end
  end
  return 2
end

-- coarse=2  makes the tensor a site of a coarser lattice; its size was given in these sites
local function coarsen(net, n)
  n.grain = Read.grain(n.look.coarse, net.V == 2, net.env) or n.cell.grain or Space.SITE
  n.single = n.grain[1] * n.grain[2] > 1 and n.wide == 1 and n.tall == 1 and not n.cell.area
  n.wide = n.wide * n.grain[1]
  if not n.cup then n.tall = n.tall * n.grain[2] end
end

-- ---------------------------------------------------------------- reading
local CROSSED = { over = true, under = true }      -- which one of its wires is above
local function read_wire(net, n, cell, wire, side)
  local mods = {}
  for _, o in ipairs((options_of(net, cell))) do
    if o.key ~= 'perm' and o.key ~= 'wires' then mods[#mods + 1] = o end
  end
  n.kind, n.wire, n.cup, n.words, n.untyped = 'wire', wire, side, CROSSED, true
  n.wide = wire and wire.wide or 1
  if side then n.tall = height_of_cup(net, cell, side) end
  W.apply(net.world, n, mods, true)
  n.tall = wire and wire.tall or n.tall
  coarsen(net, n)
end

local NO_LOOKS, RIGHT = Theme.blank(), Time.new('right', 3)
-- Gives a thing of this type the options of its type, those of its name and its own.  What the theme adds is
-- a matter of the picture.
function Cell.dress(net, n, kind, own, mods)
  n.said = { kind = kind, own = own, mods = mods }
  return Theme.dress(net.world, n, n.said, net.looks or NO_LOOKS)
end

-- What is said about a cell that is not read yet: a thing with  .type .look .wide  as a tensor of it would
-- have.  Where there is no network yet,  net  is  { world =, scope =, type = } .
function Cell.said(net, cell)
  local kind, own = Cell.kind(net, cell)
  local n = { text = cell.text, time = net.time or RIGHT, look = {}, sty = {}, asked = {} }
  n.type = Cell.dress(net, n, kind, own, cell.mods)
  return n
end

-- legs=none  takes the legs of its type from a tensor; it keeps those that are written, and wires
-- give it more.
local NO_LEGS = { ports = {}, poses = 1 }
local function take_legs(n, legs)
  if not legs then return end
  if legs ~= 'none' then S.fail('legs=%s  is not  legs=none ; a leg is a word:  A : left', legs) end
  n.type, n.look.auto = NO_LEGS, nil
end

local function read_tensor(net, n, cell)
  local kind, own = Cell.kind(net, cell)
  n.type = Cell.dress(net, n, kind, own, cell.mods)
  take_legs(n, n.look.legs or net.opt.legs)
  coarsen(net, n)
  -- Words in a cell of the matrix, or with a name, take room like a tensor; with legs or a
  -- shape they are one.
  local words = n.look.remark == 'text' and (not cell.free or n.look.name)
  if words then
    if #n.asked == 0 and not n.look.shape and not S.is_vector(n.text) then n.kind = 'text' end
    n.look.remark = nil
  elseif n.look.remark then n.kind = 'remark' end
end

-- A matrix on a cup is one like every other, but its legs are those of the cup.
local function read_on_cup(net, n, cell, side, text)
  if S.is_vector(text) then S.fail('%s  has one leg, but a bent wire has two ends', text) end
  local kind, own = Cell.kind({ world = net.world, scope = net.scope }, { text = text, mods = cell.mods })
  n.text, n.cup, n.tall = text, side, height_of_cup(net, cell, side)
  Cell.dress(net, n, kind, own, cell.mods)
  coarsen(net, n)
end

-- what a cell says; its place is found by  Cell.place
function Cell.read(net, cell)
  local n = {
    kind = 'tensor', id = cell.id, text = cell.text, cell = cell, V = net.V, time = net.time,
    wide = 1, tall = 1, legs = {}, asked = {}, look = {}, sty = {}, copied = cell.copied,
  }
  local wire, side, inner = wire_of(net, cell), cup_of(cell.text)
  if side and inner ~= '' then read_on_cup(net, n, cell, side, inner)
  elseif wire or side then read_wire(net, n, cell, wire, side)
  else read_tensor(net, n, cell) end
  if n.kind == 'tensor' then n.label = S.label(n.text) end
  return n
end

-- ---------------------------------------------------------------- places
-- rows count upwards from 1, like coordinates;  `rows' is their number
function Cell.place(net, n, rows)
  local cell, V = n.cell, net.V
  if n.kind == 'remark' and (cell.area or cell.corners) then return end          -- see remark
  if cell.area then
    n.boxes = {}
    for i, part in ipairs(cell.area) do
      local p, q = part[1], part[2] or part[1]
      if type(p) == 'string' or type(q) == 'string' then
        S.fail('a tensor stands on sites, not on  %s', type(p) == 'string' and p or q)
      end
      n.boxes[i] = Space.box(Space.block(p, V).lo, Space.block(q, V).hi)
    end
    local all = Space.hull(n.boxes)
    n.lo, n.hi = all.lo, all.hi
    return
  end
  if cell.site then
    n.lo = Space.block(cell.site, V).lo
    if cell.hangs then n.lo[V] = n.lo[V] + 1 - n.tall end                        -- it was a cell of a row
  else
    n.lo = Space.site({ cell.col, rows + 2 - cell.row - n.tall }, V)
    n.matrix = true
  end
  n.hi = Space.copy(n.lo)
  n.hi[1], n.hi[V] = n.hi[1] + (n.wide - 1), n.hi[V] + (n.tall - 1)
end

-- ---------------------------------------------------------------- legs of wires
-- wires from the first leg of a side to its last one, from the second to the last but one, ...
local function arch(n, legs)
  if #legs % 2 ~= 0 then S.fail('an even number of columns is needed for %s', n.text) end
  for i = 1, #legs / 2 do n.pairs[#n.pairs + 1] = { legs[i], legs[#legs + 1 - i] } end
  n.arches = (n.arches or 0) + 1
end

-- a cell that is a wire has a leg on every side that  .wire  names, and  .pairs  of them are joined
function Cell.wire_legs(net, n)
  local up, down = net.V == 2 and 'back' or 'up', net.V == 2 and 'front' or 'down'
  local word = { above = up, up = up, below = down, down = down }
  local function legs(name)
    local side = word[name] or name
    local way = Space.direction(side, net.V)
    local list = (n.cup and Space.ends or Space.face)(n, name, way, '*')
    return Space.attach(n, list, side)
  end
  n.pairs = {}
  if n.cup then
    n.bend = n.cup
    local side = Space.OPPOSITE[n.cup]
    local l = legs(side)
    if n.kind == 'wire' then n.pairs[1] = { l[1], l[2] }; return end
    l[1].index, l[2].index = 1, 1                  -- a matrix is read along the upper row
    l[1].port, l[2].port = side, n.cup
  elseif n.wire.perm then
    local a = legs(n.wire.sideways and 'left' or 'above')
    local b = legs(n.wire.sideways and 'right' or 'below')
    n.perm = true
    for i, j in ipairs(n.wire.perm) do n.pairs[i] = { a[i], b[j] } end
  else
    n.dots, n.curved = n.wire.dots, n.wire.curved
    for _, p in ipairs(n.wire) do
      local a = legs(p[1])
      if p[1] == p[2] then arch(n, a)
      else for i, l in ipairs(legs(p[2])) do n.pairs[#n.pairs + 1] = { a[i], l } end end
    end
  end
  n.crossed = #n.pairs > 1
end

return Cell
