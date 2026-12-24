-- tenkz2, format: networks as data, the one form between all that is read and all that is written.  As a
-- file it is JSON; README, section 12, says what everything means.
--
--   document   .format = 'tenkz-network'  .version = 1
--              .networks
--              .proofs       lists of networks, by number, that are equal
--              .from         where it comes from, also of a network; it is no data and not written
--   network    .tensors .wires .loops
--              .names        what is written at open ends
--              .line         where it stands in the file
--              .qubits       their names, if it is a circuit.  Its tensors are operations in the order of
--                            time with ports  in1 out1 in2 out2 ...  for its qubits, the controls first
--              .parities .gates .places   of a circuit, see program; its gates are networks too
--   tensor     .label .ports .conjugate
--              .at           its place { x, y } or { x, y, z } in a picture, if it has one
--              .gate and more       of a circuit, see program
--   wire       { a, b }      ends as in meaning:  '3.left'  a port,  '!up.2'  an open end
local S = require_tenkz 'syntax'
local Graph = require_tenkz 'meaning'
local Program = require_tenkz 'program'
local Set = require_tenkz 'gateset'
local Json = require_tenkz 'json'
local Format = { NAME = 'tenkz-network', VERSION = 1 }

-- ---------------------------------------------------------------- networks of pictures
-- a label as one writes it, with no more spaces and braces than it needs
local function plain(label)
  local out = ''
  for _, x in ipairs(label) do
    local text = type(x) == 'table' and '{' .. plain(x) .. '}' or x
    out = out .. (out:match '\\%a+$' and text:match '^%a' and ' ' or '') .. text
  end
  return out
end

--  V  is the axis of the rows
local function place(n, V)
  if not n.lo then return nil end
  local x, y, z = (n.lo[1] + n.hi[1]) / 2, (n.lo[V] + n.hi[V]) / 2, (n.lo[5 - V] + n.hi[5 - V]) / 2
  return z == 0 and { x, y } or { n.lo[1], n.lo[2], n.lo[3] }
end

-- the network of a graph; V is the axis of the rows of its picture
function Format.of_graph(G, V)
  local tensors, names = {}, {}
  for v = 1, G.n do
    tensors[v] = { label = plain(G.label[v]), conjugate = G.bar[v] or false, ports = G.ports[v],
                   at = place(G.node[v], V) }
  end
  for _, e in ipairs(G:open_ends()) do
    if G.name[e] then names[e] = S.bare(G.name[e]) end
  end
  return { tensors = tensors, wires = G:wires(), loops = G.loops, names = next(names) and names }
end

-- ---------------------------------------------------------------- circuits
local FIELDS = { 'gate', 'args', 'pauli', 'minus', 'bit', 'when', 'kind' }

-- the network of a program
function Format.of_program(program)
  local tensors, wires, last = {}, {}, {}
  for q in ipairs(program.qubits) do last[q] = '!in.' .. q end
  for v, op in ipairs(program) do
    local t = { ports = {} }
    if #op.controls > 0 then t.controls = #op.controls end
    if #op.open > 0 then t.open = #op.open end
    for _, field in ipairs(FIELDS) do t[field] = op[field] end
    if #t.args == 0 then t.args = nil end
    for k, q in ipairs(Program.touched(op)) do
      t.ports[2 * k - 1], t.ports[2 * k] = 'in' .. k, 'out' .. k
      wires[#wires + 1], last[q] = { last[q], v .. '.in' .. k }, v .. '.out' .. k
    end
    tensors[v] = t
  end
  for q in ipairs(program.qubits) do wires[#wires + 1] = { last[q], '!out.' .. q } end
  local gates = {}
  for k, gate in ipairs(program.gates) do
    gates[k] = Format.of_program(gate)
    gates[k].name, gates[k].args = gate.name, #gate.args > 0 and gate.args or nil
  end
  return { tensors = tensors, wires = wires, loops = 0, qubits = program.qubits,
           gates = #gates > 0 and gates or nil,
           parities = #program.parities > 0 and program.parities or nil,
           places = next(program.places) and program.places or nil }
end

-- the program of a network; nothing if it is no circuit
function Format.program(network)
  if not network.qubits then return nil end
  local program, mate, qubit = Program.new(), {}, {}
  program.qubits = network.qubits
  program.parities, program.places = network.parities or {}, network.places or {}
  for k, gate in ipairs(network.gates or {}) do
    program.gates[k] = Format.program(gate)
    program.gates[k].name, program.gates[k].args = gate.name, gate.args or {}
  end
  for _, wire in ipairs(network.wires) do mate[wire[1]], mate[wire[2]] = wire[2], wire[1] end
  for q in ipairs(network.qubits) do qubit['!in.' .. q] = q end
  for v, t in ipairs(network.tensors) do
    local op, controls, open = { args = t.args }, t.controls or 0, t.open or 0
    for _, field in ipairs(FIELDS) do op[field] = t[field] end
    op.controls, op.open, op.on = {}, {}, {}
    for k = 1, #t.ports / 2 do
      local q = qubit[mate[v .. '.in' .. k] or ''] or S.fail('tensor %d: no qubit comes in at in%d', v, k)
      qubit[v .. '.out' .. k] = q
      table.insert(k <= controls and op.controls or k <= controls + open and op.open or op.on, q)
    end
    program:add(op)
  end
  return program
end

-- ---------------------------------------------------------------- documents
function Format.document(networks, proofs)
  return { format = Format.NAME, version = Format.VERSION, networks = networks, proofs = proofs }
end

local function without_from(record)
  local out = {}
  for name, x in pairs(record) do if name ~= 'from' then out[name] = x end end
  return out
end

-- the text of a document: what its networks mean, and not how they were written
function Format.write(document)
  local out = without_from(document)
  out.networks = {}
  for k, network in ipairs(document.networks) do out.networks[k] = without_from(network) end
  return Json.write(out) .. '\n'
end

-- every end of a wire is a port or open, and every port has one wire
local function check(network, number)
  local function fail(...) S.fail('network %d: %s', number, (...):format(select(2, ...))) end
  for _, field in ipairs { 'tensors', 'wires' } do
    if type(network[field]) ~= 'table' then fail('the %s are missing', field) end
  end
  local free, used = {}, {}
  for v, t in ipairs(network.tensors) do
    if type(t.ports) ~= 'table' then fail('tensor %d has no list of ports', v) end
    if not t.label and not t.gate then fail('tensor %d has no label', v) end
    for _, port in ipairs(t.ports) do
      if free[v .. '.' .. port] then fail('tensor %d has two ports  %s', v, port) end
      free[v .. '.' .. port] = true
    end
  end
  for _, wire in ipairs(network.wires) do for k = 1, 2 do
    local e = tostring(wire[k])
    if used[e] then fail('%s has two wires', e) end
    if not Graph.is_open(e) and not free[e] then fail('there is no port %s', e) end
    used[e] = true
  end end
  for e in pairs(free) do if not used[e] then fail('the port %s has no wire', e) end end
end

-- the document of a text; fails if one of its networks is not complete
function Format.read(text)
  local document = Json.read(text)
  if type(document) ~= 'table' or document.format ~= Format.NAME then
    S.fail('this is no network: "format" is not "%s"', Format.NAME)
  end
  if document.version ~= Format.VERSION then
    S.fail('networks of version %s cannot be read, only %d', document.version, Format.VERSION)
  end
  for k, network in ipairs(document.networks or {}) do
    check(network, k)
    for _, gate in ipairs(network.gates or {}) do check(gate, k) end
  end
  return document
end

return Format
