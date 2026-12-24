-- tenkz2, copies: what a word stands for, at other places.
--
--   \tndefine{\cell}{ A \at (0,0) \\ B \at (1,0) \\ \wire A, B }
--   \cell : red \at (0,0), (3,0)                two copies
--   \cell : name=p \at (0,2) \\ \wire p.A, C    a copy with a name, and a tensor in it
--
-- A copy is moved as a whole: the corner (1,1) of its rows, or the point (0,0) if it has no rows, comes
-- to the place.  The names in a copy are its own.  Its options go to everything in it, before what is
-- written there.  What two copies have in common, a tensor or a piece of a wire, is there once.
--
-- Names are replaced by places here, so that nothing behind the reader knows of copies.
--
--   cells   .names[key]     { text, place }  of the tensors in copies with a name:  p.A , p.q.A
--           .drawn[key]     the wires that copies have drawn, piece by piece
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Copy = {}

-- ---------------------------------------------------------------- references
-- f for every reference of a cell: a point or the name of something
local function change(cell, clauses, f)
  local function ranges(list)
    for _, r in ipairs(list or {}) do for k, item in ipairs(r) do r[k] = f(item) end end
  end
  ranges(cell.area); ranges(cell.corners); ranges(cell.path)
  for name in pairs(clauses) do ranges(cell[name]) end
  if cell.on then cell.on = f(cell.on) end
  if cell.site then cell.site = f(cell.site) end
end

local function key(name) return S.key(S.label(name)) end
local function write(p) return '(' .. table.concat(p, ',') .. ')' end

-- the reference with the places of these names;  A  becomes a point and  A.right , A--B  other texts
local function with_places(item, names)
  if type(item) == 'table' then return item end
  local function place_of(who) local n = names[key(who)]; return n and n.place end
  local whole, parts = place_of(item), {}
  if whole then
    whole = Space.copy(whole)
    whole.whole = true
    return whole
  end
  for i, part in ipairs(S.split(item, '--')) do
    part = S.trim(part)
    local who, word = part:match '^(.-)(%.%a+)$'
    if not who then who, word = part:match '^(.-)(%.%b())$' end
    local place = place_of(part)
    if place then word = '' else place = place_of(who or part) end
    parts[i] = place and write(place) .. (word or '') or part
  end
  return table.concat(parts, '--')
end

-- every name of a copy that is called gives way to its place
function Copy.settle(cells, clauses)
  if not next(cells.names) then return end
  local function f(item) return with_places(item, cells.names) end
  for _, list in ipairs { cells, cells.lines, cells.wires } do
    for _, cell in ipairs(list) do change(cell, clauses, f) end
  end
end

-- ---------------------------------------------------------------- one copy
-- the cells of rows as lines of their own
local function set_free(cells)
  for _, c in ipairs(cells) do if not c.free then
    if c.bracket then S.fail('a bracket in a copy is written  : region \\on') end
    c.site, c.hangs, c.free, c.row, c.col = { c.col, cells.rows + 1 - c.row }, true, true, nil, nil
  end end
end

-- the first site of a tensor, in sites of the finest lattice
local function first_site(p)
  local g = p.grain or Space.SITE
  return { g[1] * (p[1] - 1) + 1, g[2] * ((p[2] or 1) - 1) + 1, p[3] }
end

-- the places of the tensors by their names and labels; a label that is there twice calls nothing
local function names_of(cells)
  local names, labels = {}, {}
  for _, c in ipairs(cells) do if c.site then
    local name
    for _, o in ipairs(c.mods) do if o.key == 'name' then name = o.value end end
    if name then names[key(name)] = { text = name, place = first_site(c.site) }
    elseif c.text ~= '' then
      local k = key(c.text)
      labels[k] = labels[k] == nil and { text = c.text, place = first_site(c.site) } or false
    end
  end end
  for k, n in pairs(labels) do names[k] = names[k] or n or nil end
  for k, n in pairs(cells.names) do names[k] = n end
  return names
end

-- a point (x), (x, v) or (x, y, z) as three numbers; v counts along the axis V
local function in_space(p, V)
  if #p == 3 then return { p[1], p[2], p[3] } end
  local q = { p[1], 0, 0 }
  q[V] = p[2] or 1
  return q
end

-- p, moved by so many sites of the finest lattice along the three axes
local function moved(p, by, V)
  local g, q = p.grain or Space.SITE, in_space(p, V)
  for a = 1, 3 do q[a] = q[a] + by[a] / (a == 1 and g[1] or a == V and g[2] or 1) end
  local flat = #p < 3 and math.abs(by[5 - V]) < Space.EPS
  local out = flat and { q[1], q[V] } or q
  out.grain, out.whole = p.grain, p.whole
  return out
