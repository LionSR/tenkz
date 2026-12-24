-- tenkz2, tensor networks: tensors that stand on wires, and strings of operators across the legs of a
-- network.  The types are in tenkz2-tn.tex; for light cones and conjugate layers see  cone  and  layers .
--
--   X \at A.right      X \at A--B            a tensor on a leg or on the wire between two others
--   O \along (1,1).up, (2,1).up              a string                              (see string)
--
-- Both stand between the sites, so the ordinary rule contracts them with the wire.
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Ports = require_tenkz 'ports'
local Refer = require_tenkz 'refer'
local OnWire = require_tenkz 'onwire'
local String = require_tenkz 'string'
local N = require_tenkz 'net'
require_tenkz 'cone'
require_tenkz 'layers'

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
  -- so that a string can end there
  for _, c in ipairs(alone) do Space.stand(c.tensor, c.p) end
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
