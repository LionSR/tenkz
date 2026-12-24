-- tenkz2, tensor networks: tensors that stand on wires, strings of operators across the legs
-- of a network, and the reading of conjugate layers.  The types are in tenkz2-tn.tex.
--
--   X \at A.right      X \at A--B            a tensor on a leg or on the wire between two others
--   O \along (1,1).up, (2,1).up              a string                              (see string)
--
-- Both stand between the sites, so the ordinary rule contracts them with the wire.
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local OnWire = require_tenkz 'onwire'
local String = require_tenkz 'string'
local N = require_tenkz 'net'
require_tenkz 'cone'
W.word('flow', 'mark')

-- ---------------------------------------------------------------- on wires
-- X \at A.right  is read like a cell; it has the two ports of its wire
local function read_alone(net)
  local alone = {}
  for _, line in ipairs(net.lines) do if line.on then
    local l, n = Refer.legs(Refer.target(net, line.on))[1], Cell.read(net, line)
    alone[#alone + 1] = { leg = l, tensor = n }
    if n.look.name then net.names[Refer.key(n.look.name)] = n end
  end end
  OnWire.find(net, alone)
  for _, c in ipairs(alone) do                     -- so that a string can end there
    c.tensor.middle, c.tensor.lo, c.tensor.hi = c.p, c.p, c.p
  end
  return alone
end

N.hook('cross', function(net)
  local strings, alone = String.read(net), read_alone(net)
  local stops = { table.unpack(alone) }
  for _, s in ipairs(strings) do
    local beads = String.find(net, s)
    table.move(beads, 1, #beads, #stops + 1, stops)
  end
  OnWire.find(net, stops)
  for _, c in ipairs(alone) do
    OnWire.stand(net, c.tensor, c, Refer.toward(c.v, net.V), Refer.toward(Space.neg(c.v), net.V))
  end
  for _, s in ipairs(strings) do String.thread(net, s) end
  OnWire.cut(net)
end)

-- ---------------------------------------------------------------- flow
-- An operator takes what comes in at one leg to another:  flow  is  down-up , and a gate on two sites that
-- stands on its corner has  flow={left-up, down-right} .  For a conjugate tensor outputs are inputs.
-- An operator between a ket and a bra is read so that outputs meet inputs, whichever of the two is drawn on
-- top, and a matrix in a cup likewise.  What closes an open leg is neither a ket nor a bra and says nothing
-- about it.  Only port names change, not legs, and  mark=right , which shows where this leg of it is.
local OUT = { up = 1, right = 1, out = 1, down = -1, left = -1, ['in'] = -1 }

--   .turn[port]   what the port is if the tensor is read the other way round, for legs with a flow
--   .out[port]    1 for an output, -1 for an input
local function flow_of(n)
  local flow = n.type and n.look.flow
  if flow == true then flow = 'down-up' end
  local ways = n.bend and { { 'left', 'right' } } or flow and Cell.pairing('flow', flow)
  local one = { out = setmetatable({}, { __index = OUT }) }
  if not ways then
    -- a matrix or an end on an upright wire:  its output is above
    for _, l in ipairs(n.legs) do
      if l.port ~= 'up' and l.port ~= 'down' and l.dir[3] ~= 0 then one.out[l.port] = l.dir[3] end
    end
    return one
  end
  one.turn = {}
  for _, way in ipairs(ways) do
    local from, to = way[1], way[2]
    one.turn[from], one.turn[to], one.out[from], one.out[to] = to, from, -1, 1
  end
  return one
end

-- the other end of a wire, through wire cells
local function partner(l, through)
  for _ = 1, 1000 do
    l = l and l.to
    if not l or l.node.kind == 'tensor' then return l end
    l = through[l]
  end
end

local function sign(n) return (n.text:match '^\\bar%A' or n.text:match '^\\overline%A') and -1 or 1 end

-- positive if outputs meet inputs, negative if the tensor must be read the other way round
local function agreement(n, flow, fixed, through)
  local sum = 0
  for _, l in ipairs(n.legs) do if flow.turn[l.port] then
    local m = partner(l, through)
    local out = m and fixed[m.node] and fixed[m.node].out[m.port]
    if out then sum = sum - flow.out[l.port] * sign(n) * out * sign(m.node) end
  end end
  return sum
end

-- the direction v of a tensor that is read the other way round
local function turned(v, turn)
  local out = { 0, 0, 0 }
  for word, d in pairs(W.DIR) do
    local c = v[1] * d[1] + v[2] * d[2] + v[3] * d[3]
    if c > 0 then out = Space.add(out, W.DIR[turn[word] or word], c) end
  end
  return out
end

local function read_backwards(n, turn)
  for _, l in ipairs(n.legs) do l.port = turn[l.port] or l.port end
  n.mark = n.mark and turned(n.mark, turn)
end

-- read the operators next to those that are fixed; false if there are none
local function read_along(free, fixed, through)
  local found = false
  for i = #free, 1, -1 do
    local n, flow = free[i].n, free[i].flow
    local sum = agreement(n, flow, fixed, through)
    if sum < 0 then read_backwards(n, flow.turn) end
    if sum ~= 0 then
      fixed[n], found = flow, true
      table.remove(free, i)
    end
  end
  return found
end

-- operators alone:  one that is not conjugated is read as it is drawn
local function first(free)
  for i, f in ipairs(free) do if sign(f.n) > 0 then return i end end
  return 1
end

N.hook('done', function(net)
  local free, fixed, through = {}, {}, {}
  for _, n in ipairs(net.nodes) do
    for _, p in ipairs(n.pairs or {}) do through[p[1]], through[p[2]] = p[2], p[1] end
    if n.kind == 'tensor' and not n.cap then
      local flow, mark = flow_of(n), n.look.mark
      if mark and mark ~= 'none' then n.mark = Ports.vector(mark, net.V) end
      if flow.turn then free[#free + 1] = { n = n, flow = flow } else fixed[n] = flow end
    end
  end
  while #free > 0 do
    if not read_along(free, fixed, through) then
      local one = table.remove(free, first(free))
      fixed[one.n] = one.flow
    end
  end
end)
