-- tenkz2, tilings: an area of the plane becomes the qubits and the checks of a code.
--
--   : surface \face (1,1)..(5,5)                 qubits on the sites, two colours of squares
--   : edges   \face (0,0)..(6,4)                 qubits on the edges, stars and plaquettes
--   : hexagons \face (0,0), (9,0), (0,9)         a colour code, three colours of hexagons
--   : hole \face (3,3)..(6,6)     : hole \at (3.5,4.5)
--
-- The letter of a side is that of the checks which it cuts;  sides=ZXZX  has one for every side
-- in the order of the corners, and begins again if there are more.  A hole takes away the qubits
-- inside of it and all its checks, or with  sides=Z  only those that are no Z checks.  Along a
-- periodic axis opposite sides are the same.  A cell at the place of a qubit stands for it.
--
--   area    .tiling                squares, edges, hexagons, or none for a hole
--           .cuts                  the letters of its sides as they are written
--           .corners .letters      a polygon, and the letter of the side that begins at a corner
--           .site                  a hole at a place: the check there
--           .mods                  other options; they are options of its checks and of its name
--   check   .corners .middle       where its qubits would be
--           .letter                X or Z; none if it is both
--           .mods                  its type and colour
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Geometry = require_tenkz 'geometry'
local N = require_tenkz 'net'
W.word('tiling', 'sides')
local EPS, floor, ceil = Space.EPS, math.floor, math.ceil

