-- tenkz2, draft: the source of a picture for a network.  Tensors stand where the network says, or where
-- arrange puts them; all wires are written, so the picture denotes the network whatever stands near.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Graph = require_tenkz 'meaning'
local Arrange = require_tenkz 'arrange'
local Draft, Sheet = {}, {}
Sheet.__index = Sheet

local function direction(port)
  local word = port:match '^%a+'
  return word and (Space.DIR[word] or Space.DIAGONAL[word]) and word or nil
end

-- ---------------------------------------------------------------- places
local function edges_of(network)
  local graph = { n = #network.tensors }
  for _, wire in ipairs(network.wires) do
    if not Graph.is_open(wire[1]) and not Graph.is_open(wire[2]) then
      graph[#graph + 1] = { (Graph.split(wire[1])), (Graph.split(wire[2])) }
    end
  end
  return graph
end

local function places_of(network, graph)
  local places = {}
  for v, t in ipairs(network.tensors) do
    if not t.at then return Arrange.places(graph) end
    places[v] = t.at
  end
  return places
end

-- ---------------------------------------------------------------- open ends without a direction
local SIDES = { { 'up', 90 }, { 'down', -90 }, { 'left', 180 }, { 'right', 0 },
                { 'upright', 45 }, { 'upleft', 135 }, { 'downright', -45 }, { 'downleft', -135 } }

-- how far a side is from the wires of a tensor; from a right angle on there is enough
function Sheet:room(v, side)
  local room = 90
  for _, angle in ipairs(self.angles[v]) do
    room = math.min(room, math.abs((side[2] - angle + 180) % 360 - 180))
  end
  return room
end

-- One side for all tensors with one open end, if there is one that is free everywhere; so the ends of a
-- chain look like its middle.
local FREE = 44
function Sheet:common_side(ends)
  for _, side in ipairs(SIDES) do
    local free = true
    for v, count in pairs(ends) do free = free and (count > 1 or self:room(v, side) >= FREE) end
    if free then return side end
  end
end

function Sheet:free_side(v)
  local best, most = self.common, 0
  if not best or self:room(v, best) < FREE then
    for _, side in ipairs(SIDES) do
      local room = self:room(v, side)
      if room > most + 1 then best, most = side, room end
    end
  end
  table.insert(self.angles[v], best[2])
  return best[1]
end

function Sheet:measure_angles(graph)
  self.angles = {}
  for v = 1, graph.n do self.angles[v] = {} end
  for _, e in ipairs(graph) do if e[1] ~= e[2] then
    local p, q = self.places[e[1]], self.places[e[2]]
    local angle = math.deg(math.atan(q[2] - p[2], q[1] - p[1]))
    table.insert(self.angles[e[1]], angle)
    table.insert(self.angles[e[2]], angle + 180)
  end end
end

-- ---------------------------------------------------------------- lines
local function point(p)
  local out = {}
  for k, x in ipairs(p) do out[k] = ('%g'):format(math.floor(100 * x + .5) / 100) end
  return '(' .. table.concat(out, ',') .. ')'
end

-- an end that is open, as an option of its tensor:  up=i
function Sheet:open_leg(e, far)
  local v, port = Graph.split(e)
  local side, name = direction(port) or self:free_side(v), self.network.names and self.network.names[far]
  local options = self.options[v]
  options[#options + 1] = side .. (name and '={' .. name .. '}' or '')
end

function Sheet:line(...) self.lines[#self.lines + 1] = (...):format(select(2, ...)) end

-- a wire without a tensor, below everything else
function Sheet:bare_wire(a, b)
  local names, options = self.network.names or {}, {}
  if names[a] then options[1] = 'start={' .. names[a] .. '}' end
  if names[b] then options[#options + 1] = 'end={' .. names[b] .. '}' end
  self.below = self.below - 1
  self:line('\\wire (0,%d), (1,%d)%s', self.below, self.below,
            #options > 0 and ' : ' .. table.concat(options, ', ') or '')
end

-- a circle without a tensor
function Sheet:circle(k)
  self.below = self.below - 1
  self:line(': wires={up-down}, name=o%d \\at (0,%d)', k, self.below)
  self:line('\\wire o%d.up, o%d.down', k, k)
end

function Sheet:wire(a, b)
  local open = (Graph.is_open(a) and 1 or 0) + (Graph.is_open(b) and 1 or 0)
  if open == 2 then self:bare_wire(a, b)
  elseif open == 1 then
    if Graph.is_open(a) then a, b = b, a end
    self:open_leg(a, b)
  else
    local text = {}
    for k, e in ipairs { a, b } do
      local v, port = Graph.split(e)
      text[k] = 't' .. v .. (direction(port) and '.' .. port or '')
    end
    self:line('\\wire %s', table.concat(text, ', '))
  end
end

-- the source of a picture
function Draft.of(network)
  local self = setmetatable({ network = network, lines = {}, options = {} }, Sheet)
  local graph = edges_of(network)
  self.places = places_of(network, graph)
  self:measure_angles(graph)
  local ends = {}                                  -- how many open ends without a direction a tensor has
  for _, wire in ipairs(network.wires) do for k = 1, 2 do
    local v, port = Graph.split(wire[3 - k])
    if Graph.is_open(wire[k]) and v and not direction(port) then ends[v] = (ends[v] or 0) + 1 end
  end end
  self.common = self:common_side(ends)
  for v in ipairs(network.tensors) do self.options[v] = { 'name=t' .. v } end
  self.below = 0
  for _, p in ipairs(self.places) do self.below = math.min(self.below, math.floor(p[2])) end
  for _, wire in ipairs(network.wires) do self:wire(wire[1], wire[2]) end
  for k = 1, network.loops or 0 do self:circle(k) end
  return self
end

-- the picture, as its command, options and body
function Sheet:picture()
  local out = {}
  for v, t in ipairs(self.network.tensors) do
    if t.label == '\\braid' then S.fail 'a network with crossings is not drawn' end
    local label = t.conjugate and '\\bar{' .. t.label .. '}' or t.label or ''
    out[v] = ('%s : %s \\at %s'):format(label, table.concat(self.options[v], ', '), point(self.places[v]))
  end
  table.move(self.lines, 1, #self.lines, #out + 1, out)
  return { command = '\\tn', opt = 'type=block, legs=none', body = table.concat(out, ' \\\\\n  ') }
end

return Draft
