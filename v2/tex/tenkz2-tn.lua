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
  for _, c in ipairs(alone) do c.tensor.middle = c.p end      -- so that a string can end there
  return alone
end

-- To know the wires there will be, contract once, put the tensors on them and start again.
N.hook('cross', function(net)
  String.read(net)
  local any = #net.strings > 0
  for _, line in ipairs(net.lines) do any = any or line.on end
  if not any then return end
  Space.contract(net)
  local alone = read_alone(net)
  local stops = { table.unpack(alone) }
  for _, s in ipairs(net.strings) do
    local beads = String.find(net, s)
    table.move(beads, 1, #beads, #stops + 1, stops)
  end
  OnWire.find(net, stops)
  for _, c in ipairs(alone) do
    OnWire.stand(net, c.tensor, c, Refer.toward(c.v, net.V), Refer.toward(Space.neg(c.v), net.V))
  end
  for k in ipairs(net.strings) do String.thread(net, k) end
  OnWire.cut(net)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if l.to and not (l.routed or l.link or l.on) then l.to = nil end
  end end
end)

-- ---------------------------------------------------------------- flow
-- `up' is an output and `down' an input; for a conjugate tensor it is the other way round.
-- An operator between a ket and a bra is read so that outputs meet inputs, whichever of the
-- two is drawn on top, and a matrix in a cup likewise.  Only port names change, not legs.
local OUT = { up = 1, right = 1, down = -1, left = -1 }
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
  local again = true
  while again do
    again = false
    for i = #free, 1, -1 do
      local n, turns = free[i].n, free[i].turns
      local sum = agreement(n, turns, fixed, through)
      if sum < 0 then
        for _, l in ipairs(n.legs) do if turns[l.port] then l.port = TURN[l.port] end end
      end
      if sum ~= 0 then
        fixed[n], again = true, true
        table.remove(free, i)
      end
    end
  end
end)
