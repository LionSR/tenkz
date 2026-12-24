-- tenkz2, draft: the source of a picture for a network.  Tensors stand where the network says, or where
-- arrange puts them; all wires are written, so the picture denotes the network whatever stands near.
--
--   sheet   .places[v]     where a tensor stands
--           .angles[v]     the directions in which something leaves it
--           .sides[v]      its legs, side by side:  { { word = 'up', port, port, ... }, ... } ; not those of
--                          a wire between two tensors that has no side, for it is a straight line
--           .far[e]        the other end of the wire that ends at  e
--           .lines         the rows with wires
--           .below         where the next wire without a tensor lies
local S = require_tenkz 'syntax'
local Read = require_tenkz 'read'
local Space = require_tenkz 'space'
local Graph = require_tenkz 'meaning'
local Arrange = require_tenkz 'arrange'
local Draft, Sheet = {}, {}
Sheet.__index = Sheet

-- up2  ->  up, 2 .  A port with a name that is no side, or a second one at a corner, has none.
local function side_of(port)
  local word, k = port:match '^(%a+)(%d*)$'
  if word and (Space.DIR[word] or Space.DIAGONAL[word] and k == '') then return word, tonumber(k) or 1 end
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

-- where there is most room for one more leg; if there is none, it is one more on the upper side
function Sheet:free_side(v)
  if self.common and self:room(v, self.common) >= FREE then return self.common end
  local best, most = SIDES[1], 0
  for _, side in ipairs(SIDES) do
    local room = self:room(v, side)
    if room > most + 1 then best, most = side, room end
  end
  return best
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

-- one more leg on a side of a tensor
function Sheet:put(v, word, port)
  local sides = self.sides[v]
  if not sides[word] then
    sides[word] = { word = word }
    sides[#sides + 1] = sides[word]
  end
  table.insert(sides[word], port)
end

-- Every port that names a side is there, in the order of the numbers; then the other open ends get one.
function Sheet:find_sides()
  self.sides = {}
  local open, ends = {}, {}
  for _, wire in ipairs(self.network.wires) do for k = 1, 2 do
    local v, port = Graph.split(wire[k])
    if v and Graph.is_open(wire[3 - k]) and not side_of(port) then
      open[#open + 1], ends[v] = { v, port }, (ends[v] or 0) + 1
    end
  end end
  self.common = self:common_side(ends)
  for v, t in ipairs(self.network.tensors) do
    self.sides[v] = {}
    local ports = {}
    for k, port in ipairs(t.ports) do
      local word, number = side_of(port)
      if word then ports[#ports + 1] = { port, word, number, k } end
    end
    table.sort(ports, function(p, q) return p[3] < q[3] or p[3] == q[3] and p[4] < q[4] end)
    for _, p in ipairs(ports) do self:put(v, p[2], p[1]) end
    for _, side in ipairs(SIDES) do
      if self.sides[v][side[1]] then table.insert(self.angles[v], side[2]) end
    end
  end
  for _, e in ipairs(open) do
    local side = self:free_side(e[1])
    self:put(e[1], side[1], e[2])
    table.insert(self.angles[e[1]], side[2])
  end
end

-- ---------------------------------------------------------------- lines
local function point(p)
  local out = {}
  for k, x in ipairs(p) do out[k] = ('%g'):format(math.floor(100 * x + .5) / 100) end
  return '(' .. table.concat(out, ',') .. ')'
end

-- What a tensor says about its legs:  up=i  for an open end,  up*3={i,,j}  for several on one side.  A single
-- leg with a wire to another tensor is there because of the wire.
function Sheet:legs(v)
  local out, names = {}, self.network.names or {}
  for _, side in ipairs(self.sides[v]) do
    local texts, last, open = {}, 0, false
    for k, port in ipairs(side) do
      local far = self.far[v .. '.' .. port]
      texts[k], open = names[far] and Read.itself(names[far]) or '', open or Graph.is_open(far)
      if names[far] then last = k end
    end
    if open or #side > 1 then
      out[#out + 1] = side.word .. (#side > 1 and '*' .. #side or '')
                      .. (last > 0 and '={' .. table.concat(texts, ',', 1, last) .. '}' or '')
    end
  end
  return out
end

-- an end of a wire between two tensors:  t1 ,  t1.up  or  t1.up_2
function Sheet:stop(e)
  local v, port = Graph.split(e)
  for _, side in ipairs(self.sides[v]) do for k, p in ipairs(side) do
    if p == port then return ('t%d.%s'):format(v, side.word .. (#side > 1 and '_' .. k or '')) end
  end end
  return 't' .. v
end

function Sheet:line(...) self.lines[#self.lines + 1] = (...):format(select(2, ...)) end

-- a wire without a tensor, below everything else
function Sheet:bare_wire(a, b)
  local names, options = self.network.names or {}, {}
  if names[a] then options[1] = 'start={' .. Read.itself(names[a]) .. '}' end
  if names[b] then options[#options + 1] = 'end={' .. Read.itself(names[b]) .. '}' end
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
  if Graph.is_open(a) and Graph.is_open(b) then self:bare_wire(a, b)
  elseif not Graph.is_open(a) and not Graph.is_open(b) then
    self:line('\\wire %s, %s', self:stop(a), self:stop(b))
  end
end

-- the source of a picture
function Draft.of(network)
  local self = setmetatable({ network = network, lines = {}, far = {}, below = 0 }, Sheet)
  local graph = edges_of(network)
  self.places = places_of(network, graph)
  self:measure_angles(graph)
  self:find_sides()
  for _, p in ipairs(self.places) do self.below = math.min(self.below, math.floor(p[2])) end
  for _, wire in ipairs(network.wires) do
    self.far[wire[1]], self.far[wire[2]] = wire[2], wire[1]
    self:wire(wire[1], wire[2])
  end
  for k = 1, network.loops or 0 do self:circle(k) end
  return self
end

-- the picture, as its command, options and body
function Sheet:picture()
  local out = {}
  for v, t in ipairs(self.network.tensors) do
    if t.label == '\\braid' then S.fail 'a network with crossings is not drawn' end
    local label = t.conjugate and '\\bar{' .. t.label .. '}' or Read.itself(t.label or '')
    local options = table.concat({ 'name=t' .. v, table.unpack(self:legs(v)) }, ', ')
    out[v] = ('%s : %s \\at %s'):format(label, options, point(self.places[v]))
  end
  table.move(self.lines, 1, #self.lines, #out + 1, out)
  return { command = '\\tn', opt = 'type=block, legs=none', body = table.concat(out, ' \\\\\n  ') }
end

return Draft
