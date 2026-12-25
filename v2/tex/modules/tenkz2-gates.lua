-- tenkz2, gates: \gates{ H(a); \bullet(a) \oplus(b) \\ \meter(a) } , operations in the order of time.
-- Every operation goes into the first column that has room for it, and the columns are the text of a
-- circuit.
--
--   cell       .head .on      the cell without its place, and the rows that it is on
--              .controls      it is joined to the others:  true , or  'equal'  like one end of a swap
--              .ket .bra .measures    what kind of cell it is
--              .bit           the key of the bit that it writes:  \meter : bit=c
--              .bits          the keys of those that it waits for:  X^{c}
--   operation  its cells, from top to bottom
--   wire       .name          the cell at its beginning
--              .free          the first column that is free
--              [column]       the text of its cells
--              .passed        { [column] = true } where a gate on other wires stands over it
--              .last          the column of the last one;  .measured .closed  say what it was
--              .bit           the bit that is on it since it was measured
--   gates      its wires
--              .row[key]      the row of the wire with this name
--              .across        the word for a gate on several of them:  tall  or  wide
--              .taken[column][row]    does something stand or pass there?
--              .bit_called[key]       itself, if a bit has this name
--              .written[bit] .used[bit]    the columns of its last meter, and of the last cell with it
local S = require_tenkz 'syntax'
local Read = require_tenkz 'read'
local Cell = require_tenkz 'cell'
local Language = require_tenkz 'language'
local Set = require_tenkz 'gateset'
local Gates = {}
Gates.__index = Gates

-- ---------------------------------------------------------------- wires
local function key_of(name) return S.key(S.label(name)) end

