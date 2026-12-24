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
local Refer = require_tenkz 'refer'
local OnWire = require_tenkz 'onwire'
local String = require_tenkz 'string'
local N = require_tenkz 'net'
require_tenkz 'cone'
W.word 'flow'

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
-- `up' is an output and `down' an input; for a conjugate tensor it is the other way round.
-- An operator between a ket and a bra is read so that outputs meet inputs, whichever of the
-- two is drawn on top, and a matrix in a cup likewise.  Only port names change, not legs.
local OUT = { up = 1, right = 1, out = 1, down = -1, left = -1, ['in'] = -1 }
local TURN = { up = 'down', down = 'up', left = 'right', right = 'left' }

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
local function agreement(n, turns, fixed, through)
  local sum = 0
  for _, l in ipairs(n.legs) do if turns[l.port] then
    local m = partner(l, through)
    if m and fixed[m.node] and OUT[m.port] then
      sum = sum - OUT[l.port] * sign(n) * OUT[m.port] * sign(m.node)
    end
  end end
  return sum
end

-- read the operators next to those that are fixed; false if there are none
local function read_along(free, fixed, through)
  local found = false
  for i = #free, 1, -1 do
    local n, turns = free[i].n, free[i].turns
    local sum = agreement(n, turns, fixed, through)
    if sum < 0 then
      for _, l in ipairs(n.legs) do if turns[l.port] then l.port = TURN[l.port] end end
    end
    if sum ~= 0 then
      fixed[n], found = true, true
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

local SIDEWAYS, UPRIGHT = { left = true, right = true }, { up = true, down = true }
N.hook('done', function(net)
  local free, fixed, through = {}, {}, {}
  for _, n in ipairs(net.nodes) do
    for _, p in ipairs(n.pairs or {}) do through[p[1]], through[p[2]] = p[2], p[1] end
    if n.kind == 'tensor' then
      local turns = n.bend and SIDEWAYS or n.type and n.look.flow and UPRIGHT
      if turns then free[#free + 1] = { n = n, turns = turns } else fixed[n] = true end
    end
  end
  while #free > 0 do
    if not read_along(free, fixed, through) then fixed[table.remove(free, first(free)).n] = true end
  end
end)