-- ---------------------------------------------------------------- polygons
local function on_side(area, i, p)
  local a, b = area.corners[i], area.corners[i % #area.corners + 1]
  local u, v = { b[1] - a[1], b[2] - a[2] }, { p[1] - a[1], p[2] - a[2] }
  local along, length = u[1] * v[1] + u[2] * v[2], u[1] ^ 2 + u[2] ^ 2
  return math.abs(u[1] * v[2] - u[2] * v[1]) < EPS and along > -EPS and along < length + EPS
end
local function on_border(area, p)
  for i in ipairs(area.corners) do if on_side(area, i, p) then return true end end
  return false
end
local function strictly_inside(area, p)
  return not on_border(area, p) and Geometry.inside_polygon(area.corners, p[1], p[2])
end
local function inside(area, p)
  return on_border(area, p) or Geometry.inside_polygon(area.corners, p[1], p[2])
end

-- the letters of the sides on which at least two of the qubits lie; nothing if they differ
local function side_of(area, qubits)
  local found
  for i, letter in ipairs(area.letters) do
    local n = 0
    for _, p in ipairs(qubits) do if on_side(area, i, p) then n = n + 1 end end
    if n > 1 and found and found ~= letter then return nil end
    if n > 1 then found = letter end
  end
  return found
end

-- ---------------------------------------------------------------- the tilings
-- Each gives the places of qubits, and the checks, in the box from lo to hi and one step around.  A
-- third result says which checks stay at the border:  stays(check, its qubits in the area) .
local function each_site(lo, hi, f)
  for x = floor(lo[1]) - 1, ceil(hi[1]) + 1 do for y = floor(lo[2]) - 1, ceil(hi[2]) + 1 do f(x, y) end end
end
local function around(x, y, steps)
  local out = {}
  for i, d in ipairs(steps) do out[i] = { x + d[1], y + d[2] } end
  return out
end
local SQUARE = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }
local STAR = { { .5, 0 }, { 0, .5 }, { -.5, 0 }, { 0, -.5 } }
local PLAQUETTE = { { .5, 0 }, { 1, .5 }, { .5, 1 }, { 0, .5 } }
local HEXAGON = { { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { 0, -1 }, { 1, -1 } }

local TILING = {}

-- Between two sides that cut the same checks, the square in the corner is of the other kind;
-- if there is no such corner the first square is a Z check.
function TILING.squares(area, lo, hi)
  local n, first, other = #area.corners, 1, false
  for i = 1, n do
    if not other and area.letters[i] == area.letters[(i - 2) % n + 1] then first, other = i, true end
  end
  local c, odd = area.corners[first], nil
  for _, d in ipairs(SQUARE) do
    local x, y = floor(c[1]) - d[1], floor(c[2]) - d[2]
    if strictly_inside(area, { x + .5, y + .5 }) then odd = odd or (x + y) % 2 end
  end
  local letter = other and area.letters[first] == 'Z' and 'X' or 'Z'
  local qubits, checks = {}, {}
  each_site(lo, hi, function(x, y)
    qubits[#qubits + 1] = { x, y }
    local this = (x + y) % 2 == odd and letter or letter == 'Z' and 'X' or 'Z'
    checks[#checks + 1] = { corners = around(x, y, SQUARE), middle = { x + .5, y + .5 }, letter = this }
  end)
  return qubits, checks, function(check, mine) return #mine == 4 or side_of(area, mine) == check.letter end
end

-- a qubit on a side that cuts plaquettes is not there
function TILING.edges(area, lo, hi)
  local qubits, checks = {}, {}
  local function put(p)
    for i, letter in ipairs(area.letters) do if letter == 'Z' and on_side(area, i, p) then return end end
    qubits[#qubits + 1] = p
  end
  each_site(lo, hi, function(x, y)
    put { x + .5, y }
    put { x, y + .5 }
    checks[#checks + 1] = { corners = around(x, y, STAR), middle = { x, y }, letter = 'X' }
    checks[#checks + 1] = { corners = around(x, y, PLAQUETTE), middle = { x + .5, y + .5 }, letter = 'Z' }
  end)
  return qubits, checks
end

function TILING.hexagons(area, lo, hi)
  local qubits, checks = {}, {}
  each_site(lo, hi, function(x, y)
    if (x - y) % 3 ~= 1 then qubits[#qubits + 1] = { x, y }
    else
      checks[#checks + 1] = { corners = around(x, y, HEXAGON), middle = { x, y },
                              mods = { { key = 'check' }, { key = 'tint', value = tostring(x % 3) } } }
    end
  end)
  return qubits, checks, function(check) return inside(area, check.middle) end
end

-- ---------------------------------------------------------------- areas
local function key(p) return ('%.3f,%.3f'):format(p[1] + EPS, p[2] + EPS) end

local function read_corners(ranges)
  local out = {}
  for _, r in ipairs(ranges) do
    local p, q = r[1], r[2]
    if type(p) == 'string' or type(q) == 'string' then S.fail('an area has points as corners, not  %s', p) end
    out[#out + 1] = p
    if q then
      out[#out + 1], out[#out + 2], out[#out + 3] = { q[1], p[2] }, q, { p[1], q[2] }
    end
  end
  return out
end

local function read_area(net, cell, options)
  local area = { mods = {}, tiling = options.tiling }
  if area.tiling ~= 'none' and not TILING[area.tiling] then
    S.fail('there is no tiling  %s', area.tiling)
  end
  local sides
  for _, o in ipairs(options) do if o.key == 'sides' then sides = o.value end end
  for _, o in ipairs(cell.mods) do
    if o.key == 'sides' then sides = o.value
    elseif o.key ~= options.name then area.mods[#area.mods + 1] = o end
  end
  if sides and not sides:match '^[XZ]+$' then S.fail('sides=%s has letters other than X and Z', sides) end
  area.cuts = sides
  if cell.site then area.site = cell.site; return area end
  area.corners, area.letters = read_corners(cell.corners or S.fail('%s needs  \\face', options.name)), {}
  for i, a in ipairs(sides and area.corners or {}) do
    local b, k = area.corners[i % #area.corners + 1], (i - 1) % #sides + 1
    local across = math.abs(a[1] - b[1]) < EPS and 1 or math.abs(a[2] - b[2]) < EPS and 2
    area.letters[i] = not net.periodic[across] and sides:sub(k, k)     -- that side is no boundary
  end
  return area
end

local function in_hole(hole, check)
  if hole.site then
    return math.abs(check.middle[1] - hole.site[1]) + math.abs(check.middle[2] - hole.site[2]) < EPS
  end
  for _, p in ipairs(check.corners) do if not inside(hole, p) then return false end end
  return not hole.cuts or hole.cuts ~= check.letter
end

-- the qubits and the checks of an area
local function fill(net, area, holes)
  local b = Geometry.bounds(area.corners)
  local lo, hi = { b[1], b[2] }, { b[3], b[4] }
  local function wrap(p)                           -- opposite sides are the same
    local q = { p[1], p[2] }
    for a = 1, 2 do
      if net.periodic[a] then q[a] = lo[a] + (p[a] - lo[a] + EPS) % (hi[a] - lo[a]) - EPS end
    end
    return q
  end
  local qubits, checks, stays = TILING[area.tiling](area, lo, hi)
  local there, left = {}, {}
  for _, p in ipairs(qubits) do
    if key(wrap(p)) == key(p) and inside(area, p) then there[key(p)] = p end
  end
  for k, p in pairs(there) do
    left[k] = p
    for _, hole in ipairs(holes) do if hole.corners and strictly_inside(hole, p) then left[k] = nil end end
  end
  local out = {}
  for _, c in ipairs(checks) do
    local mine, kept = {}, 0
    for _, p in ipairs(c.corners) do
      p = wrap(p)
      if there[key(p)] then mine[#mine + 1] = p end
      if left[key(p)] then kept = kept + 1 end
    end
    local keep = kept > 1 and key(wrap(c.middle)) == key(c.middle)
    if stays then keep = keep and stays(c, mine) end
    for _, hole in ipairs(holes) do keep = keep and not in_hole(hole, c) end
    if keep then out[#out + 1] = c end
  end
  return left, out
end

-- ---------------------------------------------------------------- the step
-- An area is a cell of a type with  tiling=... ; the cells it stands for are put in its place.
local function options_of(net, cell)
  for _, o in ipairs(cell.mods) do
    local t = net.world.types[o.key]
    for _, x in ipairs(t and t.look or {}) do
      if x.key == 'tiling' then return { name = o.key, tiling = x.value, table.unpack(t.look) } end
    end
  end
end

-- the cells of an area: its qubits in rows from below, and its checks
local function cells_of(net, area, holes)
  local qubits, checks = fill(net, area, holes)
  local places, out = {}, {}
  for _, p in pairs(qubits) do places[#places + 1] = p end
  table.sort(places, function(p, q)
    if math.abs(p[2] - q[2]) > EPS then return p[2] < q[2] end
    return p[1] < q[1]
  end)
  for _, p in ipairs(places) do
    out[#out + 1] = { text = '', mods = {}, free = true, repeated = true, site = p }
  end
  for _, c in ipairs(checks) do
    local mods = { table.unpack(c.mods or { { key = c.letter == 'X' and 'xcheck' or 'zcheck' } }) }
    table.move(area.mods, 1, #area.mods, #mods + 1, mods)
    local corners = {}
    for i, p in ipairs(c.corners) do corners[i] = { p } end
    out[#out + 1] = { text = '', mods = mods, free = true, corners = corners }
  end
  return out
end

-- The name of an area is a note about all of it, that of a hole stands in its middle.
local function name_of(cell, area)
  if cell.text == '' then return nil end
  local b = area.corners and Geometry.bounds(area.corners)
  local name = { text = cell.text, mods = { { key = 'text' }, table.unpack(area.mods) }, free = true }
  if area.tiling == 'none' then name.site = area.site or { (b[1] + b[3]) / 2, (b[2] + b[4]) / 2 }
  else name.mods[1].key, name.area = 'note', { { { b[1], b[2] }, { b[3], b[4] } } } end
  return name
end

N.hook('read', function(net, cells)
  local areas, holes, out = {}, {}, {}
  for _, cell in ipairs(cells) do
    local options = options_of(net, cell)
    if options then
      areas[cell] = read_area(net, cell, options)
      if options.tiling == 'none' then holes[#holes + 1] = areas[cell] end
    end
  end
  if not next(areas) then return end
  for _, cell in ipairs(cells) do
    local area = areas[cell]
    if not area then out[#out + 1] = cell
    else
      if area.tiling ~= 'none' then
        for _, c in ipairs(cells_of(net, area, holes)) do out[#out + 1] = c end
      end
      out[#out + 1] = name_of(cell, area)
    end
  end
  for i = 1, math.max(#cells, #out) do cells[i] = out[i] end
end)