function Gates:add_wire(text)
  local head = Read.head(text)
  local wire = { name = head, free = 2, last = 1, passed = {} }
  self[#self + 1], self.row[key_of(head.text)] = wire, #self + 1
  return #self
end

-- the names in  a,b  or  1..4
local function names_in(text)
  local out = {}
  for _, name in ipairs(S.list(text)) do
    local a, b = name:match '^(%d+)%s*%.%.%s*(%d+)$'
    if a then for k = tonumber(a), tonumber(b) do out[#out + 1] = tostring(k) end
    else out[#out + 1] = name end
  end
  return out
end

function Gates:rows(names)
  local out = {}
  for k, name in ipairs(names_in(names)) do
    out[k] = self.row[key_of(name)] or S.fail('there is no wire  %s  among  wires={...}', name)
  end
  return out
end

-- ---------------------------------------------------------------- operations
-- what the declarations say about a cell
function Gates:look(cell)
  local said = Cell.said(self.scope, cell.head)
  cell.controls = said.look.controls ~= 'none' and said.look.controls
  cell.bit = said.look.bit and key_of(said.look.bit)
  cell.measures = said.type.name == 'measurement'
  cell.bits = select(2, Set.power(cell.head.text, self.bit_called))
  if cell.bit then self.bit_called[cell.bit] = cell.bit end
  if S.is_vector(cell.head.text) then
    cell[cell.head.text:sub(1, 1) == '|' and 'ket' or 'bra'] = true
  end
end

function Gates:cell(text, names)
  local cell = { head = Read.head(S.trim(text)), on = self:rows(names) }
  for k = 2, #cell.on do
    if cell.on[k] <= cell.on[k - 1] then
      S.fail('the wires  %s  are not in the order of the picture; write  U[1](a) U[2](b)  for  U(a,b)', names)
    end
  end
  self:look(cell)
  return cell
end

-- The cells of an operation as  { text, wires } .  The last bracket before the next cell holds the wires:
-- R_z(\theta)(a) ,  R_z(\theta)^{c}(a) .
local function cells_of(s)
  local cells, i, from = {}, 1, 1
  while i <= #s do
    local t, j = S.token(s, i)
    if t == '(' then
      local names, behind = S.bracket(s, i)
      if s:sub(from, i - 1):find '%S' and not s:find('^%s*[(^]', behind) then
        cells[#cells + 1], from = { s:sub(from, i - 1), names }, behind
      end
      j = behind
    end
    i = j
  end
  if s:find('%S', from) then S.fail('%s  is on no wire; write  H(a)', S.trim(s:sub(from))) end
  return cells
end

function Gates:operation(list)
  local cells = {}
  for k, c in ipairs(list) do cells[k] = self:cell(c[1], c[2]) end
  table.sort(cells, function(a, b) return a.on[1] < b.on[1] end)
  for k = 2, #cells do
    local a, b = cells[k - 1], cells[k]
    if b.on[1] == a.on[#a.on] then
      S.fail('%s  and  %s  are one operation on the same wire', a.head.text, b.head.text)
    elseif b.on[1] < a.on[#a.on] then
      S.fail('%s  stands on a wire of  %s ; write  U[1](a) U[2](c)  for  U(a,c)', b.head.text, a.head.text)
    end
  end
  return cells
end

-- ---------------------------------------------------------------- lines between the cells
local function join(a, b) a.link = b.on[1] - a.on[1] end

-- the cells one after the other
local function chain(cells)
  for k = 2, #cells do join(cells[k - 1], cells[k]) end
  local last = cells[#cells]
  if last and last.controls then last.link = 'none' end
end

-- A control is joined to the nearest gate, or if there are only controls to the next one.
local function link(cells)
  local gates, controls = {}, {}
  for _, c in ipairs(cells) do table.insert(c.controls == true and controls or gates, c) end
  chain(gates)
  if #gates == 0 then return chain(controls) end
  for _, c in ipairs(controls) do
    local best
    for _, g in ipairs(gates) do
      if not best or math.abs(g.on[1] - c.on[1]) < math.abs(best.on[1] - c.on[1]) then best = g end
    end
    join(c, best)
  end
end

-- ---------------------------------------------------------------- columns
-- The bits that a cell reads.  They were written before, and are written over only later.
function Gates:bits_of(cell)
  local out = { table.unpack(cell.bits or {}) }
  if cell.controls then out[#out + 1] = self[cell.on[1]].bit end
  return out
end

-- the first column from  t  on in which nothing stands or passes between the outer cells
function Gates:column(cells, t)
  local top, bottom = cells[1].on[1], 0
  for _, c in ipairs(cells) do
    bottom = math.max(bottom, c.on[#c.on])
    for _, row in ipairs(c.on) do t = math.max(t, self[row].free) end
    for _, bit in ipairs(self:bits_of(c)) do t = math.max(t, self.written[bit] + 1) end
    t = math.max(t, (self.used[c.bit] or 0) + 1)
  end
  local function room(column)
    for row = top, bottom do if self.taken[column] and self.taken[column][row] then return false end end
    return true
  end
  while not room(t) do t = t + 1 end
  self.taken[t] = self.taken[t] or {}
  for row = top, bottom do self.taken[t][row] = true end
  return t
end

local function write(cell, more)
  local text = cell.head.source
  for _, x in ipairs(more) do text = text .. ' : ' .. x end
  return text
end

-- the place between a wire that has ended and its new beginning
function Gates:interrupt(wire, column)
  if wire[wire.last] and wire.measured then wire[wire.last] = wire[wire.last] .. ' : out=none' end
  for t = wire.last + 1, column - 1 do if not wire.passed[t] then wire[t] = ': none' end end
end

-- how many wires a gate covers, and on which of them it has no legs, since it lets them pass
function Gates:legs(cell, column)
  local first, last, on, off = cell.on[1], cell.on[#cell.on], {}, {}
  for _, row in ipairs(cell.on) do on[row] = true end
  for row = first, last do if not on[row] then off[#off + 1] = row - first + 1 end end
  if #off == 0 then return #cell.on end
  for row = first + 1, last do self[row].passed[column] = true end
  off = table.concat(off, ',')
  return ('%d, in_{%s}=none, out_{%s}=none'):format(last - first + 1, off, off)
end

function Gates:put(cell, column)
  local more, row = {}, cell.on[1]
  local wire = self[row]
  if cell.link then more[1] = 'link=' .. cell.link end
  if #cell.on > 1 then more[#more + 1] = self.across .. '=' .. self:legs(cell, column) end
  if cell.ket and column > 1 then
    if wire.measured or wire.closed then self:interrupt(wire, column) else more[#more + 1] = 'op' end
  end
  wire[column] = write(cell, more)
  if cell.bit then self.written[cell.bit], self.used[cell.bit] = column, column end
  for _, bit in ipairs(self:bits_of(cell)) do self.used[bit] = math.max(self.used[bit], column) end
  for _, r in ipairs(cell.on) do
    local w = self[r]
    w.free, w.last, w.begun, w.closed = column + 1, column, true, cell.bra
    w.measured = cell.measures or w.measured and cell.controls or nil
    w.bit = cell.measures and cell.bit or w.measured and w.bit or nil
  end
end

function Gates:add(cells, from)
  if #cells == 0 then return end
  link(cells)
  local first = cells[1]
  local begins = #cells == 1 and first.ket and #first.on == 1 and not self[first.on[1]].begun
  self:put(first, begins and 1 or self:column(cells, from))
  for k = 2, #cells do self:put(cells[k], self[first.on[1]].last) end
end

-- ---------------------------------------------------------------- rows
-- the cells of a wire; behind its end there is nothing
function Gates:line(wire, width, named)
  if not wire[1] then wire[1] = named and wire.name.source .. ' : qubit' or '' end
  local ends = wire.closed or wire.measured
  if wire.measured then wire[wire.last] = wire[wire.last] .. ' : out=none' end
  for t = 1, width + 1 do wire[t] = wire[t] or ends and t > wire.last and ': none' or '' end
  return wire
end

-- The rows of the picture.  Its wires are rows if time runs to the right or to the left, else columns.
local BACKWARDS = { left = true, up = true }
function Gates:rows_of(width, time)
  local level, out = self.across == 'tall', {}
  local function at(t) return BACKWARDS[time] and width + 2 - t or t end
  for i = 1, level and #self or width + 1 do
    local row = {}
    for k = 1, level and width + 1 or #self do row[k] = level and self[i][at(k)] or self[k][at(i)] end
    out[i] = table.concat(row, ' & ')
  end
  return out
end

-- The operations of every moment, as cells_of gives them.
local function moments_of(lines)
  local out = {}
  for i, line in ipairs(lines) do
    out[i] = {}
    for _, s in ipairs(S.split(line, ';')) do if s:find '%S' then table.insert(out[i], cells_of(s)) end end
  end
  return out
end

-- The wires in the order in which they are named first, or by their numbers if they have some.
local function wires_of(moments)
  local out, seen, numbers = {}, {}, true
  for _, moment in ipairs(moments) do for _, cells in ipairs(moment) do for _, c in ipairs(cells) do
    for _, name in ipairs(names_in(c[2])) do if not seen[key_of(name)] then
      out[#out + 1], seen[key_of(name)] = name, true
      numbers = numbers and tonumber(name) ~= nil
    end end
  end end end
  if numbers then table.sort(out, function(a, b) return tonumber(a) < tonumber(b) end) end
  return out
end

local function read(lines, given, world, time)
  local self = setmetatable({ row = {}, taken = {}, bit_called = {}, written = {}, used = {},
                              across = (time == 'right' or time == 'left') and 'tall' or 'wide',
                              scope = { world = world, scope = 'circuit', type = 'op' } }, Gates)
  for _, name in ipairs(S.list(given.bits or '')) do
    local bit = key_of(name)
    self.bit_called[bit], self.written[bit], self.used[bit] = bit, 0, 0
  end
  local moments = moments_of(lines)
  for _, name in ipairs(given.wires and names_in(given.wires) or wires_of(moments)) do self:add_wire(name) end
  local from, width = 2, 1
  for _, moment in ipairs(moments) do
    for _, cells in ipairs(moment) do self:add(self:operation(cells), from) end
    for _, wire in ipairs(self) do width = math.max(width, wire.last) end
    from = width + 1
  end
  for _, wire in ipairs(self) do self:line(wire, width, given.names ~= 'none') end
  return self:rows_of(width, time), given.bits and 'bits={' .. given.bits .. '}'
end
Language.reader('gates', 'wires names bits', read, ';')