end

-- the options of a copy, and its name
local function options_of(mods)
  local rest, name = {}, nil
  for _, o in ipairs(mods) do
    if o.key == 'name' and not o.style then name = o.value else rest[#rest + 1] = o end
  end
  return rest, name
end

-- ---------------------------------------------------------------- wires of several copies
local function has(cell, word)
  for _, o in ipairs(cell.mods) do if o.key == word and o.value ~= 'none' then return true end end
  return false
end

-- one text for the ends of a wire or of a piece of it, whichever way it is read
local function both_ways(ends)
  local back = {}
  for i, e in ipairs(ends) do back[#ends + 1 - i] = e end
  local there, reversed = table.concat(ends, ', '), table.concat(back, ', ')
  return there < reversed and there or reversed
end

-- The stops of a wire, and whether it leads back to the first one.
local function stops_of(wire)
  local n = #wire.path
  local closed = wire.path[n][1] == 'cycle'
  return table.move(wire.path, 1, closed and n - 1 or n, 1, {}), closed
end

-- Stops as texts, nothing if one of them is no point.  A rectangle counts as one end.
local function ends_of(stops, V)
  local ends, points = {}, #stops > 1
  for i, r in ipairs(stops) do
    local corners = {}
    for k, p in ipairs(r) do
      if type(p) ~= 'table' then return nil end
      corners[k] = Space.key(in_space(p, V))
    end
    ends[i], points = table.concat(corners, ' .. '), points and #r == 1
  end
  return ends, points
end

-- the wire through these stops from the i-th on, k pieces long
local function part_of(wire, stops, i, k)
  local part = setmetatable({ path = {}, text = i == 1 and wire.text or '' }, { __index = wire })
  for j = 0, k do part.path[j + 1] = stops[(i + j - 1) % #stops + 1] end
  return part
end

-- What is new in a wire, as a list of wires:  drawn  has the pieces of other copies, and those of this
-- one go to  mine .  A curve is there as a whole or not at all.
local function new_parts(wire, V, drawn, mine)
  local stops, closed = stops_of(wire)
  local ends, points = ends_of(stops, V)
  if not ends then return { wire } end
  if not points or has(wire, 'smooth') or has(wire, 'bend') then
    local all = both_ways(ends)
    mine[all] = true
    return drawn[all] and {} or { wire }
  end
  local new, count = {}, closed and #ends or #ends - 1
  for i = 1, count do
    local piece = both_ways { ends[i], ends[i % #ends + 1] }
    new[i], mine[piece] = not drawn[piece], true
  end
  local out, i = {}, 1
  while i <= count do
    local k = 0
    while new[i + k] do k = k + 1 end
    if k == count then return { wire } end
    if k > 0 then out[#out + 1] = part_of(wire, stops, i, k) end
    i = i + k + 1
  end
  return out
end

-- Adds the cells of a copy to those of the picture.
--   how  .place .grain      where it goes, in which lattice;  .mods  its options
--        .repeated          is it one of several?
--        .clauses           the clauses of modules, which have references too
--        .V                 the axis of the rows
function Copy.add(cells, copy, how)
  local mods, name = options_of(how.mods)
  local V, g, corner = how.V, how.grain or Space.SITE, copy.rows > 0 and 1 or 0
  local by = in_space(how.place, V)
  by[1], by[V] = g[1] * (by[1] - corner), g[2] * (by[V] - corner)
  set_free(copy)
  local names = names_of(copy)
  for _, n in pairs(names) do n.place = moved(n.place, by, V) end
  local function f(item)
    return type(item) == 'table' and moved(item, by, V) or with_places(item, names)
  end
  local mine = {}
  local function take(list, out)
    for _, c in ipairs(list) do
      change(c, how.clauses, f)
      c.mods = table.move(c.mods, 1, #c.mods, #mods + 1, { table.unpack(mods) })
      for _, part in ipairs(c.path and new_parts(c, V, cells.drawn, mine) or { c }) do
        cells.free = cells.free + 1
        part.id, part.repeated = 'free ' .. cells.free, c.repeated or how.repeated
        out[#out + 1] = part
      end
    end
  end
  take(copy, cells); take(copy.lines, cells.lines); take(copy.wires, cells.wires)
  for piece in pairs(mine) do cells.drawn[piece] = true end
  table.move(copy.caps, 1, #copy.caps, #cells.caps + 1, cells.caps)
  if name then for _, n in pairs(names) do
    local text = name .. '.' .. n.text
    cells.names[key(text)] = { text = text, place = n.place }
  end end
end

return Copy
